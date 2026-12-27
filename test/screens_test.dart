import 'dart:convert';

import 'package:currency_tracker/converter.dart';
import 'package:currency_tracker/details.dart';
import 'package:currency_tracker/history.dart';
import 'package:currency_tracker/main.dart';
import 'package:currency_tracker/rates.dart';
import 'package:currency_tracker/rates_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

void main() {
  final rates = Rates.parse(daily);
  Widget page(Widget child) => MaterialApp(home: Scaffold(body: child));

  Future<void> start(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'daily': daily});
    final client = MockClient(
      (_) async => http.Response.bytes(utf8.encode(daily), 200),
    );
    await tester.pumpWidget(
      Tracker(SharedPreferences.getInstance(), client: client),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('rate tile uses its own favorite button', (tester) async {
    var toggled = false;
    await tester.pumpWidget(
      page(
        RateTile(
          item: rates.items.last,
          selected: false,
          toggle: () => toggled = true,
          open: () => fail('unexpected navigation'),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.star_border));
    expect(toggled, isTrue);
    expect(find.text('80.0000 ₽'), findsOneWidget);
  });
  testWidgets('converter swaps the rates and accepts a decimal comma', (
    tester,
  ) async {
    await tester.pumpWidget(page(Converter(rates)));
    await tester.enterText(find.byType(TextFormField), '2,5');
    await tester.pump();
    expect(find.text('200.00 RUB'), findsOneWidget);
    await tester.tap(find.byTooltip('Поменять местами'));
    await tester.pumpAndSettle();
    expect(find.text('0.03 USD'), findsOneWidget);
  });
  const channel = MethodChannel('currency_tracker/share');
  final shareButton = find.text('Поделиться результатом');

  testWidgets('shares the conversion and the exchange rate date', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    MethodCall? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent = call;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(page(Converter(rates)));
    await tester.enterText(find.byType(TextFormField), '2,5');
    await tester.pumpAndSettle();
    await tester.ensureVisible(shareButton);
    await tester.tap(shareButton);
    await tester.pumpAndSettle();
    expect(sent?.method, 'shareText');
    expect(sent?.arguments, '2,5 USD = 200.00 RUB\nКурс ЦБ РФ на 25.12.2026');
  });

  testWidgets('shows an error when Android cannot open the chooser', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'NO_CHOOSER');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(page(Converter(rates)));
    await tester.enterText(find.byType(TextFormField), '1');
    await tester.pumpAndSettle();
    await tester.ensureVisible(shareButton);
    await tester.tap(shareButton);
    await tester.pumpAndSettle();
    expect(find.text('Не удалось открыть меню отправки'), findsOneWidget);
  });

  testWidgets('invalid amount hides the conversion', (tester) async {
    await tester.pumpWidget(page(Converter(rates)));
    await tester.enterText(find.byType(TextFormField), '-2');
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Поделиться результатом'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Введите неотрицательное число'), findsOneWidget);
  });
  testWidgets('chart selects an earlier point', (tester) async {
    await tester.pumpWidget(page(RateChart(History.parse(xml))));
    expect(find.textContaining('0.5000 ₽'), findsOneWidget);
    await tester.tapAt(const Offset(80, 100));
    await tester.pump();
    expect(find.textContaining('0.4800 ₽'), findsOneWidget);
  });
  testWidgets('home shows rates and opens the converter', (tester) async {
    await start(tester);
    expect(find.byType(RateTile), findsNWidgets(2));
    await tester.tap(find.text('Конвертер'));
    await tester.pumpAndSettle();
    expect(find.byType(Converter), findsOneWidget);
  });
  testWidgets('filters the list by name and shows an empty search', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byType(TextField), 'доллар');
    await tester.pumpAndSettle();
    expect(find.text('USD'), findsOneWidget);
    expect(find.text('JPY'), findsNothing);
    await tester.enterText(find.byType(TextField), 'XYZ');
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
  });
  testWidgets('adds a favorite and sets a target in the dialog', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byIcon(Icons.star_border).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Избранное'));
    await tester.pumpAndSettle();
    expect(find.byType(RateTile), findsOneWidget);
    await tester.tap(find.text('Задать курс'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '85,5');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('При курсе от 85.5 ₽'), findsOneWidget);
  });
}
