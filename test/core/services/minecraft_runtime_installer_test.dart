import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:snowyclient/core/services/minecraft_runtime_installer.dart';
import 'package:snowyclient/core/services/minecraft_version_service.dart';

String hashOf(String value) => sha1.convert(utf8.encode(value)).toString();

void main() {
  group('MinecraftRuntimeInstaller', () {
    late Directory tempDirectory;

    setUp(() async {
      tempDirectory = await Directory.systemTemp.createTemp('snowy-runtime-');
    });

    tearDown(() async {
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test('downloads client, library and asset with checksum verification', () async {
      const clientBody = 'client-jar-placeholder';
      const libraryBody = 'library-placeholder';
      const assetBody = 'asset-placeholder';
      final assetIndexBody = jsonEncode({
        'objects': {
          'sounds/test.ogg': {
            'hash': hashOf(assetBody),
            'size': utf8.encode(assetBody).length,
          },
        },
      });

      final client = MockClient((request) async {
        switch (request.url.host) {
          case 'client.example':
            return http.Response(clientBody, 200);
          case 'library.example':
            return http.Response(libraryBody, 200);
          case 'index.example':
            return http.Response(assetIndexBody, 200);
          case 'resources.download.minecraft.net':
            return http.Response(assetBody, 200);
          default:
            return http.Response('not found', 404);
        }
      });

      final metadata = MinecraftVersionMetadata.fromJson({
        'id': '1.21.4',
        'mainClass': 'net.minecraft.client.main.Main',
        'assetIndex': {
          'id': 'test-index',
          'url': 'https://index.example/assets.json',
          'sha1': hashOf(assetIndexBody),
          'size': utf8.encode(assetIndexBody).length,
        },
        'downloads': {
          'client': {
            'url': 'https://client.example/client.jar',
            'sha1': hashOf(clientBody),
            'size': utf8.encode(clientBody).length,
          },
        },
        'libraries': [
          {
            'downloads': {
              'artifact': {
                'path': 'org/example/sample/1.0/sample-1.0.jar',
                'url': 'https://library.example/sample.jar',
                'sha1': hashOf(libraryBody),
                'size': utf8.encode(libraryBody).length,
              },
            },
          },
        ],
      });

      final installer = MinecraftRuntimeInstaller(
        gameDirectory: tempDirectory,
        client: client,
      );
      final result = await installer.install(metadata);

      expect(result.versionId, '1.21.4');
      expect(result.libraryCount, 1);
      expect(result.assetCount, 1);
      expect(await result.clientJar.readAsString(), clientBody);
      expect(
        await File(
          '${tempDirectory.path}/libraries/org/example/sample/1.0/sample-1.0.jar',
        ).readAsString(),
        libraryBody,
      );
      expect(
        await File(
          '${tempDirectory.path}/assets/objects/${hashOf(assetBody).substring(0, 2)}/${hashOf(assetBody)}',
        ).readAsString(),
        assetBody,
      );
    });

    test('rejects non-HTTPS download URLs', () async {
      final metadata = MinecraftVersionMetadata.fromJson({
        'id': '1.21.4',
        'assetIndex': {
          'id': 'test-index',
          'url': 'https://index.example/assets.json',
          'sha1': 'a' * 40,
        },
        'downloads': {
          'client': {
            'url': 'http://client.example/client.jar',
            'sha1': 'b' * 40,
          },
        },
      });
      final installer = MinecraftRuntimeInstaller(
        gameDirectory: tempDirectory,
        client: MockClient((_) async => http.Response('', 200)),
      );

      expect(
        () => installer.install(metadata),
        throwsFormatException,
      );
    });
  });
}
