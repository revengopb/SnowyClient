import 'package:flutter_test/flutter_test.dart';
import 'package:flashlauncher/core/services/minecraft_version_service.dart';

void main() {
  group('Minecraft version metadata models', () {
    test('manifest separates releases and snapshots', () {
      final manifest = MinecraftVersionManifest.fromJson({
        'latest': {'release': '1.21.4', 'snapshot': '25w01a'},
        'versions': [
          {
            'id': '1.21.4',
            'type': 'release',
            'url': 'https://example.com/release.json',
            'time': '2025-01-01T00:00:00+00:00',
            'releaseTime': '2025-01-01T00:00:00+00:00',
          },
          {
            'id': '25w01a',
            'type': 'snapshot',
            'url': 'https://example.com/snapshot.json',
          },
        ],
      });

      expect(manifest.latestRelease, '1.21.4');
      expect(manifest.latestSnapshot, '25w01a');
      expect(manifest.releases.map((version) => version.id), ['1.21.4']);
      expect(manifest.snapshots.map((version) => version.id), ['25w01a']);
    });

    test('metadata exposes client download, libraries and Java version', () {
      final metadata = MinecraftVersionMetadata.fromJson({
        'id': '1.21.4',
        'mainClass': 'net.minecraft.client.main.Main',
        'javaVersion': {'majorVersion': 21},
        'assetIndex': {'id': '19', 'url': 'https://example.com/assets.json'},
        'downloads': {
          'client': {
            'url': 'https://example.com/client.jar',
            'sha1': 'abc123',
          },
        },
        'libraries': [
          {'name': 'org.example:sample:1.0'},
        ],
        'arguments': {'game': [], 'jvm': []},
      });

      expect(metadata.id, '1.21.4');
      expect(metadata.mainClass, 'net.minecraft.client.main.Main');
      expect(metadata.javaMajorVersion, 21);
      expect(metadata.clientJarUrl, 'https://example.com/client.jar');
      expect(metadata.clientJarSha1, 'abc123');
      expect(metadata.libraries, hasLength(1));
    });
  });
}
