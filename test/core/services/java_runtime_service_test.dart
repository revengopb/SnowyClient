import 'package:flutter_test/flutter_test.dart';
import 'package:flashlauncher/core/services/java_runtime_service.dart';

void main() {
  const service = JavaRuntimeService();

  test('parses modern Java version output', () {
    expect(service.parseMajorVersion('openjdk version "21.0.2" 2024-01-16'), 21);
    expect(service.parseMajorVersion('java version "17.0.9"'), 17);
  });

  test('parses legacy Java 8 version output', () {
    expect(service.parseMajorVersion('java version "1.8.0_402"'), 8);
  });

  test('returns null for unknown version output', () {
    expect(service.parseMajorVersion('not a java version'), isNull);
  });
}
