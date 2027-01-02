import 'dart:convert';
import 'dart:io';

import 'dart:ffi';

import 'package:archive/archive.dart';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'minecraft_version_service.dart';

typedef MinecraftDownloadProgress = void Function(
  int completed,
  int total,
  String currentFile,
);

/// Downloads official game files and extracts platform-selected native libraries.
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
    final nativeArchives = <_NativeArchive>[];
    for (final library in metadata.libraries) {
      if (!_isAllowed(library['rules'])) continue;
      final downloads = library['downloads'];
      if (downloads is! Map<String, dynamic>) continue;
      final artifact = downloads['artifact'];
      if (artifact is Map<String, dynamic>) {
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

      final nativeClassifier = _nativeClassifier(library['natives']);
      final classifiers = downloads['classifiers'];
      if (nativeClassifier != null && classifiers is Map) {
        final native = classifiers[nativeClassifier];
        if (native is Map<String, dynamic>) {
          final nativePath = native['path'];
          if (nativePath is String && nativePath.isNotEmpty) {
            final archiveFile = _safeFile('libraries/$nativePath');
            tasks.add(_DownloadTask(
              url: _httpsUrl(native['url']),
              destination: archiveFile,
              sha1: _requiredSha1(native['sha1']),
              size: _optionalSize(native['size']),
              label: 'Native library $nativePath',
            ));
            nativeArchives.add(_NativeArchive(
              file: archiveFile,
              exclusions: (library['extract'] is Map &&
                      (library['extract'] as Map)['exclude'] is List)
                  ? ((library['extract'] as Map)['exclude'] as List)
                      .whereType<String>().toList()
                  : const <String>[],
            ));
          }
        }
      }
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

    File? loggingConfigFile;
    final loggingClient = metadata.logging['client'];
    if (loggingClient is Map<String, dynamic>) {
      final loggingDownload = loggingClient['file'];
      if (loggingDownload is Map<String, dynamic>) {
        final loggingId = loggingDownload['id'];
        if (loggingId is! String ||
            !RegExp(r'^[A-Za-z0-9._-]+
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

    var completed = 1;
    var nextTask = 0;
    final total = tasks.length + 1;
    onProgress?.call(completed, total, assetIndexTask.label);
    final workerCount = tasks.length < 6 ? tasks.length : 6;
    await Future.wait(List.generate(workerCount, (_) async {
      while (true) {
        final taskIndex = nextTask++;
        if (taskIndex >= tasks.length) return;
        final task = tasks[taskIndex];
        await _download(task);
        completed++;
        onProgress?.call(completed, total, task.label);
      }
    }));

    final virtualAssets = decoded['virtual'] == true;
    final mapToResources = decoded['map_to_resources'] == true;
    if (virtualAssets || mapToResources) {
      for (final entry in objects.entries) {
        final objectName = entry.key;
        if (objectName is! String || objectName.isEmpty) continue;
        final object = entry.value;
        if (object is! Map) continue;
        final hash = _requiredSha1(object['hash']);
        final source = _safeFile('assets/objects/${hash.substring(0, 2)}/$hash');
        if (virtualAssets) {
          final target = _safeFile('assets/virtual/$assetIndexId/$objectName');
          await target.parent.create(recursive: true);
          if (!await target.exists()) await source.copy(target.path);
        }
        if (mapToResources) {
          final target = _safeFile('resources/$objectName');
          await target.parent.create(recursive: true);
          if (!await target.exists()) await source.copy(target.path);
        }
      }
    }

    final nativesDirectory = _safeDirectory('versions/${metadata.id}/natives');
    var extractedNativeCount = 0;
    for (final nativeArchive in nativeArchives) {
      extractedNativeCount += await _extractNatives(
        nativeArchive,
        nativesDirectory,
      );
    }

    return MinecraftInstallResult(
      versionId: metadata.id,
      clientJar: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      libraryCount: libraryCount,
      assetCount: objects.length,
      downloadedFileCount: completed,
      nativesDirectory: nativesDirectory,
      extractedNativeCount: extractedNativeCount,
      loggingConfigFile: loggingConfigFile,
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
        await response.stream.timeout(const Duration(minutes: 2)).pipe(sink);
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
    for (final rule in rawRules) {
      if (rule is! Map) continue;
      final rawFeatures = rule['features'];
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
      final os = rule['os'];
      if (os is Map) {
        final name = os['name'];
        if (name is String && name != _osName) continue;
        final arch = os['arch'];
        if (arch is String && !_matchesArchitecture(arch)) continue;
        final version = os['version'];
        if (version is String &&
            !RegExp(version).hasMatch(Platform.operatingSystemVersion)) continue;
      }
      if (rule['action'] == 'allow') allowed = true;
      if (rule['action'] == 'disallow') allowed = false;
    }
    return allowed;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'osx';
    if (Platform.isLinux || Platform.isAndroid) return 'linux';
    return 'unknown';
  }

  bool _matchesArchitecture(String value) {
    final arch = Abi.current().toString().toLowerCase();
    if (value == 'x86') return arch.contains('ia32') || arch == 'androidarm';
    if (value == 'x86_64') return arch.contains('x64') || arch.contains('x86_64');
    return arch.contains(value.toLowerCase());
  }

  String? _nativeClassifier(Object? rawNatives) {
    if (rawNatives is! Map) return null;
    final template = rawNatives[_osName];
    if (template is! String || template.isEmpty) return null;
    final arch = Abi.current().toString().split('.').last.toLowerCase();
    final archToken = (arch.contains('64') || arch.contains('x64')) ? '64' : '32';
    return template.replaceAll(r'${arch}', archToken);
  }

  Directory _safeDirectory(String relativePath) {
    final file = _safeFile('$relativePath/.directory');
    return file.parent;
  }

  Future<int> _extractNatives(
    _NativeArchive nativeArchive,
    Directory destination,
  ) async {
    final decoded = ZipDecoder().decodeBytes(await nativeArchive.file.readAsBytes());
    await destination.create(recursive: true);
    var count = 0;
    for (final entry in decoded) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.isEmpty || name.startsWith('/') ||
          name.split('/').any((part) => part == '..' || part == '.' || part.isEmpty || part.contains(':') || part.contains('\u0000'))) {
        continue;
      }
      final upperName = name.toUpperCase();
      if (nativeArchive.exclusions.any((prefix) =>
          name.startsWith(prefix.replaceAll('\\', '/'))) ||
          upperName.startsWith('META-INF/')) continue;
      final output = File('${destination.path}${Platform.pathSeparator}'
          '${name.split('/').join(Platform.pathSeparator)}');
      final resolved = output.absolute.path;
      final root = destination.absolute.path + Platform.pathSeparator;
      if (!resolved.startsWith(root)) {
        continue;
      }
      await output.parent.create(recursive: true);
      final content = entry.content;
      if (content is List<int>) {
        await output.writeAsBytes(content, flush: true);
        count++;
      }
    }
    return count;
  }

  File _safeFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    final segments = normalized.split('/');
    if (normalized.startsWith('/') ||
        segments.any((part) => part.isEmpty || part == '.' || part == '..' || part.contains(':') || part.contains('\u0000'))) {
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
    required this.nativesDirectory,
    required this.extractedNativeCount,
    this.loggingConfigFile,
  });

  final String versionId;
  final File clientJar;
  final int libraryCount;
  final int assetCount;
  final int downloadedFileCount;
  final Directory nativesDirectory;
  final int extractedNativeCount;
  final File? loggingConfigFile;
}

class _NativeArchive {
  const _NativeArchive({required this.file, required this.exclusions});
  final File file;
  final List<String> exclusions;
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

    var completed = 1;
    final total = tasks.length + 1;
    onProgress?.call(completed, total, assetIndexTask.label);
    for (final task in tasks) {
      await _download(task);
      completed++;
      onProgress?.call(completed, total, task.label);
    }

    final nativesDirectory = _safeDirectory('versions/${metadata.id}/natives');
    var extractedNativeCount = 0;
    for (final nativeArchive in nativeArchives) {
      extractedNativeCount += await _extractNatives(
        nativeArchive,
        nativesDirectory,
      );
    }

    return MinecraftInstallResult(
      versionId: metadata.id,
      clientJar: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      libraryCount: libraryCount,
      assetCount: objects.length,
      downloadedFileCount: completed,
      nativesDirectory: nativesDirectory,
      extractedNativeCount: extractedNativeCount,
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

  bool _isAllowed(Object? rawRules) {
    if (rawRules is! List || rawRules.isEmpty) return true;
    var allowed = false;
    for (final rule in rawRules) {
      if (rule is! Map) continue;
      final os = rule['os'];
      if (os is Map) {
        final name = os['name'];
        if (name is String && name != _osName) continue;
        final arch = os['arch'];
        if (arch is String && !_matchesArchitecture(arch)) continue;
        final version = os['version'];
        if (version is String &&
            !RegExp(version).hasMatch(Platform.operatingSystemVersion)) continue;
      }
      if (rule['action'] == 'allow') allowed = true;
      if (rule['action'] == 'disallow') allowed = false;
    }
    return allowed;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'osx';
    if (Platform.isLinux || Platform.isAndroid) return 'linux';
    return 'unknown';
  }

  bool _matchesArchitecture(String value) {
    final arch = Abi.current().toString().toLowerCase();
    if (value == 'x86') return arch.contains('ia32') || arch == 'androidarm';
    if (value == 'x86_64') return arch.contains('x64') || arch.contains('x86_64');
    return arch.contains(value.toLowerCase());
  }

  String? _nativeClassifier(Object? rawNatives) {
    if (rawNatives is! Map) return null;
    final template = rawNatives[_osName];
    if (template is! String || template.isEmpty) return null;
    final arch = Abi.current().toString().split('.').last.toLowerCase();
    final archToken = (arch.contains('64') || arch.contains('x64')) ? '64' : '32';
    return template.replaceAll(r'${arch}', archToken);
  }

  Directory _safeDirectory(String relativePath) {
    final file = _safeFile('$relativePath/.directory');
    return file.parent;
  }

  Future<int> _extractNatives(
    _NativeArchive nativeArchive,
    Directory destination,
  ) async {
    final decoded = ZipDecoder().decodeBytes(await nativeArchive.file.readAsBytes());
    await destination.create(recursive: true);
    var count = 0;
    for (final entry in decoded) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.isEmpty || name.startsWith('/') ||
          name.split('/').any((part) => part == '..' || part == '.' || part.isEmpty || part.contains(':') || part.contains('\u0000'))) {
        continue;
      }
      final upperName = name.toUpperCase();
      if (nativeArchive.exclusions.any((prefix) =>
          name.startsWith(prefix.replaceAll('\\', '/'))) ||
          upperName.startsWith('META-INF/')) continue;
      final output = File('${destination.path}${Platform.pathSeparator}'
          '${name.split('/').join(Platform.pathSeparator)}');
      final resolved = output.absolute.path;
      final root = destination.absolute.path + Platform.pathSeparator;
      if (!resolved.startsWith(root)) {
        continue;
      }
      await output.parent.create(recursive: true);
      final content = entry.content;
      if (content is List<int>) {
        await output.writeAsBytes(content, flush: true);
        count++;
      }
    }
    return count;
  }

  File _safeFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    final segments = normalized.split('/');
    if (normalized.startsWith('/') ||
        segments.any((part) => part.isEmpty || part == '.' || part == '..' || part.contains(':') || part.contains('\u0000'))) {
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
    required this.nativesDirectory,
    required this.extractedNativeCount,
  });

  final String versionId;
  final File clientJar;
  final int libraryCount;
  final int assetCount;
  final int downloadedFileCount;
  final Directory nativesDirectory;
  final int extractedNativeCount;
}

