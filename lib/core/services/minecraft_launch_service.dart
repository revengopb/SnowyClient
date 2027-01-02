import 'dart:io';

import 'package:flutter/services.dart';

import '../models/launcher_instance.dart';
import 'game_launcher.dart';
import 'java_runtime_service.dart';
import 'java_runtime_installer.dart';
import 'minecraft_launch_arguments.dart';
import 'minecraft_runtime_installer.dart';
import 'minecraft_version_service.dart';

typedef MinecraftLaunchProgress = void Function(
  int completed,
  int total,
  String currentStep,
);

/// Coordinates the Vanilla desktop launch pipeline from metadata to Java process.
class MinecraftLaunchService {
  MinecraftLaunchService({
    MinecraftVersionService? versionService,
    GameLauncher? gameLauncher,
    JavaRuntimeService javaRuntimeService = const JavaRuntimeService(),
    JavaRuntimeInstaller? javaRuntimeInstaller,
    MinecraftLaunchArgumentsBuilder argumentsBuilder =
        const MinecraftLaunchArgumentsBuilder(),
  })  : _versionService = versionService ?? MinecraftVersionService(),
        _gameLauncher = gameLauncher ?? DesktopProcessGameLauncher(),
        _javaRuntimeService = javaRuntimeService,
        _javaRuntimeInstaller = javaRuntimeInstaller ?? JavaRuntimeInstaller(),
        _argumentsBuilder = argumentsBuilder;

  final MinecraftVersionService _versionService;
  final GameLauncher _gameLauncher;
  final JavaRuntimeService _javaRuntimeService;
  final JavaRuntimeInstaller _javaRuntimeInstaller;
  final MinecraftLaunchArgumentsBuilder _argumentsBuilder;

  Future<void> launch({
    required LauncherInstance instance,
    required Directory gameDirectory,
    required String username,
    required String uuid,
    required String accessToken,
    String? javaExecutable,
    String userType = 'msa',
    int maxMemoryMb = 2048,
    MinecraftLaunchProgress? onProgress,
    MinecraftDownloadProgress? onDownloadProgress,
  }) async {
    if (instance.loader.toLowerCase() != 'vanilla') {
      throw UnsupportedError(
        'The ' + instance.loader +
        ' loader needs its own metadata resolver before launch.',
      );
    }

    if (Platform.isAndroid) {
      onProgress?.call(0, 1, 'Preparing Android Minecraft runtime');
      await const MethodChannel('com.snowyclient/platform')
          .invokeMethod<bool>('launchMinecraft', {
        'minecraftVersion': instance.minecraftVersion,
        'loader': instance.loader,
        'loaderVersion': instance.loaderVersion,
        'username': username,
        'uuid': uuid,
        'accessToken': accessToken,
        'userType': userType,
        'maxMemoryMb': maxMemoryMb,
      });
      onProgress?.call(1, 1, 'Minecraft launch requested');
      return;
    }
    if (!await _gameLauncher.isSupported()) {
      throw UnsupportedError(
        'This platform does not have a connected Minecraft runtime yet.',
      );
    }

    await gameDirectory.create(recursive: true);
    onProgress?.call(0, 5, 'Finding Minecraft version');
    final manifest = await _versionService.getManifest();
    final version = manifest.versions.cast<MinecraftVersionEntry?>().firstWhere(
      (entry) => entry?.id == instance.minecraftVersion,
      orElse: () => null,
    );
    if (version == null) {
      throw StateError(
        'Minecraft ' + instance.minecraftVersion +
        ' was not found in Mojang version manifest.',
      );
    }

    onProgress?.call(1, 5, 'Reading version metadata');
    final metadata = await _versionService.getVersionMetadata(version);

    onProgress?.call(2, 5, 'Downloading game files');
    final installer = MinecraftRuntimeInstaller(gameDirectory: gameDirectory);
    late final MinecraftInstallResult installation;
    try {
      installation = await installer.install(
        metadata,
        onProgress: onDownloadProgress,
      );
    } finally {
      installer.dispose();
    }

    onProgress?.call(3, 5, 'Checking Java runtime');
    final requiredJavaMajor = metadata.javaMajorVersion ?? 8;
    late final JavaRuntimeInfo java;
    try {
      java = await _javaRuntimeService.resolve(
        executable: javaExecutable,
        requiredMajorVersion: requiredJavaMajor,
      );
    } on StateError {
      if (javaExecutable != null && javaExecutable.trim().isNotEmpty) rethrow;
      final runtimeRoot = Directory(
        gameDirectory.path + Platform.pathSeparator + 'runtimes',
      );
      final installedJava = await _javaRuntimeInstaller.install(
        majorVersion: requiredJavaMajor,
        runtimeRoot: runtimeRoot,
        onProgress: (message) => onProgress?.call(3, 5, message),
      );
      java = await _javaRuntimeService.resolve(
        executable: installedJava.path,
        requiredMajorVersion: requiredJavaMajor,
      );
    }

    final librariesDirectory = Directory(
      gameDirectory.path + Platform.pathSeparator + 'libraries',
    );
    final assetsDirectory = Directory(
      gameDirectory.path + Platform.pathSeparator + 'assets',
    );
    final configuration = _argumentsBuilder.build(
      instance: instance,
      metadata: metadata,
      gameDirectory: gameDirectory,
      librariesDirectory: librariesDirectory,
      assetsDirectory: assetsDirectory,
      nativesDirectory: installation.nativesDirectory,
      username: username,
      uuid: uuid,
      accessToken: accessToken,
      javaExecutable: java.executable,
      userType: userType,
      versionType: version.type,
      maxMemoryMb: maxMemoryMb,
      loggingConfigPath: installation.loggingConfigFile?.path,
    );

    for (final entry in configuration.classpath) {
      if (!await File(entry).exists()) {
        throw FileSystemException(
          'Required Minecraft classpath file is missing',
          entry,
        );
      }
    }

    onProgress?.call(4, 5, 'Starting Minecraft');
    await _gameLauncher.launch(
      instance,
      gameDirectory: gameDirectory.path,
      javaExecutable: configuration.javaExecutable,
      arguments: configuration.arguments,
    );

    return;
  }

  void dispose() {
    _versionService.dispose();
    _javaRuntimeInstaller.dispose();
  }
}

class MinecraftLaunchResult {
  const MinecraftLaunchResult({
    required this.installation,
    required this.javaRuntime,
    required this.configuration,
  });

  final MinecraftInstallResult installation;
  final JavaRuntimeInfo javaRuntime;
  final MinecraftLaunchConfiguration configuration;
}
