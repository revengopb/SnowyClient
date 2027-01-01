# Android native integration

Flutter provides the shared interface. Kotlin provides Android-specific APIs.

## Method channel

Channel: `com.snowyclient/platform`

- `getPlatformInfo`: returns Android release, SDK level and Java runtime
  properties exposed by the Android process.

Dart wrapper: `lib/core/services/platform_bridge.dart`

Kotlin implementation:
`android/app/src/main/kotlin/com/example/snowyclient/MainActivity.kt`

## Not implemented

This bridge does not start Minecraft or install a Java runtime. Android's
bundled Java runtime is not automatically a complete Minecraft runtime.
A supported runtime distribution, architecture checks, game libraries,
assets, native extraction, authentication and process management are still
required before launching can be enabled.
