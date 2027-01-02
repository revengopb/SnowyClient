#!/usr/bin/env python3
"""Build-time integration of FlashLauncher Flutter UI with Amethyst's Android runtime.

The Amethyst project is kept as an upstream checkout. This script applies a small,
reviewable adapter layer without copying or forking its JVM/LWJGL implementation.
"""
from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path


ROOT = Path.cwd()
AMETHYST = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / "amethyst"


def patch(path: str, old: str, new: str, description: str) -> None:
    target = AMETHYST / path
    source = target.read_text(encoding="utf-8")
    if new in source:
        return
    if old not in source:
        raise SystemExit(f"Could not patch {path}: missing expected section ({description})")
    target.write_text(source.replace(old, new, 1), encoding="utf-8")


def main() -> None:
    if not (AMETHYST / "settings.gradle").exists():
        raise SystemExit(f"Amethyst checkout not found: {AMETHYST}")
    if not (ROOT / "pubspec.yaml").exists() or not (ROOT / "lib/main.dart").exists():
        raise SystemExit("Run this script from the FlashLauncher repository root.")

    module = AMETHYST / "flash_ui"
    if not (module / ".android/include_flutter.groovy").exists():
        subprocess.run(
            ["flutter", "create", "--template", "module", "--project-name", "flashlauncher", str(module)],
            check=True,
        )

    for name in ("lib", "assets"):
        source = ROOT / name
        destination = module / name
        if destination.exists():
            shutil.rmtree(destination)
        if source.exists():
            shutil.copytree(source, destination)

    shutil.copy2(ROOT / "pubspec.yaml", module / "pubspec.yaml")
    module_pubspec = module / "pubspec.yaml"
    module_pub_text = module_pubspec.read_text(encoding="utf-8")
    module_pub_text = module_pub_text.replace(
        "flutter:\n  uses-material-design: true",
        "flutter:\n  module:\n    androidX: true\n"
        "    androidPackage: com.flashlauncher.ui\n"
        "    iosBundleIdentifier: com.flashlauncher.ui\n"
        "  uses-material-design: true",
        1,
    )
    if "androidPackage: com.flashlauncher.ui" not in module_pub_text:
        raise SystemExit("Failed to configure the embedded Flutter module metadata.")
    module_pubspec.write_text(module_pub_text, encoding="utf-8")

    gradle_properties = AMETHYST / "gradle.properties"
    gradle_properties_text = gradle_properties.read_text(encoding="utf-8")
    # AGP 9 ships built-in Kotlin integration; use it instead of the legacy path.
    gradle_properties_text = gradle_properties_text.replace(
        "android.builtInKotlin=false", "android.builtInKotlin=true"
    )
    if "flutter.hostAppProjectName=" not in gradle_properties_text:
        gradle_properties_text += "\nflutter.hostAppProjectName=app_pojavlauncher\n"
    gradle_properties.write_text(gradle_properties_text, encoding="utf-8")

    patch(
        "settings.gradle",
        "include ':androidnsbypass'",
        "include ':androidnsbypass'\n\n// FlashLauncher Flutter lobby module.\n"
        "setBinding(new Binding([gradle: this]))\n"
        "evaluate(new File(settingsDir, 'flash_ui/.android/include_flutter.groovy'))",
        "include the embedded Flutter module",
    )
    patch(
        "settings.gradle",
        "        mavenCentral()",
        "        mavenCentral()\n        // Flutter engine artifacts are hosted in the official Flutter Maven repository.\n"
        "        maven { url = uri(\"https://storage.googleapis.com/download.flutter.io\") }\n"
        "        // Keep the generated module repository available for any locally published artifacts.\n"
        "        maven { url = uri(\"$rootDir/flash_ui/build/host/outputs/repo\") }",
        "make the generated Flutter embedding repository visible to all Android modules",
    )
    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/Tools.java",
        'public static String APP_NAME = "Amethyst";',
        'public static String APP_NAME = "FlashLauncher";',
        "set native runtime branding",
    )

    patch(
        "app_pojavlauncher/build.gradle",
        "        minSdkVersion 21",
        "        minSdkVersion 24",
        "match the Flutter module minimum Android API level",
    )

    patch(
        "app_pojavlauncher/build.gradle",
        "dependencies {",
        "dependencies {\n    implementation project(':flutter')",
        "link Flutter UI into the Amethyst Android application",
    )

    patch(
        "app_pojavlauncher/build.gradle",
        "        proguard {\n            initWith debug",
        "        proguard {\n            initWith debug\n            matchingFallbacks = ['debug']",
        "map Amethyst proguard build type to Flutter debug variant",
    )
    patch(
        "app_pojavlauncher/build.gradle",
        "        proguardNoDebug {\n            initWith proguard",
        "        proguardNoDebug {\n            initWith proguard\n            matchingFallbacks = ['debug']",
        "map Amethyst proguardNoDebug build type to Flutter debug variant",
    )
    patch(
        "app_pojavlauncher/src/main/AndroidManifest.xml",
        '        <activity\n            android:name=".LauncherActivity"',
        '        <activity\n            android:name=".FlashHomeActivity"\n'
        '            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"\n'
        '            android:hardwareAccelerated="true"\n'
        '            android:screenOrientation="sensorLandscape"\n'
        '            android:windowSoftInputMode="adjustResize" />\n'
        '        <activity\n            android:name=".LauncherActivity"',
        "register FlashLauncher Flutter activity",
    )

    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/TestStorageActivity.java",
        "new Intent(this, LauncherActivity.class)",
        "new Intent(this, FlashHomeActivity.class)",
        "open FlashLauncher lobby after native runtime initialization",
    )

    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/LauncherActivity.java",
        "        bindViews();",
        "        bindViews();\n"
        "        if (getIntent().getBooleanExtra(\"flashlauncher_autoplay\", false)) {\n"
        "            mFragmentView.setVisibility(View.GONE);\n"
        "            mSettingsButton.setVisibility(View.GONE);\n"
        "            mAccountSpinner.setVisibility(View.GONE);\n"
        "        }",
        "hide the native Amethyst home UI during FlashLauncher auto-launch",
    )

    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/LauncherActivity.java",
        "new ContextAwareDoneListener(this, normalizedVersionId)",
        'new ContextAwareDoneListener(this, normalizedVersionId, '
        'getIntent().getBooleanExtra("flashlauncher_autoplay", false))',
        "preserve FlashLauncher activity stack when game starts",
    )

    old_version_callback = (
        "        boolean flashAutoLaunch = getIntent().getBooleanExtra(\"flashlauncher_autoplay\", false);\n"
        "        new AsyncVersionList().getVersionList(versions -> {\n"
        "            // AsyncVersionList invokes this callback on a worker thread.\n"
        "            // All Android view and launcher-state updates must run on main.\n"
        "            runOnUiThread(() -> {\n"
        "                ExtraCore.setValue(ExtraConstants.RELEASE_TABLE, versions);\n"
        "                if (flashAutoLaunch) {\n"
        "                    String flashUsername = getIntent().getStringExtra(\"flashlauncher_username\");\n"
        "                    if (flashUsername != null) {\n"
        "                        for (int i = 1; i < mAccountSpinner.getCount(); i++) {\n"
        "                            Object item = mAccountSpinner.getItemAtPosition(i);\n"
        "                            if (flashUsername.equals(String.valueOf(item))) {\n"
        "                                mAccountSpinner.setSelection(i);\n"
        "                                break;\n"
        "                            }\n"
        "                        }\n"
        "                    }\n"
        "                    mAccountSpinner.post(() -> ExtraCore.setValue(ExtraConstants.LAUNCH_GAME, true));\n"
        "                }\n"
        "            });\n"
        "        }, false);"
    )
    new_version_callback = (
        "        boolean flashAutoLaunch = getIntent().getBooleanExtra(\"flashlauncher_autoplay\", false);\n"
        "        new AsyncVersionList().getVersionList(versions -> {\n"
        "            ExtraCore.setValue(ExtraConstants.RELEASE_TABLE, versions);\n"
        "            if (flashAutoLaunch) {\n"
        "                // Explicitly select the account saved by FlashHomeActivity.\n"
        "                String flashUsername = getIntent().getStringExtra(\"flashlauncher_username\");\n"
        "                if (flashUsername != null) {\n"
        "                    for (int i = 1; i < mAccountSpinner.getCount(); i++) {\n"
        "                        Object item = mAccountSpinner.getItemAtPosition(i);\n"
        "                        if (flashUsername.equals(String.valueOf(item))) {\n"
        "                            mAccountSpinner.setSelection(i);\n"
        "                            break;\n"
        "                        }\n"
        "                    }\n"
        "                }\n"
        "                mAccountSpinner.post(() -> ExtraCore.setValue(ExtraConstants.LAUNCH_GAME, true));\n"
        "            }\n"
        "        }, false);"
    )
    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/LauncherActivity.java",
        old_version_callback,
        new_version_callback,
        "auto-launch after Amethyst version metadata is ready",
    )

    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/lifecycle/ContextAwareDoneListener.java",
        "    private final String mNormalizedVersionid;",
        "    private final String mNormalizedVersionid;\n"
        "    private final boolean mKeepLauncherProcess;",
        "track whether FlashLauncher owns the launcher activity stack",
    )
    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/lifecycle/ContextAwareDoneListener.java",
        "    public ContextAwareDoneListener(Context baseContext, String versionId) {\n"
        "        this.mErrorString = baseContext.getString(R.string.mc_download_failed);\n"
        "        this.mNormalizedVersionid = versionId;\n"
        "    }",
        "    public ContextAwareDoneListener(Context baseContext, String versionId) {\n"
        "        this(baseContext, versionId, false);\n"
        "    }\n\n"
        "    public ContextAwareDoneListener(Context baseContext, String versionId, boolean keepLauncherProcess) {\n"
        "        this.mErrorString = baseContext.getString(R.string.mc_download_failed);\n"
        "        this.mNormalizedVersionid = versionId;\n"
        "        this.mKeepLauncherProcess = keepLauncherProcess;\n"
        "    }",
        "add backward-compatible launcher-process option",
    )
    patch(
        "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/lifecycle/ContextAwareDoneListener.java",
        "            android.os.Process.killProcess(android.os.Process.myPid()); //You should kill yourself, NOW!",
        "            if (!mKeepLauncherProcess) {\n"
        "                android.os.Process.killProcess(android.os.Process.myPid());\n"
        "            }",
        "keep Flutter lobby alive behind Minecraft",
    )

    patch(
        "app_pojavlauncher/build.gradle",
        'resValue "string", "app_name", "MateLauncher"',
        'resValue "string", "app_name", "FlashLauncher"',
        "set app display name",
    )
    # There are separate debug and release resValue declarations.
    build_gradle = AMETHYST / "app_pojavlauncher/build.gradle"
    build_text = build_gradle.read_text(encoding="utf-8")
    build_text = build_text.replace('resValue "string", "app_name", "MateLauncher"',
                                    'resValue "string", "app_name", "FlashLauncher"')
    build_text = build_text.replace('resValue "string", "app_short_name", "MateLauncher"',
                                    'resValue "string", "app_short_name", "FlashLauncher"')
    build_gradle.write_text(build_text, encoding="utf-8")

    activity = AMETHYST / "app_pojavlauncher/src/main/java/net/kdt/pojavlaunch/FlashHomeActivity.java"
    activity.write_text(FLASH_HOME_ACTIVITY, encoding="utf-8")


