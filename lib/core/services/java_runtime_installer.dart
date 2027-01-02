import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

typedef JavaInstallProgress = void Function(String message);

/// Installs a matching Eclipse Temurin JRE for desktop platforms.
class JavaRuntimeInstaller {
  JavaRuntimeInstaller({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<File> install({
    required int majorVersion,
    required Directory runtimeRoot,
    JavaInstallProgress? onProgress,
  }) async {
    if (majorVersion < 8) {
      throw ArgumentError.value(majorVersion, 'majorVersion');
    }
    if (Platform.isAndroid || Platform.isIOS || Platform.isFuchsia) {
      throw UnsupportedError(
        'This platform requires its own embedded OpenJDK runtime package.',
      );
    }

    final os = _osName;
    final architecture = _architecture;
    final destination = Directory(
      '${runtimeRoot.path}${Platform.pathSeparator}temurin-$majorVersion-$os-$architecture',
    );
    if (await destination.exists()) {
      final existing = await _findJava(destination);
      if (existing != null) return existing;
    }

    await runtimeRoot.create(recursive: true);
    onProgress?.call('Finding Java $majorVersion runtime');
    final apiUri = Uri.https(
      'api.adoptium.net',
      '/v3/assets/latest/$majorVersion/hotspot',
      {
        'architecture': architecture,
        'image_type': 'jre',
        'os': os,
        'vendor': 'eclipse',
        'heap_size': 'normal',
      },
    );
    final apiResponse = await _client.get(apiUri).timeout(
      const Duration(seconds: 30),
    );
    if (apiResponse.statusCode != 200) {
      throw HttpException(
        'Temurin runtime lookup failed with HTTP ${apiResponse.statusCode}.',
        uri: apiUri,
      );
    }
    final decoded = jsonDecode(utf8.decode(apiResponse.bodyBytes));
    if (decoded is! List || decoded.isEmpty || decoded.first is! Map) {
      throw const FormatException('Temurin returned no compatible JRE package.');
    }
    final binary = (decoded.first as Map)['binary'];
    final package = binary is Map ? binary['package'] : null;
    if (package is! Map ||
        package['link'] is! String ||
        package['checksum'] is! String) {
      throw const FormatException('Temurin package metadata is incomplete.');
    }
    final downloadUri = Uri.tryParse(package['link'] as String);
    final checksum = (package['checksum'] as String).toLowerCase();
    if (downloadUri == null ||
        downloadUri.scheme != 'https' ||
        downloadUri.host.isEmpty ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(checksum)) {
      throw const FormatException('Temurin package URL or SHA-256 is invalid.');
    }

    onProgress?.call('Downloading Java $majorVersion');
    final response = await _client.get(downloadUri).timeout(
      const Duration(minutes: 5),
    );
    if (response.statusCode != 200) {
      throw HttpException(
        'Temurin download failed with HTTP ${response.statusCode}.',
        uri: downloadUri,
      );
    }
    final actualChecksum = sha256.convert(response.bodyBytes).toString();
    if (actualChecksum != checksum) {
      throw const FormatException('Temurin JRE failed SHA-256 verification.');
    }

    final staging = Directory(
      '${runtimeRoot.path}${Platform.pathSeparator}.temurin-$majorVersion-staging',
    );
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    onProgress?.call('Extracting Java $majorVersion');
    try {
      final archiveBytes = response.bodyBytes;
      final packageName = (package['name'] as String? ?? downloadUri.path)
          .toLowerCase();
      final files = packageName.endsWith('.zip')
          ? ZipDecoder().decodeBytes(archiveBytes)
          : TarDecoder().decodeBytes(GZipDecoder().decodeBytes(archiveBytes));
      for (final entry in files) {
        if (!entry.isFile) continue;
        final name = entry.name.replaceAll('\\', '/');
        final segments = name.split('/');
        if (name.isEmpty ||
            name.startsWith('/') ||
            segments.any((part) =>
                part.isEmpty ||
                part == '.' ||
                part == '..' ||
                part.contains(':') ||
                part.contains('\u0000'))) {
          continue;
        }
        final output = File(
          '${staging.path}${Platform.pathSeparator}${segments.join(Platform.pathSeparator)}',
        );
        await output.parent.create(recursive: true);
        final bytes = entry.content;
        if (bytes is List<int>) {
          await output.writeAsBytes(bytes, flush: true);
        }
      }

      final javaInStaging = await _findJava(staging);
      if (javaInStaging == null) {
        throw const FormatException('Extracted Temurin package has no Java executable.');
      }
      if (!Platform.isWindows) {
        final chmod = await Process.run('chmod', ['755', javaInStaging.path]);
        if (chmod.exitCode != 0) {
          throw ProcessException(
            'chmod',
            ['755', javaInStaging.path],
            'Could not mark the Java runtime executable.',
            chmod.exitCode,
          );
        }
      }
      if (await destination.exists()) await destination.delete(recursive: true);
      await staging.rename(destination.path);
      final installed = await _findJava(destination);
      if (installed == null) {
        throw const FileSystemException('Installed Java executable could not be found.');
      }
      onProgress?.call('Java $majorVersion installed');
      return installed;
    } catch (_) {
      if (await staging.exists()) await staging.delete(recursive: true);
      rethrow;
    }
  }

  Future<File?> _findJava(Directory root) async {
    if (!await root.exists()) return null;
    final expectedName = Platform.isWindows ? 'java.exe' : 'java';
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File &&
          entity.uri.pathSegments.isNotEmpty &&
          entity.uri.pathSegments.last.toLowerCase() == expectedName) {
        return entity;
      }
    }
    return null;
  }

  String get _osName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'mac';
    if (Platform.isLinux) return 'linux';
    throw UnsupportedError('No Temurin JRE package is available for this OS.');
  }

  String get _architecture {
    final abi = Abi.current().toString().toLowerCase();
    if (abi.contains('arm64') || abi.contains('aarch64')) return 'aarch64';
    if (abi.contains('x64') || abi.contains('x86_64')) return 'x64';
    if (abi.contains('ia32') || abi.endsWith('x86')) return 'x86';
    throw UnsupportedError('No Temurin JRE package is available for ABI $abi.');
  }

  void dispose() => _client.close();
}
