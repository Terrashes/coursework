import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import 'rates.dart';
import 'rates_api.dart';

class History {
  History(this.days, this.values, {this.source = 'Банк России'})
    : low = values.reduce(min),
      high = values.reduce(max);
  final List<String> days;
  final List<double> values;
  final double low, high;
  final String source;

  factory History.parse(String body) {
    final records = XmlDocument.parse(body).findAllElements('Record');
    final days = <String>[];
    final values = <double>[];
    for (final record in records) {
      days.add(record.getAttribute('Date')!);
      values.add(
        positive(record.getElement('Value')?.innerText) /
            positive(record.getElement('Nominal')?.innerText),
      );
    }
    if (values.isEmpty) throw const FormatException('No rates for this period');
    return History(days, values);
  }

  factory History.fromJson(String body) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    if (data['ok'] != true) {
      throw const FormatException('History unavailable');
    }
    final nominal = positive(data['nominal']);
    final points = <DateTime, double>{};
    for (final point in data['points'] as List) {
      final date = DateTime.parse(point['date'] as String);
      points[date] = positive(point['value']) / nominal;
    }
    if (points.isEmpty) throw const FormatException('No rates for this period');
    final dates = points.keys.toList()..sort();
    return History(
      dates.map(dateLabel).toList(),
      dates.map((date) => points[date]!).toList(),
      source: 'Банк России · money.robolatoriya.com',
    );
  }
}

Future<History> parseInBackground(String xml) => compute(History.parse, xml);

String _isoDate(DateTime date) => date.toIso8601String().substring(0, 10);

extension HistoryApi on RatesApi {
  Future<History> history(Currency currency, DateTime end, int days) async {
    final start = end.subtract(Duration(days: days - 1));
    final uri = Uri.https('www.cbr.ru', '/scripts/XML_dynamic.asp', {
      'date_req1': dateLabel(start).replaceAll('.', '/'),
      'date_req2': dateLabel(end).replaceAll('.', '/'),
      'VAL_NM_RQ': currency.id,
    });
    try {
      final response = await request(uri);
      return await parseInBackground(decodeBankXml(response.bodyBytes));
    } catch (error) {
      debugPrint('History XML source failed: $error');
      try {
        final response = await request(
          Uri.https(
            'money.robolatoriya.com',
            '/api/currency/${currency.code}/history',
            {'start': _isoDate(start), 'end': _isoDate(end)},
          ),
        );
        return await compute(History.fromJson, utf8.decode(response.bodyBytes));
      } catch (backupError) {
        throw Exception('XML: $error; JSON: $backupError');
      }
    }
  }
}