FLASH_HOME_ACTIVITY = r'''package net.kdt.pojavlaunch;

import android.content.Intent;
import android.os.Build;

import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import net.kdt.pojavlaunch.value.MinecraftAccount;
import net.kdt.pojavlaunch.value.launcherprofiles.LauncherProfiles;
import net.kdt.pojavlaunch.value.launcherprofiles.MinecraftProfile;
import net.kdt.pojavlaunch.prefs.LauncherPreferences;

public class FlashHomeActivity extends FlutterActivity {
    private static final String CHANNEL = "com.snowyclient/platform";

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                if ("getPlatformInfo".equals(call.method)) {
                    Map<String, Object> info = new HashMap<>();
                    info.put("platform", "android");
                    info.put("androidRelease", Build.VERSION.RELEASE);
                    info.put("sdkInt", Build.VERSION.SDK_INT);
                    info.put("javaVersion", System.getProperty("java.version"));
                    info.put("javaHome", System.getProperty("java.home"));
                    result.success(info);
                } else if ("launchMinecraft".equals(call.method)) {
                    launchMinecraft(call, result);
                } else {
                    result.notImplemented();
                }
            });
    }

    private void launchMinecraft(MethodCall call, MethodChannel.Result result) {
        try {
            String version = stringArg(call, "minecraftVersion");
            String username = stringArg(call, "username");
            String uuid = stringArg(call, "uuid").replace("-", "");
            String accessToken = stringArg(call, "accessToken");

            if (!version.matches("^[A-Za-z0-9._-]{1,80}$")) {
                result.error("INVALID_VERSION", "Minecraft version ID is invalid.", null);
                return;
            }
            if (!username.matches("^[A-Za-z0-9_]{1,16}$")) {
                result.error("INVALID_USERNAME", "Offline username must be 1-16 letters, digits or underscores.", null);
                return;
            }
            if (!uuid.matches("(?i)^[0-9a-f]{32}$")) {
                result.error("INVALID_UUID", "Offline account UUID is invalid.", null);
                return;
            }
            if (!"0".equals(accessToken)) {
                result.error("MICROSOFT_AUTH_REQUIRED", "Microsoft sign-in must be completed in the native account flow first.", null);
                return;
            }

            new java.io.File(Tools.DIR_ACCOUNT_NEW).mkdirs();
            MinecraftAccount account = new MinecraftAccount();
            account.username = username;
            account.profileId = uuid;
            account.accessToken = "0";
            account.clientToken = "0";
            account.isMicrosoft = false;
            account.save();
            PojavProfile.setCurrentProfile(this, username);

            LauncherProfiles.load();
            String profileKey = LauncherPreferences.DEFAULT_PREF.getString(
                LauncherPreferences.PREF_KEY_CURRENT_PROFILE, ""
            );
            MinecraftProfile profile = LauncherProfiles.mainProfileJson.profiles.get(profileKey);
            if (profile == null) {
                profileKey = LauncherProfiles.getFreeProfileKey();
                profile = MinecraftProfile.createTemplate();
                profile.name = "FlashLauncher";
                LauncherProfiles.mainProfileJson.profiles.put(profileKey, profile);
                LauncherPreferences.DEFAULT_PREF.edit()
                    .putString(LauncherPreferences.PREF_KEY_CURRENT_PROFILE, profileKey)
                    .apply();
            }
            profile.lastVersionId = version;
            LauncherProfiles.write();

            Intent intent = new Intent(this, LauncherActivity.class);
            intent.putExtra("flashlauncher_autoplay", true);
            intent.putExtra("flashlauncher_username", username);
            startActivity(intent);
            result.success(true);
        } catch (Throwable error) {
            result.error("LAUNCH_SETUP_FAILED", error.getMessage(), null);
        }
    }

    private static String stringArg(MethodCall call, String key) {
        Object value = call.argument(key);
        return value instanceof String ? (String) value : "";
    }
}
'''


if __name__ == "__main__":
    main()
