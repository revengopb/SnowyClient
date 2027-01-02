import 'dart:ffi';
import 'dart:io';

import '../models/launcher_instance.dart';
import 'minecraft_version_service.dart';

/// Builds Mojang metadata-based JVM and game arguments for a Vanilla profile.
/// Required files and native libraries must be installed before launch.
class MinecraftLaunchArgumentsBuilder {
  const MinecraftLaunchArgumentsBuilder();

  MinecraftLaunchConfiguration build({
    required LauncherInstance instance,
    required MinecraftVersionMetadata metadata,
    required Directory gameDirectory,
    required Directory librariesDirectory,
    required Directory assetsDirectory,
    required Directory nativesDirectory,
    required String username,
    required String uuid,
    required String accessToken,
    required String javaExecutable,
    String userType = 'msa',
    String versionType = 'release',
    String launcherName = 'FlashLauncher',
    String launcherVersion = '0.1.0',
    int maxMemoryMb = 2048,
    String? clientId,
    String? xuid,
    String? loggingConfigPath,
  }) {
    if (metadata.id != instance.minecraftVersion) {
      throw ArgumentError('Selected instance version does not match metadata.');
    }
    if (metadata.mainClass.isEmpty) {
      throw const FormatException('Minecraft mainClass is missing.');
    }
    if (username.trim().isEmpty || uuid.trim().isEmpty || accessToken.isEmpty) {
      throw const FormatException('A valid launcher account session is required.');
    }
    if (maxMemoryMb < 512) {
      throw ArgumentError.value(maxMemoryMb, 'maxMemoryMb', 'Must be at least 512 MB.');
    }

    final separator = Platform.isWindows ? ';' : ':';
    final classpathEntries = <String>[
      _clientJar(gameDirectory, metadata.id).path,
    ];
    for (final library in metadata.libraries) {
      if (!_isAllowed(library['rules'])) continue;
      final downloads = library['downloads'];
      if (downloads is! Map<String, dynamic>) continue;
      final artifact = downloads['artifact'];
      if (artifact is! Map<String, dynamic>) continue;
      final relativePath = artifact['path'];
      if (relativePath is! String || relativePath.isEmpty) continue;
      classpathEntries.add(_safeChild(librariesDirectory, relativePath).path);
    }

    final classpath = classpathEntries.join(separator);
    final values = <String, String>{
      'auth_player_name': username,
      'version_name': metadata.id,
      'game_directory': gameDirectory.path,
      'assets_root': assetsDirectory.path,
      'assets_index_name': metadata.assetIndex['id'] as String? ?? '',
      'auth_uuid': uuid.replaceAll('-', ''),
      'auth_access_token': accessToken,
      'clientid': clientId ?? '',
      'auth_xuid': xuid ?? '',
      'user_type': userType,
      'version_type': versionType,
      'natives_directory': nativesDirectory.path,
      'launcher_name': launcherName,
      'launcher_version': launcherVersion,
      'classpath': classpath,
      'classpath_separator': separator,
      'library_directory': librariesDirectory.path,
    };

    final jvm = <String>['-Xms512M', '-Xmx' + maxMemoryMb.toString() + 'M'];
    final modernJvm = metadata.arguments['jvm'];
    if (modernJvm is List) {
      jvm.addAll(_resolveArgumentList(modernJvm, values));
    } else {
      jvm.addAll([
        '-Djava.library.path=' + nativesDirectory.path,
        '-cp',
        classpath,
      ]);
    }

    final loggingClient = metadata.logging['client'];
    final loggingArgument = loggingClient is Map
        ? loggingClient['argument']
        : null;
    if (loggingArgument is String && loggingConfigPath != null) {
      jvm.add(_substitute(
        loggingArgument,
        {...values, 'path': loggingConfigPath},
      ));
    }

    final game = <String>[];
    final modernGame = metadata.arguments['game'];
    if (modernGame is List) {
      game.addAll(_resolveArgumentList(modernGame, values));
    } else {
      final legacy = metadata.minecraftArguments;
      if (legacy == null || legacy.isEmpty) {
        throw const FormatException('Minecraft game arguments are missing.');
      }
      game.addAll(_replaceLegacyArguments(legacy, values));
    }

    return MinecraftLaunchConfiguration(
      javaExecutable: javaExecutable,
      workingDirectory: gameDirectory.path,
      mainClass: metadata.mainClass,
      arguments: List.unmodifiable([...jvm, metadata.mainClass, ...game]),
      classpath: List.unmodifiable(classpathEntries),
    );
  }

