import 'dart:convert';

import 'package:currency_tracker/history.dart';
import 'package:currency_tracker/rates.dart';
import 'package:currency_tracker/rates_api.dart';
import 'package:currency_tracker/rates_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

void main() {
  final rates = Rates.parse(daily);
  final usd = rates.items.last;
  final yen = rates.items.first;
  test(
    'keeps the original calendar day',
    () => expect(dateLabel(rates.date), '25.12.2026'),
  );
  test(
    'quotes one yen on both days',
    () => expect([yen.rate, yen.previous], [0.5, 0.48]),
  );
  test('matches a code or part of the name', () {
    expect(usd.matches(' UsD '), isTrue);
    expect(usd.matches('ДОЛЛ'), isTrue);
    expect(usd.matches('JPY'), isFalse);
  });
  test('converts from rubles', () => expect(Currency.rub.convert(160, usd), 2));
  test('converts to rubles', () => expect(usd.convert(3, Currency.rub), 240));
  test('converts through rubles', () => expect(usd.convert(2, yen), 320));
  test('allows zero', () => expect(usd.convert(0, yen), 0));
  test(
    'rejects negative amounts',
    () => expect(() => usd.convert(-1, yen), throwsArgumentError),
  );
  test(
    'rejects zero nominal',
    () => expect(
      () => Rates.parse(daily.replaceFirst('"Nominal":1', '"Nominal":0')),
      throwsFormatException,
    ),
  );
  test('reads decimal commas and the range in an isolate', () async {
    final h = await parseInBackground(xml);
    expect([h.low, h.high], [0.48, 0.5]);
    expect(h.days.last, '25.12.2026');
  });
  test(
    'empty history is an error',
    () => expect(() => History.parse('<ValCurs/>'), throwsFormatException),
  );
  test('JSON history is sorted and normalized by nominal', () {
    final history = History.fromJson('''{
      "ok": true, "nominal": 100, "points": [
        {"date":"2026-12-25","value":50},
        {"date":"2026-12-24","value":48}
      ]
    }''');
    expect(history.days, ['24.12.2026', '25.12.2026']);
    expect(history.values, [0.48, 0.5]);
  });

  late SharedPreferences storage;
  late RatesBloc bloc;
  late http.Response response;
  int calls = 0;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    response = http.Response.bytes(utf8.encode(daily), 200);
    calls = 0;
    final client = MockClient((request) async {
      calls++;
      return response;
    });
    bloc = RatesBloc(RatesApi(client, storage));
  });
  tearDown(() => bloc.dispose());

  test('history falls back to JSON when the XML certificate fails', () async {
    final requests = <Uri>[];
    final api = RatesApi(
      MockClient((request) async {
        requests.add(request.url);
        if (request.url.host == 'www.cbr.ru') {
          throw http.ClientException('CERTIFICATE_VERIFY_FAILED');
        }
        return http.Response('''{
          "ok": true, "nominal": 100,
          "points": [{"date":"2026-12-25","value":50}]
        }''', 200);
      }),
      storage,
    );
    addTearDown(api.client.close);
    final history = await api.history(yen, rates.date, 7);
    expect(requests, hasLength(2));
    expect(requests.last.host, 'money.robolatoriya.com');
    expect(requests.last.path, '/api/currency/JPY/history');
    expect(requests.last.queryParameters, {
      'start': '2026-12-19',
      'end': '2026-12-25',
    });
    expect(history.values, [0.5]);
  });

  test('emits loading then data and caches the result', () async {
    final events = expectLater(
      bloc.states.map((s) => s.loading),
      emitsInOrder([true, false]),
    );
    await bloc.refresh();
    await events;
    expect(bloc.state.rates!.items.last.code, 'USD');
    expect(bloc.api.cached()!.items.first.code, 'JPY');
  });
  test('does not send two overlapping requests', () async {
    await Future.wait([bloc.refresh(), bloc.refresh()]);
    expect(calls, 1);
  });
  test('HTTP error emits an offline state', () async {
    response = http.Response('', 503);
    final events = expectLater(
      bloc.states.map((s) => s.offline),
      emitsInOrder([false, true]),
    );
    await bloc.refresh();
    await events;
    expect(bloc.state.rates, isNull);
    expect(bloc.state.error, contains('HTTP 503'));
  });
  test('broken JSON leaves the last response intact', () async {
    await bloc.refresh();
    response = http.Response('{', 200);
    await bloc.refresh();
    expect(bloc.state.offline, isTrue);
    expect(bloc.api.cached()!.items.last.rate, 80);
  });
  test('uses the official XML source when JSON is unavailable', () async {
    final requests = <Uri>[];
    final api = RatesApi(
      MockClient((request) async {
        requests.add(request.url);
        if (request.url.host == 'www.cbr-xml-daily.ru') {
          return http.Response('', 503);
        }
        final previous = request.url.queryParameters.containsKey('date_req');
        return http.Response.bytes(
          utf8.encode(
            '''<ValCurs Date="${previous ? '24.12.2026' : '25.12.2026'}">
          <Valute ID="R01820">
            <CharCode>JPY</CharCode><Nominal>100</Nominal>
            <Name>Японских иен</Name><Value>${previous ? '48,00' : '50,00'}</Value>
          </Valute></ValCurs>''',
          ),
          200,
        );
      }),
      storage,
    );
    addTearDown(api.client.close);
    final result = await api.fetch();
    expect(requests, hasLength(3));
    expect(requests.last.queryParameters['date_req'], '24/12/2026');
    expect(result.items.single.rate, 0.5);
    expect(result.items.single.previous, 0.48);
    expect(result.items.single.name, 'Японских иен');
    expect(api.cached()!.items.single.rate, 0.5);
  });
  test('decodes Windows-1251 names from the XML source', () {
    expect(decodeBankXml([0xd0, 0xf3, 0xe1, 0xeb, 0xfc]), 'Рубль');
    expect(decodeBankXml([0xa8, 0xb8]), 'Ёё');
    expect(decodeBankXml(utf8.encode('Доллар')), 'Доллар');
  });
  test(
    'shows current XML rates even when previous rates are unavailable',
    () async {
      final api = RatesApi(
        MockClient((request) async {
          if (request.url.host != 'www.cbr.ru' ||
              request.url.queryParameters.containsKey('date_req')) {
            return http.Response('', 503);
          }
          return http.Response.bytes(
            utf8.encode('''<ValCurs Date="25.12.2026">
            <Valute ID="R01235"><CharCode>USD</CharCode><Nominal>1</Nominal>
              <Name>Доллар США</Name><Value>80,00</Value>
            </Valute></ValCurs>'''),
            200,
          );
        }),
        storage,
      );
      addTearDown(api.client.close);
      final result = await api.fetch();
      expect(result.items.single.rate, 80);
      expect(result.items.single.previous, isNull);
      expect(api.cached()!.items.single.previous, isNull);
    },
  );
  test('starts with cached rates without internet', () async {
    await storage.setString('daily', daily);
    final offline = RatesBloc(
      RatesApi(
        MockClient((_) async => throw http.ClientException('offline')),
        storage,
      ),
    );
    addTearDown(offline.dispose);
    await offline.refresh();
    expect(offline.state.rates!.items.length, 2);
    expect(offline.state.offline, isTrue);
  });
  test('persists favorites and removes their targets', () async {
    await bloc.toggle('USD');
    await bloc.setTarget('USD', 90);
    expect(storage.getStringList('favorites'), ['USD']);
    await bloc.toggle('USD');
    expect(bloc.targets, isEmpty);
    expect(storage.getStringList('favorites'), isEmpty);
  });
  test('below threshold keeps the alert for later', () async {
    await bloc.toggle('USD');
    await bloc.setTarget('USD', 81);
    await bloc.refresh();
    expect(bloc.targets['USD'], 81);
  });
  test('hitting a threshold alerts only once', () async {
    await bloc.toggle('USD');
    await bloc.setTarget('USD', 80);
    final alerts = <String>[];
    bloc.alerts.listen(alerts.add);
    await bloc.refresh();
    await bloc.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(alerts.single, contains('USD'));
    expect(bloc.targets, isEmpty);
  });
}
