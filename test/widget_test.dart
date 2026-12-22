import 'package:currency_tracker/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the title', (tester) async {
    app.main();
    await tester.pump();
    expect(find.text('Курсы валют'), findsOneWidget);
  });
}
