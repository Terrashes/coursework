import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

import 'rates.dart';

class RatesApi {
  RatesApi(this.client, this.storage);
  final http.Client client;
  final SharedPreferences storage;

  Future<http.Response> request(Uri url) async {
    debugPrint('Rates API: GET $url');
    final response = await client
        .get(
          url,
          headers: kIsWeb
              ? null
              : {'User-Agent': 'CurrencyTracker/1.0 (Android)'},
        )
        .timeout(const Duration(seconds: 12));
    debugPrint('Rates API: ${response.statusCode} $url');
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    return response;
  }

  Rates? cached() {
    final body = storage.getString('daily');
    if (body == null) return null;
    try {
      return Rates.parse(body);
    } catch (_) {
      return null;
    }
  }

  Future<Rates> fetch() async {
    String body;
    try {
      final response = await request(
        Uri.https('www.cbr-xml-daily.ru', '/daily_json.js'),
      );
      body = utf8.decode(response.bodyBytes);
      Rates.parse(body);
    } catch (error) {
      debugPrint('Rates API: JSON source failed: $error');
      try {
        body = await _fetchFromBank();
      } catch (backupError) {
        throw http.ClientException('JSON: $error; XML: $backupError');
      }
    }
    final rates = Rates.parse(body);
    await storage.setString('daily', body);
    return rates;
  }

  Future<String> _fetchFromBank() async {
    const path = '/scripts/XML_daily.asp';
    final response = await request(Uri.https('www.cbr.ru', path));
    final current = XmlDocument.parse(decodeBankXml(response.bodyBytes));
    final date = current.rootElement.getAttribute('Date')!.split('.');
    final day = DateTime.utc(
      int.parse(date[2]),
      int.parse(date[1]),
      int.parse(date[0]),
    );
    final previousDay = day.subtract(const Duration(days: 1));
    final old = <String, double>{};
    try {
      final previousResponse = await request(
        Uri.https('www.cbr.ru', path, {
          'date_req': dateLabel(previousDay).replaceAll('.', '/'),
        }),
      );
      final previous = XmlDocument.parse(
        decodeBankXml(previousResponse.bodyBytes),
      );
      for (final item in previous.findAllElements('Valute')) {
        old[item.getElement('CharCode')!.innerText] =
            positive(item.getElement('Value')!.innerText) /
            positive(item.getElement('Nominal')!.innerText);
      }
    } catch (error) {
      // Today's rates are useful even when yesterday's rates are unavailable.
      debugPrint('Rates API: previous rates unavailable: $error');
    }
    final values = <String, Map<String, dynamic>>{};
    for (final item in current.findAllElements('Valute')) {
      final code = item.getElement('CharCode')!.innerText;
      final nominal = positive(item.getElement('Nominal')!.innerText);
      final value = positive(item.getElement('Value')!.innerText);
      values[code] = {
        'ID': item.getAttribute('ID'),
        'CharCode': code,
        'Name': item.getElement('Name')!.innerText,
        'Nominal': nominal,
        'Value': value,
        'Previous': old[code] == null ? null : old[code]! * nominal,
      };
    }
    return jsonEncode({'Date': day.toIso8601String(), 'Valute': values});
  }
}

/// The bank's XML can use Windows-1251 instead of UTF-8.
String decodeBankXml(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    const extra =
        'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—�™љ›њќћџ'
        ' ЎўЈ¤Ґ¦§Ё©Є«¬­®Ї°±Ііґµ¶·ё№є»јЅѕї';
    return String.fromCharCodes(
      bytes.map((byte) {
        if (byte < 128) return byte;
        if (byte >= 192) return 0x0410 + byte - 192;
        return extra.codeUnitAt(byte - 128);
      }),
    );
  }
}
