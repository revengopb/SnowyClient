import 'package:flutter_test/flutter_test.dart';
import 'package:flashlauncher/main.dart';

void main() {
  testWidgets('FlashLauncher application starts', (tester) async {
    await tester.pumpWidget(const FlashLauncherApp());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
