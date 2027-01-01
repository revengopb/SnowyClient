# Development notes

## Stack

- Flutter stable / Dart: shared UI and application logic.
- Kotlin: Android-native integration when required.
- Java: Minecraft JVM runtime and Java-side components where required.
- Windows runner: native desktop integration.

## Build

GitHub Actions builds the Android APK and Windows release artifacts from
`.github/workflows/build.yml`.

## Code rules

- Keep platform-specific code behind service interfaces.
- Do not mark an instance playable until its runtime and files are installed.
- Validate archive paths before extracting downloaded modpacks.
- Verify downloaded files against manifest hashes.
- Keep credentials out of logs and repository files.
