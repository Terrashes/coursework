import 'dart:convert';

class Currency {
  const Currency(this.id, this.code, this.name, this.rate, this.previous);

  final String id, code, name;
  final double rate;
  final double? previous;

  static const rub = Currency('', 'RUB', 'Российский рубль', 1, 1);

  factory Currency.fromJson(Map<String, dynamic> json) {
    // The bank can quote 10, 100 or even 10000 units at once.
    final units = positive(json['Nominal']);
    return Currency(
      json['ID'],
      json['CharCode'],
      json['Name'],
      positive(json['Value']) / units,
      json['Previous'] == null ? null : positive(json['Previous']) / units,
    );
  }

  double convert(double amount, Currency to) {
    if (!amount.isFinite || amount < 0) throw ArgumentError.value(amount);
    return amount * rate / to.rate;
  }

  bool matches(String query) {
    final text = query.trim().toLowerCase();
    return code.toLowerCase().contains(text) ||
        name.toLowerCase().contains(text);
  }
}

double positive(Object? value) {
  final number = double.tryParse(value.toString().replaceAll(',', '.'));
  if (number == null || !number.isFinite || number <= 0) {
    throw const FormatException('Expected a positive number');
  }
  return number;
}

String dateLabel(DateTime day) => [
  day.day,
  day.month,
  day.year,
].map((n) => n.toString().padLeft(2, '0')).join('.');

class Rates {
  Rates(this.date, this.items);
  final DateTime date;
  final List<Currency> items;

  factory Rates.parse(String body) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final values = data['Valute'] as Map<String, dynamic>;
    if (values.isEmpty) throw const FormatException('Empty list');
    final items = values.values.map((v) => Currency.fromJson(v)).toList();
    items.sort((a, b) => a.code.compareTo(b.code));
    // Keep the date printed by the bank regardless of the phone's time zone.
    return Rates(DateTime.parse(data['Date'].substring(0, 10)), items);
  }
}
