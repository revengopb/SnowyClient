import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flashlauncher/core/services/minecraft_runtime_installer.dart';
import 'package:flashlauncher/core/services/minecraft_version_service.dart';

String hashOf(String value) => sha1.convert(utf8.encode(value)).toString();
String hashBytes(List<int> value) => sha1.convert(value).toString();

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
      const loggingBody = '{ "level": "info" }';
      final assetIndexBody = jsonEncode({
        'virtual': true,
        'map_to_resources': true,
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
          case 'logging.example':
            return http.Response(loggingBody, 200);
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
        'logging': {
          'client': {
            'argument': '-Dlog4j.configurationFile=\${path}',
            'file': {
              'id': 'client-1.21.xml',
              'url': 'https://logging.example/client.xml',
              'sha1': hashOf(loggingBody),
              'size': utf8.encode(loggingBody).length,
            },
          },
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
      expect(await result.loggingConfigFile!.readAsString(), loggingBody);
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
      expect(
        await File('${tempDirectory.path}/assets/virtual/test-index/sounds/test.ogg').readAsString(),
        assetBody,
      );
      expect(
        await File('${tempDirectory.path}/resources/sounds/test.ogg').readAsString(),
        assetBody,
      );
    });


    test('downloads and safely extracts selected native classifier', () async {
      final nativeBytes = utf8.encode('native-binary-placeholder');
      final archive = Archive()
        ..addFile(ArchiveFile('native/libsample.so', nativeBytes.length, nativeBytes))
        ..addFile(ArchiveFile('META-INF/MANIFEST.MF', 4, utf8.encode('meta')));
      final zipBytes = ZipEncoder().encode(archive);
      final clientBody = 'client-jar';
      final assetIndexBody = jsonEncode({'objects': {}});
      final client = MockClient((request) async {
        switch (request.url.host) {
          case 'client.example':
            return http.Response(clientBody, 200);
          case 'index.example':
            return http.Response(assetIndexBody, 200);
          case 'native.example':
            return http.Response.bytes(zipBytes, 200);
          default:
            return http.Response('not found', 404);
        }
      });
      final metadata = MinecraftVersionMetadata.fromJson({
        'id': '1.21.4',
        'mainClass': 'net.minecraft.client.main.Main',
        'assetIndex': {
          'id': 'empty-index',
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
            'natives': {'linux': 'natives-linux'},
            'extract': {'exclude': ['META-INF/']},
            'downloads': {
              'classifiers': {
                'natives-linux': {
                  'path': 'org/example/native/1.0/native-1.0-natives-linux.jar',
                  'url': 'https://native.example/native.jar',
                  'sha1': hashBytes(zipBytes),
                  'size': zipBytes.length,
                },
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

      expect(result.extractedNativeCount, 1);
      expect(
        await File('${result.nativesDirectory.path}/native/libsample.so')
            .readAsString(),
        'native-binary-placeholder',
      );
      expect(
        await File('${result.nativesDirectory.path}/META-INF/MANIFEST.MF')
            .exists(),
        isFalse,
      );
    }, skip: !Platform.isLinux);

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
