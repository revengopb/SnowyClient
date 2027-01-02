import 'dart:convert';

import 'package:http/http.dart' as http;

/// Mojang's official version manifest and per-version metadata resolver.
///
/// This stage resolves metadata only. It does not yet download libraries,
/// assets, natives, or start a game.
class MinecraftVersionService {
  MinecraftVersionService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static final Uri _manifestUri = Uri.parse(
    'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json',
  );

  Future<MinecraftVersionManifest> getManifest() async {
    final response = await _client
        .get(_manifestUri, headers: _headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw Exception('Minecraft version manifest returned HTTP ${response.statusCode}.');
    }
    return MinecraftVersionManifest.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<MinecraftVersionMetadata> getVersionMetadata(
    MinecraftVersionEntry version,
  ) async {
    final uri = Uri.parse(version.url);
    if (uri.scheme != 'https') {
      throw const FormatException('Minecraft metadata URL must use HTTPS.');
    }
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw Exception('Minecraft metadata returned HTTP ${response.statusCode}.');
    }
    final metadata = MinecraftVersionMetadata.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
    if (metadata.id != version.id) {
      throw const FormatException('Minecraft metadata version ID did not match the manifest.');
    }
    return metadata;
  }

  static const _headers = {
    'User-Agent': 'FlashLauncher/0.1.0 (https://github.com/revengopb/FlashLauncher)',
    'Accept': 'application/json',
  };

  void dispose() => _client.close();
}

class MinecraftVersionManifest {
  const MinecraftVersionManifest({
    required this.latestRelease,
    required this.latestSnapshot,
    required this.versions,
  });

  final String latestRelease;
  final String latestSnapshot;
  final List<MinecraftVersionEntry> versions;

  factory MinecraftVersionManifest.fromJson(Map<String, dynamic> json) {
    final latest = json['latest'] as Map<String, dynamic>? ?? {};
    final entries = (json['versions'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(MinecraftVersionEntry.fromJson)
        .toList(growable: false);
    return MinecraftVersionManifest(
      latestRelease: latest['release'] as String? ?? '',
      latestSnapshot: latest['snapshot'] as String? ?? '',
      versions: entries,
    );
  }

  List<MinecraftVersionEntry> get releases =>
      versions.where((version) => version.type == 'release').toList();

  List<MinecraftVersionEntry> get snapshots =>
      versions.where((version) => version.type == 'snapshot').toList();
}

class MinecraftVersionEntry {
  const MinecraftVersionEntry({
    required this.id,
    required this.type,
    required this.url,
    required this.time,
    required this.releaseTime,
  });

  final String id;
  final String type;
  final String url;
  final DateTime? time;
  final DateTime? releaseTime;

  factory MinecraftVersionEntry.fromJson(Map<String, dynamic> json) {
    return MinecraftVersionEntry(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'unknown',
      url: json['url'] as String? ?? '',
      time: DateTime.tryParse(json['time'] as String? ?? ''),
      releaseTime: DateTime.tryParse(json['releaseTime'] as String? ?? ''),
    );
  }
}

class MinecraftVersionMetadata {
  const MinecraftVersionMetadata({
    required this.id,
    required this.mainClass,
    required this.minecraftArguments,
    required this.arguments,
    required this.assetIndex,
    required this.downloads,
    required this.logging,
    required this.libraries,
    required this.javaMajorVersion,
  });

  final String id;
  final String mainClass;
  final String? minecraftArguments;
  final Map<String, dynamic> arguments;
  final Map<String, dynamic> assetIndex;
  final Map<String, dynamic> downloads;
  final Map<String, dynamic> logging;
  final List<Map<String, dynamic>> libraries;
  final int? javaMajorVersion;

  factory MinecraftVersionMetadata.fromJson(Map<String, dynamic> json) {
    final javaVersion = json['javaVersion'] as Map<String, dynamic>?;
    final rawLibraries = json['libraries'] as List<dynamic>? ?? [];
    return MinecraftVersionMetadata(
      id: json['id'] as String? ?? '',
      mainClass: json['mainClass'] as String? ?? '',
      minecraftArguments: json['minecraftArguments'] as String?,
      arguments: json['arguments'] as Map<String, dynamic>? ?? const {},
      assetIndex: json['assetIndex'] as Map<String, dynamic>? ?? const {},
      downloads: json['downloads'] as Map<String, dynamic>? ?? const {},
      logging: json['logging'] as Map<String, dynamic>? ?? const {},
      libraries: rawLibraries.whereType<Map<String, dynamic>>().toList(growable: false),
      javaMajorVersion: javaVersion?['majorVersion'] as int?,
    );
  }

  Map<String, dynamic>? get clientDownload =>
      downloads['client'] as Map<String, dynamic>?;

  String? get clientJarUrl => clientDownload?['url'] as String?;
  String? get clientJarSha1 => clientDownload?['sha1'] as String?;
}