class _NativeArchive {
  const _NativeArchive({required this.file, required this.exclusions});
  final File file;
  final List<String> exclusions;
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
).hasMatch(loggingId)) {
          throw const FormatException('Minecraft logging config ID is invalid.');
        }
        loggingConfigFile = _safeFile('assets/log_configs/$loggingId');
        tasks.add(_DownloadTask(
          url: _httpsUrl(loggingDownload['url']),
          destination: loggingConfigFile,
          sha1: _requiredSha1(loggingDownload['sha1']),
          size: _optionalSize(loggingDownload['size']),
          label: 'Logging configuration',
        ));
      }
    }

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

    var completed = 1;
    var nextTask = 0;
    final total = tasks.length + 1;
    onProgress?.call(completed, total, assetIndexTask.label);
    final workerCount = tasks.length < 6 ? tasks.length : 6;
    await Future.wait(List.generate(workerCount, (_) async {
      while (true) {
        final taskIndex = nextTask++;
        if (taskIndex >= tasks.length) return;
        final task = tasks[taskIndex];
        await _download(task);
        completed++;
        onProgress?.call(completed, total, task.label);
      }
    }));

    final virtualAssets = decoded['virtual'] == true;
    final mapToResources = decoded['map_to_resources'] == true;
    if (virtualAssets || mapToResources) {
      for (final entry in objects.entries) {
        final objectName = entry.key;
        if (objectName is! String || objectName.isEmpty) continue;
        final object = entry.value;
        if (object is! Map) continue;
        final hash = _requiredSha1(object['hash']);
        final source = _safeFile('assets/objects/${hash.substring(0, 2)}/$hash');
        if (virtualAssets) {
          final target = _safeFile('assets/virtual/$assetIndexId/$objectName');
          await target.parent.create(recursive: true);
          if (!await target.exists()) await source.copy(target.path);
        }
        if (mapToResources) {
          final target = _safeFile('resources/$objectName');
          await target.parent.create(recursive: true);
          if (!await target.exists()) await source.copy(target.path);
        }
      }
    }

    final nativesDirectory = _safeDirectory('versions/${metadata.id}/natives');
    var extractedNativeCount = 0;
    for (final nativeArchive in nativeArchives) {
      extractedNativeCount += await _extractNatives(
        nativeArchive,
        nativesDirectory,
      );
    }

    return MinecraftInstallResult(
      versionId: metadata.id,
      clientJar: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      libraryCount: libraryCount,
      assetCount: objects.length,
      downloadedFileCount: completed,
      nativesDirectory: nativesDirectory,
      extractedNativeCount: extractedNativeCount,
      loggingConfigFile: loggingConfigFile,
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
        await response.stream.timeout(const Duration(minutes: 2)).pipe(sink);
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
    for (final rule in rawRules) {
      if (rule is! Map) continue;
      final rawFeatures = rule['features'];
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
      final os = rule['os'];
      if (os is Map) {
        final name = os['name'];
        if (name is String && name != _osName) continue;
        final arch = os['arch'];
        if (arch is String && !_matchesArchitecture(arch)) continue;
        final version = os['version'];
        if (version is String &&
            !RegExp(version).hasMatch(Platform.operatingSystemVersion)) continue;
      }
      if (rule['action'] == 'allow') allowed = true;
      if (rule['action'] == 'disallow') allowed = false;
    }
    return allowed;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'osx';
    if (Platform.isLinux || Platform.isAndroid) return 'linux';
    return 'unknown';
  }

  bool _matchesArchitecture(String value) {
    final arch = Abi.current().toString().toLowerCase();
    if (value == 'x86') return arch.contains('ia32') || arch == 'androidarm';
    if (value == 'x86_64') return arch.contains('x64') || arch.contains('x86_64');
    return arch.contains(value.toLowerCase());
  }

  String? _nativeClassifier(Object? rawNatives) {
    if (rawNatives is! Map) return null;
    final template = rawNatives[_osName];
    if (template is! String || template.isEmpty) return null;
    final arch = Abi.current().toString().split('.').last.toLowerCase();
    final archToken = (arch.contains('64') || arch.contains('x64')) ? '64' : '32';
    return template.replaceAll(r'${arch}', archToken);
  }

  Directory _safeDirectory(String relativePath) {
    final file = _safeFile('$relativePath/.directory');
    return file.parent;
  }

  Future<int> _extractNatives(
    _NativeArchive nativeArchive,
    Directory destination,
  ) async {
    final decoded = ZipDecoder().decodeBytes(await nativeArchive.file.readAsBytes());
    await destination.create(recursive: true);
    var count = 0;
    for (final entry in decoded) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.isEmpty || name.startsWith('/') ||
          name.split('/').any((part) => part == '..' || part == '.' || part.isEmpty || part.contains(':') || part.contains('\u0000'))) {
        continue;
      }
      final upperName = name.toUpperCase();
      if (nativeArchive.exclusions.any((prefix) =>
          name.startsWith(prefix.replaceAll('\\', '/'))) ||
          upperName.startsWith('META-INF/')) continue;
      final output = File('${destination.path}${Platform.pathSeparator}'
          '${name.split('/').join(Platform.pathSeparator)}');
      final resolved = output.absolute.path;
      final root = destination.absolute.path + Platform.pathSeparator;
      if (!resolved.startsWith(root)) {
        continue;
      }
      await output.parent.create(recursive: true);
      final content = entry.content;
      if (content is List<int>) {
        await output.writeAsBytes(content, flush: true);
        count++;
      }
    }
    return count;
  }

  File _safeFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    final segments = normalized.split('/');
    if (normalized.startsWith('/') ||
        segments.any((part) => part.isEmpty || part == '.' || part == '..' || part.contains(':') || part.contains('\u0000'))) {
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
    required this.nativesDirectory,
    required this.extractedNativeCount,
    this.loggingConfigFile,
  });

  final String versionId;
  final File clientJar;
  final int libraryCount;
  final int assetCount;
  final int downloadedFileCount;
  final Directory nativesDirectory;
  final int extractedNativeCount;
  final File? loggingConfigFile;
}

