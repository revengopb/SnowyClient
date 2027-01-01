import '../models/launcher_instance.dart';

/// Platform boundary for starting a configured Minecraft instance.
///
/// This is intentionally not implemented yet. A real launcher must prepare
/// version metadata, libraries, assets, natives, Java runtime and account auth
/// before asking the platform layer to start the game.
abstract interface class GameLauncher {
  Future<bool> isSupported();

  Future<void> launch(
    LauncherInstance instance, {
    required String gameDirectory,
    required String javaExecutable,
    required List<String> arguments,
  });
}

/// Safe placeholder used until the Android and Windows launch backends exist.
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
      'Minecraft launching is not connected yet. Instance: ${instance.name}',
    );
  }
}
