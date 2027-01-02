import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/launcher_instance.dart';
import '../storage/instance_repository.dart';

class ModpackInstallResult {
  const ModpackInstallResult({
    required this.instance,
    required this.directory,
    required this.downloadedFiles,
  });

  final LauncherInstance instance;
  final Directory directory;
  final int downloadedFiles;
}

/// Installs the client-side contents of a Modrinth .mrpack archive.
/// Server-only and optional files are intentionally not installed.
class ModpackInstaller {
  ModpackInstaller({
    http.Client? client,
    InstanceRepository? repository,
  })  : _client = client ?? http.Client(),
        _repository = repository ?? InstanceRepository();

  final http.Client _client;
  final InstanceRepository _repository;

  static const _userAgent =
      'FlashLauncher/0.1.0 (https://github.com/revengopb/FlashLauncher)';
  static const int _maxArchiveBytes = 250 * 1024 * 1024;
  static const int _maxSingleFileBytes = 512 * 1024 * 1024;

  Future<ModpackInstallResult> installFromBytes({
    required List<int> archiveBytes,
    required String projectId,
    required String projectName,
  }) async {
    if (archiveBytes.length > _maxArchiveBytes) {
      throw const FormatException('Modpack archive is larger than the 250 MB safety limit.');
    }

    final archive = ZipDecoder().decodeBytes(archiveBytes, verify: true);
    ArchiveFile? indexFile;
    for (final entry in archive.files) {
      if (entry.name == 'modrinth.index.json' && entry.isFile) {
        indexFile = entry;
        break;
      }
    }
    if (indexFile == null) {
      throw const FormatException('This archive is missing modrinth.index.json.');
    }

    final index = jsonDecode(utf8.decode(indexFile.content as List<int>))
        as Map<String, dynamic>;
    if (index['formatVersion'] != 1) {
      throw const FormatException('This Modrinth modpack format version is not supported.');
    }

    final dependencies = index['dependencies'] as Map<String, dynamic>? ?? {};
    final minecraftVersion = dependencies['minecraft'] as String?;
    if (minecraftVersion == null || minecraftVersion.isEmpty) {
      throw const FormatException('The modpack does not specify a Minecraft version.');
    }

    final loaderEntry = dependencies.entries.firstWhere(
      (entry) => entry.key != 'minecraft',
      orElse: () => const MapEntry<String, dynamic>('vanilla', null),
    );
    final loader = switch (loaderEntry.key.toLowerCase()) {
      'fabric-loader' => 'Fabric',
      'forge' => 'Forge',
      'neoforge' => 'NeoForge',
      'quilt-loader' => 'Quilt',
      _ => 'Vanilla',
    };
    final loaderVersion = loaderEntry.value?.toString();

    final support = await getApplicationSupportDirectory();
    final root = Directory(
      '${support.path}${Platform.pathSeparator}instances',
    );
    await root.create(recursive: true);

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final safeName = _safeSegment(projectName);
    final instanceDirectory = Directory(
      '${root.path}${Platform.pathSeparator}${safeName}_$id',
    );
    await instanceDirectory.create(recursive: true);

    var downloadedCount = 0;
    try {
      final packFiles = (index['files'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>();
      for (final item in packFiles) {
        final environment = item['env'] as Map<String, dynamic>? ?? {};
        if (environment['client'] == 'unsupported' ||
            environment['client'] == 'optional') {
          continue;
        }

        final relativePath = _safeRelativePath(item['path'] as String? ?? '');
        final hashes = item['hashes'] as Map<String, dynamic>? ?? {};
        final expectedSha1 = hashes['sha1'] as String?;
        final urls = (item['downloads'] as List<dynamic>? ?? [])
            .whereType<String>()
            .toList();
        if (expectedSha1 == null || urls.isEmpty) {
          throw FormatException('A modpack file is missing its SHA-1 or download URL: $relativePath');
        }

        final bytes = await _downloadVerified(urls, expectedSha1);
        final output = File(
          '${instanceDirectory.path}${Platform.pathSeparator}${relativePath.replaceAll('/', Platform.pathSeparator)}',
        );
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes, flush: true);
        downloadedCount++;
      }

      final overrides = <String>['overrides', 'client-overrides'];
      for (final folder in overrides) {
        for (final entry in archive.files) {
          if (!entry.isFile || !entry.name.startsWith('$folder/')) continue;
          final relative = _safeRelativePath(entry.name.substring(folder.length + 1));
          final output = File(
            '${instanceDirectory.path}${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}',
          );
          await output.parent.create(recursive: true);
          await output.writeAsBytes(entry.content as List<int>, flush: true);
        }
      }

      final instance = LauncherInstance(
        id: id,
        name: projectName,
        minecraftVersion: minecraftVersion,
        loader: loader,
        loaderVersion: loaderVersion,
        createdAt: DateTime.now(),
        modpackProjectId: projectId,
      );
      await _repository.upsert(instance);
      return ModpackInstallResult(
        instance: instance,
        directory: instanceDirectory,
        downloadedFiles: downloadedCount,
      );
    } catch (_) {
      if (await instanceDirectory.exists()) {
        await instanceDirectory.delete(recursive: true);
      }
      rethrow;
    }
  }

  Future<List<int>> _downloadVerified(List<String> urls, String expectedSha1) async {
    Object? lastError;
    for (final url in urls) {
      try {
        final uri = Uri.parse(url);
        if (uri.scheme != 'https') {
          throw const FormatException('Modpack file downloads must use HTTPS.');
        }
        final response = await _client.get(uri, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(minutes: 3));
        if (response.statusCode != 200) {
          throw HttpException('Download returned HTTP ${response.statusCode}.');
        }
        if (response.bodyBytes.length > _maxSingleFileBytes) {
          throw const FormatException('A modpack file exceeds the 512 MB safety limit.');
        }
        final actual = sha1.convert(response.bodyBytes).toString();
        if (actual.toLowerCase() != expectedSha1.toLowerCase()) {
          throw const FormatException('A downloaded modpack file failed SHA-1 verification.');
        }
        return response.bodyBytes;
      } catch (error) {
        lastError = error;
      }
    }
    throw Exception('Could not download a verified modpack file: $lastError');
  }

  String _safeSegment(String value) {
    final safe = value.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_');
    return safe.isEmpty ? 'Modpack' : safe.substring(0, safe.length > 60 ? 60 : safe.length);
  }

  String _safeRelativePath(String value) {
    final normalized = value.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
      throw FormatException('Unsafe modpack path: $value');
    }
    final segments = normalized.split('/');
    if (segments.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw FormatException('Unsafe modpack path: $value');
    }
    return segments.join('/');
  }

  void dispose() => _client.close();
}
