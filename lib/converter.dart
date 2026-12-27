import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'rates.dart';

class Converter extends StatefulWidget {
  const Converter(this.rates, {super.key});
  final Rates rates;
  @override
  State<Converter> createState() => _ConverterState();
}

class _ConverterState extends State<Converter> {
  static const shareChannel = MethodChannel('currency_tracker/share');

  Future<void> share(String text) async {
    try {
      await shareChannel.invokeMethod<void>('shareText', text);
    } on PlatformException {
      showShareError();
    } on MissingPluginException {
      showShareError();
    }
  }

  void showShareError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Не удалось открыть меню отправки')),
    );
  }

  late String from = widget.rates.items
      .firstWhere(
        (item) => item.code == 'USD',
        orElse: () => widget.rates.items.first,
      )
      .code;
  String to = 'RUB';
  String input = '1';
  double turns = 0;

  Widget picker(String code, String label, ValueChanged<String> select) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$code'),
      initialValue: code,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final item in [Currency.rub, ...widget.rates.items])
          DropdownMenuItem(
            value: item.code,
            child: Text(
              '${item.code} · ${item.name}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => setState(() => select(value!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currencies = {
      for (final item in [Currency.rub, ...widget.rates.items]) item.code: item,
    };
    final amount = double.tryParse(input.replaceAll(',', '.'));
    final valid = amount != null && amount.isFinite && amount >= 0;
    final result = valid
        ? currencies[from]!.convert(amount, currencies[to]!)
        : null;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Конвертер', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 24),
        TextFormField(
          initialValue: input,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) => setState(() => input = value),
          decoration: InputDecoration(
            labelText: 'Сумма',
            errorText: valid ? null : 'Введите неотрицательное число',
          ),
        ),
        const SizedBox(height: 16),
        picker(from, 'Из', (value) => from = value),
        Center(
          child: IconButton.filled(
            tooltip: 'Поменять местами',
            onPressed: () => setState(() {
              final oldFrom = from;
              from = to;
              to = oldFrom;
              turns += 0.5;
            }),
            icon: AnimatedRotation(
              turns: turns,
              duration: const Duration(milliseconds: 300),
              child: const Icon(Icons.swap_vert),
            ),
          ),
        ),
        picker(to, 'В', (value) => to = value),
        const SizedBox(height: 24),
        Card(
          color: const Color(0xff094b42),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'По курсу на ${dateLabel(widget.rates.date)}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                FittedBox(
                  child: Text(
                    result != null && result.isFinite
                        ? '${result.toStringAsFixed(2)} $to'
                        : '—',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          TextButton.icon(
            icon: const Icon(Icons.share_outlined),
            label: const Text('Поделиться результатом'),
            onPressed: result != null && result.isFinite
                ? () => share(
                    '${input.trim()} $from = ${result.toStringAsFixed(2)} $to\n'
                    'Курс ЦБ РФ на ${dateLabel(widget.rates.date)}',
                  )
                : null,
          ),
      ],
    );
  }
}
