import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'minecraft_version_service.dart';

typedef MinecraftDownloadProgress = void Function(
  int completed,
  int total,
  String currentFile,
);

/// Downloads the official client, library artifacts and indexed assets.
///
/// This service prepares files only; it does not resolve Java runtimes,
/// extract native libraries, evaluate launcher rules, or start Minecraft.
class MinecraftRuntimeInstaller {
  MinecraftRuntimeInstaller({
    required Directory gameDirectory,
    http.Client? client,
  })  : _gameDirectory = gameDirectory,
        _client = client ?? http.Client();

  final Directory _gameDirectory;
  final http.Client _client;

  Future<MinecraftInstallResult> install(
    MinecraftVersionMetadata metadata, {
    MinecraftDownloadProgress? onProgress,
  }) async {
    if (metadata.id.isEmpty) {
      throw const FormatException('Minecraft version ID is missing.');
    }

    final clientDownload = metadata.clientDownload;
    if (clientDownload == null) {
      throw const FormatException('This version has no downloadable client JAR.');
    }

    final tasks = <_DownloadTask>[];
    final clientUrl = _httpsUrl(clientDownload['url']);
    final clientSha1 = _requiredSha1(clientDownload['sha1']);
    tasks.add(_DownloadTask(
      url: clientUrl,
      destination: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      sha1: clientSha1,
      size: _optionalSize(clientDownload['size']),
      label: 'Minecraft client',
    ));

    var libraryCount = 0;
    for (final library in metadata.libraries) {
      final downloads = library['downloads'];
      if (downloads is! Map<String, dynamic>) continue;
      final artifact = downloads['artifact'];
      if (artifact is! Map<String, dynamic>) continue;
      final path = artifact['path'];
      final url = artifact['url'];
      final hash = artifact['sha1'];
      if (path is! String || path.isEmpty) {
        throw const FormatException('A library artifact has no path.');
      }
      tasks.add(_DownloadTask(
        url: _httpsUrl(url),
        destination: _safeFile('libraries/$path'),
        sha1: _requiredSha1(hash),
        size: _optionalSize(artifact['size']),
        label: 'Library $path',
      ));
      libraryCount++;
    }

    final assetIndexUrl = _httpsUrl(metadata.assetIndex['url']);
    final assetIndexId = metadata.assetIndex['id'];
    if (assetIndexId is! String || assetIndexId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(assetIndexId)) {
      throw const FormatException('Minecraft asset index ID is invalid.');
    }
    final assetIndexTask = _DownloadTask(
      url: assetIndexUrl,
      destination: _safeFile('assets/indexes/$assetIndexId.json'),
      sha1: _requiredSha1(metadata.assetIndex['sha1']),
      size: _optionalSize(metadata.assetIndex['size']),
      label: 'Asset index',
    );

    // Fetch and validate the index before constructing its object downloads.
    await _download(assetIndexTask);
    final indexFile = assetIndexTask.destination;
    final decoded = jsonDecode(await indexFile.readAsString());
    if (decoded is! Map<String, dynamic> || decoded['objects'] is! Map) {
      throw const FormatException('Minecraft asset index is malformed.');
    }

    final objects = decoded['objects'] as Map;
    for (final entry in objects.entries) {
      final object = entry.value;
      if (object is! Map) continue;
      final hash = _requiredSha1(object['hash']);
      final relative = '${hash.substring(0, 2)}/$hash';
      tasks.add(_DownloadTask(
        url: _httpsUrl('https://resources.download.minecraft.net/$relative'),
        destination: _safeFile('assets/objects/$relative'),
        sha1: hash,
        size: _optionalSize(object['size']),
        label: 'Asset $hash',
      ));
    }

    var completed = 0;
    final total = tasks.length;
    for (final task in tasks) {
      await _download(task);
      completed++;
      onProgress?.call(completed, total, task.label);
    }

    return MinecraftInstallResult(
      versionId: metadata.id,
      clientJar: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      libraryCount: libraryCount,
      assetCount: objects.length,
      downloadedFileCount: completed + 1,
    );
  }

  Future<void> _download(_DownloadTask task) async {
    await task.destination.parent.create(recursive: true);
    if (await task.destination.exists() &&
        await _matches(task.destination, task.sha1, task.size)) {
      return;
    }

    final temporary = File('${task.destination.path}.part');
    if (await temporary.exists()) await temporary.delete();

    try {
      final request = http.Request('GET', task.url)
        ..headers.addAll(const {
          'User-Agent': 'FlashLauncher/0.1.0',
          'Accept': '*/*',
        });
      final response = await _client.send(request).timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw HttpException(
          'Download failed with HTTP ${response.statusCode}: ${task.label}',
          uri: task.url,
        );
      }

      final sink = temporary.openWrite();
      try {
        await response.stream.pipe(sink);
      } catch (_) {
        await sink.close();
        rethrow;
      }

      if (!await _matches(temporary, task.sha1, task.size)) {
        throw const FormatException('Downloaded file failed SHA-1 or size verification.');
      }
      if (await task.destination.exists()) await task.destination.delete();
      await temporary.rename(task.destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<bool> _matches(File file, String expectedSha1, int? expectedSize) async {
    if (!await file.exists()) return false;
    if (expectedSize != null && await file.length() != expectedSize) return false;
    final digest = await sha1.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedSha1;
  }

  File _safeFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\\\', '/');
    final segments = normalized.split('/');
    if (normalized.startsWith('/') ||
        segments.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw const FormatException('Unsafe Minecraft download path.');
    }
    return File('${_gameDirectory.path}/${segments.join(Platform.pathSeparator)}');
  }

  Uri _httpsUrl(Object? value) {
    if (value is! String) {
      throw const FormatException('A Minecraft download URL is missing.');
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Minecraft download URLs must use HTTPS.');
    }
    return uri;
  }

  String _requiredSha1(Object? value) {
    if (value is! String || !RegExp(r'^[a-fA-F0-9]{40}$').hasMatch(value)) {
      throw const FormatException('A valid SHA-1 checksum is missing.');
    }
    return value.toLowerCase();
  }

  int? _optionalSize(Object? value) {
    if (value == null) return null;
    if (value is int && value >= 0) return value;
    throw const FormatException('A download size is invalid.');
  }

  void dispose() => _client.close();
}

class MinecraftInstallResult {
  const MinecraftInstallResult({
    required this.versionId,
    required this.clientJar,
    required this.libraryCount,
    required this.assetCount,
    required this.downloadedFileCount,
  });

  final String versionId;
  final File clientJar;
  final int libraryCount;
  final int assetCount;
  final int downloadedFileCount;
}

class _DownloadTask {
  const _DownloadTask({
    required this.url,
    required this.destination,
    required this.sha1,
    required this.size,
    required this.label,
  });

  final Uri url;
  final File destination;
  final String sha1;
  final int? size;
  final String label;
}
