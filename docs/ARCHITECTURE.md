# FlashLauncher architecture

FlashLauncher uses Flutter and Dart for its shared launcher interface.

## Current structure

- lib/main.dart — responsive launcher UI and current feature screens.
- lib/core/models/ — typed launcher data models.
- lib/core/storage/ — local profile persistence.
- lib/core/services/ — Modrinth installation and Mojang version metadata and verified runtime download services.
- assets/branding/ — app branding assets.
- test/ — unit tests for metadata parsing and core logic.

## Native platform plan

- Android: Kotlin platform integration under android/app/src/main/kotlin/.
- Windows: Windows runner integration under windows/runner/.
- Minecraft runtime: Java executable/runtime management plus platform-specific process handling.

## Current implementation status

- Instance model and local JSON repository are implemented.
- Modrinth search and .mrpack client-file installation are implemented.
- Archive paths are validated and downloaded files are SHA-1 checked.
- Mojang version manifest and per-version metadata parsing are implemented.
- Metadata exposes client JAR, asset index, libraries, launch main class, and required Java major version.
- MinecraftRuntimeInstaller downloads the client JAR, library artifacts, asset index, and asset objects into the game directory.
- Runtime downloads require HTTPS and are checked against Mojang SHA-1 hashes and declared file sizes; existing verified files are reused.
- Unit tests cover manifest filtering, metadata parsing, and verified runtime downloads.
- The actual game launch interface remains a placeholder. Minecraft is not playable yet.

## Next implementation stages

1. Connect the Instances UI to persistent storage and installed modpack directories.
2. Add platform-aware library rules and native extraction for Android and Windows.
3. Add loader-specific installation for Fabric, Forge, NeoForge, and Quilt.
4. Add Microsoft account authentication.
5. Implement Android and Windows Java process launch backends.
