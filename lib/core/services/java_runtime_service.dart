import 'dart:io';

class JavaRuntimeInfo {
  const JavaRuntimeInfo({
    required this.executable,
    required this.majorVersion,
    required this.versionText,
  });

  final String executable;
  final int majorVersion;
  final String versionText;
}

/// Finds and validates a desktop Java runtime suitable for a Minecraft version.
/// Android needs a separately bundled JVM and is deliberately not treated as
/// a normal PATH-based Java installation.
class JavaRuntimeService {
  const JavaRuntimeService();

  Future<JavaRuntimeInfo> resolve({
    String? executable,
    required int requiredMajorVersion,
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
      throw UnsupportedError(
        'Android/iOS require a bundled Minecraft JVM runtime; PATH Java cannot be used.',
      );
    }
    if (requiredMajorVersion < 8) {
      throw ArgumentError.value(requiredMajorVersion, 'requiredMajorVersion');
    }

    final candidates = <String>[];
    if (executable != null && executable.trim().isNotEmpty) {
      candidates.add(executable.trim());
    } else {
      final javaHome = Platform.environment['JAVA_HOME'];
      if (javaHome != null && javaHome.isNotEmpty) {
        candidates.add(_join(javaHome, Platform.isWindows ? 'bin/java.exe' : 'bin/java'));
      }
      candidates.add(Platform.isWindows ? 'java.exe' : 'java');
    }

    final errors = <String>[];
    for (final candidate in candidates) {
      try {
        final result = await Process.run(
          candidate,
          const ['-version'],
          runInShell: false,
        ).timeout(const Duration(seconds: 10));
        final output = '${result.stdout}\n${result.stderr}'.trim();
        if (result.exitCode != 0) {
          errors.add('$candidate: java -version exited with ${result.exitCode}');
          continue;
        }
        final major = parseMajorVersion(output);
        if (major == null) {
          errors.add('$candidate: could not parse Java version');
          continue;
        }
        if (major != requiredMajorVersion) {
          errors.add('$candidate: Java $major found, Java $requiredMajorVersion required');
          continue;
        }
        return JavaRuntimeInfo(
          executable: candidate,
          majorVersion: major,
          versionText: output,
        );
      } on ProcessException catch (error) {
        errors.add('$candidate: ${error.message}');
      } on Exception catch (error) {
        errors.add('$candidate: $error');
      }
    }

    throw StateError(
      'No compatible Java $requiredMajorVersion runtime was found. ' +
      errors.join('; '),
    );
  }

  int? parseMajorVersion(String output) {
    final match = RegExp(r'version\s+"?([0-9]+)(?:\.([0-9]+))?')
        .firstMatch(output);
    if (match == null) return null;
    final first = int.tryParse(match.group(1) ?? '');
    if (first == null) return null;
    if (first == 1) return int.tryParse(match.group(2) ?? '');
    return first;
  }

  String _join(String root, String child) {
    final separator = Platform.pathSeparator;
    final cleanRoot = root.endsWith(separator)
        ? root.substring(0, root.length - 1)
        : root;
    return '$cleanRoot$separator$child';
  }
}
