import 'package:flutter_test/flutter_test.dart';
import 'package:snowyclient/main.dart';

void main() {
  testWidgets('SnowyClient application starts', (tester) async {
    await tester.pumpWidget(const SnowyClientApp());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