  List<String> _resolveArgumentList(List raw, Map<String, String> values) {
    final result = <String>[];
    for (final item in raw) {
      if (item is String) {
        result.add(_substitute(item, values));
      } else if (item is Map) {
        if (!_isAllowed(item['rules'])) continue;
        final value = item['value'];
        if (value is String) {
          result.add(_substitute(value, values));
        } else if (value is List) {
          for (final entry in value.whereType<String>()) {
            result.add(_substitute(entry, values));
          }
        }
      }
    }
    return result;
  }

  bool _isAllowed(Object? rawRules) {
    if (rawRules is! List || rawRules.isEmpty) return true;
    const featureValues = <String, bool>{
      'is_demo_user': false,
      'has_custom_resolution': false,
      'has_quick_plays_support': false,
      'is_quick_play_singleplayer': false,
      'is_quick_play_multiplayer': false,
      'is_quick_play_realms': false,
    };
    var allowed = false;
    for (final raw in rawRules) {
      if (raw is! Map) continue;
      final rawFeatures = raw['features'];
      if (rawFeatures is Map) {
        var featureMatch = true;
        for (final feature in rawFeatures.entries) {
          if (feature.value != (featureValues[feature.key.toString()] ?? false)) {
            featureMatch = false;
            break;
          }
        }
        if (!featureMatch) continue;
      }
      final os = raw['os'];
      if (os is Map) {
        final name = os['name'];
        if (name is String && name != _osName) continue;
        final arch = os['arch'];
        if (arch is String && !_architectureMatches(arch)) continue;
        final version = os['version'];
        if (version is String &&
            !RegExp(version).hasMatch(Platform.operatingSystemVersion)) {
          continue;
        }
      }
      final action = raw['action'];
      if (action == 'allow') allowed = true;
      if (action == 'disallow') allowed = false;
    }
    return allowed;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'osx';
    if (Platform.isLinux || Platform.isAndroid) return 'linux';
    return 'unknown';
  }

  bool _architectureMatches(String value) {
    final arch = Abi.current().toString().toLowerCase();
    if (value == 'x86') return arch.contains('ia32') || arch.contains('x86');
    if (value == 'x86_64') return arch.contains('x64') || arch.contains('x86_64');
    return arch.contains(value.toLowerCase());
  }

  String _substitute(String value, Map<String, String> values) {
    return value.replaceAllMapped(
      RegExp(r'\$\{([^}]+)\}'),
      (match) => values[match.group(1)] ?? match.group(0)!,
    );
  }

  List<String> _replaceLegacyArguments(String raw, Map<String, String> values) {
    return raw
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => _substitute(part, values))
        .toList();
  }

  File _clientJar(Directory gameDirectory, String version) =>
      File(gameDirectory.path + '/versions/' + version + '/' + version + '.jar');

  File _safeChild(Directory root, String relative) {
    final normalized = relative.replaceAll(r'\\', '/');
    final parts = normalized.split('/');
    if (normalized.startsWith('/') ||
        parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw const FormatException('Unsafe library artifact path.');
    }
    return File(root.path + '/' + parts.join(Platform.pathSeparator));
  }
}

class MinecraftLaunchConfiguration {
  const MinecraftLaunchConfiguration({
    required this.javaExecutable,
    required this.workingDirectory,
    required this.mainClass,
    required this.arguments,
    required this.classpath,
  });

  final String javaExecutable;
  final String workingDirectory;
  final String mainClass;
  final List<String> arguments;
  final List<String> classpath;
}
