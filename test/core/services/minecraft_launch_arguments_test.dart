import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flashlauncher/core/models/launcher_instance.dart';
import 'package:flashlauncher/core/services/minecraft_launch_arguments.dart';
import 'package:flashlauncher/core/services/minecraft_version_service.dart';

void main() {
  test('builds modern JVM and game arguments from version metadata', () {
    final metadata = MinecraftVersionMetadata.fromJson({
      'id': '1.21.4',
      'mainClass': 'net.minecraft.client.main.Main',
      'javaVersion': {'majorVersion': 21},
      'assetIndex': {'id': '1.21'},
      'logging': {
        'client': {
          'argument': r'-Dlog4j.configurationFile=${path}',
        },
      },
      'arguments': {
        'jvm': [
          r'-Djava.library.path=${natives_directory}',
          '-cp',
          r'${classpath}',
          {'rules': [{'action': 'allow', 'os': {'name': 'windows'}}], 'value': '-DwindowsOnly=true'},
          {'rules': [{'action': 'disallow', 'os': {'name': 'windows'}}], 'value': '-DnotWindows=true'}
        ],
        'game': [
          '--username', r'${auth_player_name}',
          '--gameDir', r'${game_directory}',
          '--assetsDir', r'${assets_root}',
          '--assetIndex', r'${assets_index_name}',
          '--uuid', r'${auth_uuid}',
          '--accessToken', r'${auth_access_token}',
          '--version', r'${version_name}',
          {'rules': [{'action': 'allow', 'features': {'has_quick_plays_support': true}}], 'value': '--quickPlaySingleplayer'},
        ],
      },
      'downloads': {'client': {'url': 'https://example.invalid/client.jar', 'sha1': 'a' * 40}},
      'libraries': [
        {'rules': [{'action': 'allow'}], 'downloads': {'artifact': {'path': 'org/example/lib/1/lib-1.jar'}}},
        {'rules': [{'action': 'disallow'}], 'downloads': {'artifact': {'path': 'org/example/no/1/no-1.jar'}}},
      ],
    });

    final root = Directory.systemTemp.createTempSync('snowy-args-');
    try {
      final instance = LauncherInstance(
        id: 'test',
        name: 'Test',
        minecraftVersion: '1.21.4',
        createdAt: DateTime.utc(2027),
      );
      final config = const MinecraftLaunchArgumentsBuilder().build(
        instance: instance,
        metadata: metadata,
        gameDirectory: root,
        librariesDirectory: Directory('${root.path}/libraries'),
        assetsDirectory: Directory('${root.path}/assets'),
        nativesDirectory: Directory('${root.path}/natives'),
        username: 'SnowPlayer',
        uuid: '12345678-1234-1234-1234-123456789abc',
        accessToken: 'test-token',
        javaExecutable: 'java',
        loggingConfigPath: '${root.path}/assets/log_configs/client.xml',
      );

      expect(config.mainClass, 'net.minecraft.client.main.Main');
      expect(config.arguments, contains('--username'));
      expect(config.arguments, contains('SnowPlayer'));
      expect(config.arguments, contains(root.path));
      expect(config.arguments, contains('12345678123412341234123456789abc'));
      expect(config.arguments, contains('test-token'));
      expect(config.arguments, isNot(contains('--quickPlaySingleplayer')));
      expect(config.arguments, contains('-Dlog4j.configurationFile=${root.path}/assets/log_configs/client.xml'));
      expect(config.arguments, isNot(contains(r'${auth_player_name}')));
      expect(config.classpath.length, 2);
      expect(config.classpath.last, contains('lib-1.jar'));
      expect(config.classpath.any((path) => path.contains('no-1.jar')), isFalse);
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('rejects account data missing from launch request', () {
    final metadata = MinecraftVersionMetadata.fromJson({
      'id': '1.21.4',
      'mainClass': 'example.Main',
      'assetIndex': {'id': '1.21'},
      'arguments': {'jvm': [], 'game': []},
    });
    final root = Directory.systemTemp.createTempSync('snowy-args-');
    final instance = LauncherInstance(
      id: 'test',
      name: 'Test',
      minecraftVersion: '1.21.4',
      createdAt: DateTime.utc(2027),
    );
    expect(
      () => const MinecraftLaunchArgumentsBuilder().build(
        instance: instance,
        metadata: metadata,
        gameDirectory: root,
        librariesDirectory: Directory('${root.path}/libraries'),
        assetsDirectory: Directory('${root.path}/assets'),
        nativesDirectory: Directory('${root.path}/natives'),
        username: '',
        uuid: '',
        accessToken: '',
        javaExecutable: 'java',
      ),
      throwsFormatException,
    );
    root.deleteSync(recursive: true);
  });
}
