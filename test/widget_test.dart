import 'package:flutter/material.dart';
import 'package:currency_tracker/load_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('retry calls the loader', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LoadError(retry: () => calls++)),
      ),
    );
    await tester.tap(find.text('Повторить'));
    expect(calls, 1);
  });
}
