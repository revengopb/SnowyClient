# SnowyClient architecture

SnowyClient uses Flutter and Dart for its shared launcher interface.

## Current structure

- `lib/main.dart` — current responsive launcher UI.
- `lib/core/models/` — typed launcher data models.
- `lib/core/storage/` — local profile persistence.
- `lib/core/services/` — API clients and launcher service boundaries.
- `assets/branding/` — app branding assets.

## Native platform plan

- Android: Kotlin platform integration under `android/app/src/main/kotlin/`.
- Windows: Windows runner integration under `windows/runner/`.
- Minecraft runtime: Java executable/runtime management plus platform-specific process handling.

## Important status

The instance repository and Modrinth API client are foundations; the current
screen has not yet been refactored to use them. The game-launch interface is
only a contract. It does not launch Minecraft.

Next implementation stages:

1. Connect the Instances UI to `InstanceRepository`.
2. Parse Modrinth `.mrpack` archives and validate manifest paths and hashes.
3. Download required pack files and apply overrides safely.
4. Build version/library/asset installation services.
5. Add Microsoft account authentication.
6. Implement Android and Windows Java process launch backends.
