import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flashlauncher/core/services/java_runtime_installer.dart';

void main() {
  test('downloads, verifies and extracts a desktop JRE package', () async {
    if (Platform.isAndroid || Platform.isIOS || Platform.isWindows) return;

    final temp = await Directory.systemTemp.createTemp('flash-java-runtime-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    final javaBytes = utf8.encode('java-binary');
    final archive = Archive()
      ..addFile(ArchiveFile('temurin-jre/bin/java', javaBytes.length, javaBytes));
    final archiveBytes = ZipEncoder().encode(archive);
    final checksum = sha256.convert(archiveBytes).toString();

    final client = MockClient((request) async {
      if (request.url.host == 'api.adoptium.net') {
        return http.Response(jsonEncode([
          {
            'binary': {
              'package': {
                'link': 'https://runtime.example/temurin.zip',
                'checksum': checksum,
                'name': 'temurin.zip',
              },
            },
          },
        ]), 200);
      }
      if (request.url.host == 'runtime.example') {
        return http.Response.bytes(archiveBytes, 200);
      }
      return http.Response('not found', 404);
    });
    final installer = JavaRuntimeInstaller(client: client);
    addTearDown(installer.dispose);

    final java = await installer.install(
      majorVersion: 21,
      runtimeRoot: temp,
    );

    expect(await java.exists(), isTrue);
    expect(java.uri.pathSegments.last, 'java');
    expect(await java.readAsString(), 'java-binary');
  });
}
