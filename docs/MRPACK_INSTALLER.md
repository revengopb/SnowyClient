# Modrinth modpack installer

The installer reads the Modrinth `.mrpack` ZIP, validates
`modrinth.index.json`, downloads client-required files, checks their SHA-1
hashes and extracts the `overrides` and `client-overrides` folders.

Files marked client-optional or client-unsupported are skipped. Paths are
validated before writing to prevent archive path traversal. Downloads require
HTTPS and have per-archive and per-file size limits.

Each successful import creates a local `LauncherInstance` record and a
folder under the app support directory's `instances` folder.

## Still required before Play works

- Download and install the exact Minecraft version metadata, libraries,
  assets and native binaries.
- Install the declared Fabric, Forge, NeoForge or Quilt loader.
- Resolve Java runtime requirements per Minecraft version and device ABI.
- Add Microsoft authentication and a safe game process lifecycle.
- Validate full modpack compatibility and provide rollback/recovery.
