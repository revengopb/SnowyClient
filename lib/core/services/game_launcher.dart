import 'dart:convert';
import 'dart:io';

import '../models/launcher_instance.dart';

typedef GameOutputCallback = void Function(String line);
typedef GameExitCallback = void Function(int exitCode);

/// Platform boundary for starting a configured Minecraft instance.
abstract interface class GameLauncher {
  Future<bool> isSupported();

  Future<void> launch(
    LauncherInstance instance, {
    required String gameDirectory,
    required String javaExecutable,
    required List<String> arguments,
  });
}

/// Starts a Java game process on desktop operating systems.
///
/// This is the low-level process runner only: callers must first install the
/// complete version (including rules-selected libraries and natives), resolve
/// Java, and build the official version-specific arguments/classpath.
class DesktopProcessGameLauncher implements GameLauncher {
  DesktopProcessGameLauncher({
    this.onStdout,
    this.onStderr,
    this.onExit,
  });

  final GameOutputCallback? onStdout;
  final GameOutputCallback? onStderr;
  final GameExitCallback? onExit;

  Process? _process;

  @override
  Future<bool> isSupported() async =>
      !Platform.isAndroid && !Platform.isIOS && !Platform.isFuchsia;

  bool get isRunning => _process != null;

  @override
  Future<void> launch(
    LauncherInstance instance, {
    required String gameDirectory,
    required String javaExecutable,
    required List<String> arguments,
  }) async {
    if (!await isSupported()) {
      throw UnsupportedError(
        'Desktop Java process launching is not available on this platform.',
      );
    }
    if (_process != null) {
      throw StateError('A FlashLauncher game process is already running.');
    }

    final workingDirectory = Directory(gameDirectory);
    if (!await workingDirectory.exists()) {
      throw ArgumentError.value(
        gameDirectory,
        'gameDirectory',
        'The game directory does not exist.',
      );
    }
    if (javaExecutable.trim().isEmpty) {
      throw ArgumentError.value(
        javaExecutable,
        'javaExecutable',
        'A Java executable path is required.',
      );
    }
    if (arguments.isEmpty) {
      throw ArgumentError.value(
        arguments,
        'arguments',
        'Minecraft launch arguments cannot be empty.',
      );
    }

    final javaFile = File(javaExecutable);
    final javaOnPath = !javaExecutable.contains(Platform.pathSeparator);
    if (!javaOnPath && !await javaFile.exists()) {
      throw ArgumentError.value(
        javaExecutable,
        'javaExecutable',
        'The Java executable does not exist.',
      );
    }

    final process = await Process.start(
      javaExecutable,
      List<String>.unmodifiable(arguments),
      workingDirectory: workingDirectory.path,
      runInShell: false,
      mode: ProcessStartMode.normal,
    );
    _process = process;

    process.stdout
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter())
        .listen(onStdout);
    process.stderr
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter())
        .listen(onStderr);

    final exitCode = await process.exitCode;
    if (identical(_process, process)) _process = null;
    onExit?.call(exitCode);

    if (exitCode != 0) {
      throw ProcessException(
        javaExecutable,
        arguments,
        'Minecraft process for "${instance.name}" exited with code $exitCode.',
        exitCode,
      );
    }
  }

  Future<void> stop() async {
    final process = _process;
    if (process == null) return;
    process.kill();
    _process = null;
  }
}

/// Explicit placeholder for platforms that still need a native game runtime.
class UnavailableGameLauncher implements GameLauncher {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<void> launch(
    LauncherInstance instance, {
    required String gameDirectory,
    required String javaExecutable,
    required List<String> arguments,
  }) async {
    throw UnsupportedError(
      'No native Minecraft runtime is connected for this platform. Instance: ${instance.name}',
    );
  }
}