class _NativeArchive {
  const _NativeArchive({required this.file, required this.exclusions});
  final File file;
  final List<String> exclusions;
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
).hasMatch(loggingId)) {
          throw const FormatException('Minecraft logging config ID is invalid.');
        }
        loggingConfigFile = _safeFile('assets/log_configs/$loggingId');
        tasks.add(_DownloadTask(
          url: _httpsUrl(loggingDownload['url']),
          destination: loggingConfigFile,
          sha1: _requiredSha1(loggingDownload['sha1']),
          size: _optionalSize(loggingDownload['size']),
          label: 'Logging configuration',
        ));
      }
    }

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

    var completed = 1;
    final total = tasks.length + 1;
    onProgress?.call(completed, total, assetIndexTask.label);
    for (final task in tasks) {
      await _download(task);
      completed++;
      onProgress?.call(completed, total, task.label);
    }

    final nativesDirectory = _safeDirectory('versions/${metadata.id}/natives');
    var extractedNativeCount = 0;
    for (final nativeArchive in nativeArchives) {
      extractedNativeCount += await _extractNatives(
        nativeArchive,
        nativesDirectory,
      );
    }

    return MinecraftInstallResult(
      versionId: metadata.id,
      clientJar: _safeFile('versions/${metadata.id}/${metadata.id}.jar'),
      libraryCount: libraryCount,
      assetCount: objects.length,
      downloadedFileCount: completed,
      nativesDirectory: nativesDirectory,
      extractedNativeCount: extractedNativeCount,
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

  bool _isAllowed(Object? rawRules) {
    if (rawRules is! List || rawRules.isEmpty) return true;
    var allowed = false;
    for (final rule in rawRules) {
      if (rule is! Map) continue;
      final os = rule['os'];
      if (os is Map) {
        final name = os['name'];
        if (name is String && name != _osName) continue;
        final arch = os['arch'];
        if (arch is String && !_matchesArchitecture(arch)) continue;
        final version = os['version'];
        if (version is String &&
            !RegExp(version).hasMatch(Platform.operatingSystemVersion)) continue;
      }
      if (rule['action'] == 'allow') allowed = true;
      if (rule['action'] == 'disallow') allowed = false;
    }
    return allowed;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'osx';
    if (Platform.isLinux || Platform.isAndroid) return 'linux';
    return 'unknown';
  }

  bool _matchesArchitecture(String value) {
    final arch = Abi.current().toString().toLowerCase();
    if (value == 'x86') return arch.contains('ia32') || arch == 'androidarm';
    if (value == 'x86_64') return arch.contains('x64') || arch.contains('x86_64');
    return arch.contains(value.toLowerCase());
  }

  String? _nativeClassifier(Object? rawNatives) {
    if (rawNatives is! Map) return null;
    final template = rawNatives[_osName];
    if (template is! String || template.isEmpty) return null;
    final arch = Abi.current().toString().split('.').last.toLowerCase();
    final archToken = (arch.contains('64') || arch.contains('x64')) ? '64' : '32';
    return template.replaceAll(r'${arch}', archToken);
  }

  Directory _safeDirectory(String relativePath) {
    final file = _safeFile('$relativePath/.directory');
    return file.parent;
  }

  Future<int> _extractNatives(
    _NativeArchive nativeArchive,
    Directory destination,
  ) async {
    final decoded = ZipDecoder().decodeBytes(await nativeArchive.file.readAsBytes());
    await destination.create(recursive: true);
    var count = 0;
    for (final entry in decoded) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.isEmpty || name.startsWith('/') ||
          name.split('/').any((part) => part == '..' || part == '.' || part.isEmpty || part.contains(':') || part.contains('\u0000'))) {
        continue;
      }
      final upperName = name.toUpperCase();
      if (nativeArchive.exclusions.any((prefix) =>
          name.startsWith(prefix.replaceAll('\\', '/'))) ||
          upperName.startsWith('META-INF/')) continue;
      final output = File('${destination.path}${Platform.pathSeparator}'
          '${name.split('/').join(Platform.pathSeparator)}');
      final resolved = output.absolute.path;
      final root = destination.absolute.path + Platform.pathSeparator;
      if (!resolved.startsWith(root)) {
        continue;
      }
      await output.parent.create(recursive: true);
      final content = entry.content;
      if (content is List<int>) {
        await output.writeAsBytes(content, flush: true);
        count++;
      }
    }
    return count;
  }

  File _safeFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    final segments = normalized.split('/');
    if (normalized.startsWith('/') ||
        segments.any((part) => part.isEmpty || part == '.' || part == '..' || part.contains(':') || part.contains('\u0000'))) {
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
    required this.nativesDirectory,
    required this.extractedNativeCount,
  });

  final String versionId;
  final File clientJar;
  final int libraryCount;
  final int assetCount;
  final int downloadedFileCount;
  final Directory nativesDirectory;
  final int extractedNativeCount;
}

class _NativeArchive {
  const _NativeArchive({required this.file, required this.exclusions});
  final File file;
  final List<String> exclusions;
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
