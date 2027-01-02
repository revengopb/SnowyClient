#!/usr/bin/env python3
"""Prepare the upstream MojoLauncher Android runtime as FlashLauncher.

This keeps MojoLauncher's native Minecraft runtime intact and only applies
FlashLauncher display branding. The upstream LGPL license/source is retained.
"""
from __future__ import annotations

import shutil
import sys
from pathlib import Path

ROOT = Path.cwd()
MOJO = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / "mojo"
BRANDING_RES = ROOT / "android" / "flashlauncher-branding" / "app_mojo" / "src" / "main" / "res"


def replace_once(path: str, old: str, new: str, description: str) -> None:
    target = MOJO / path
    if not target.is_file():
        raise SystemExit(f"Missing MojoLauncher file: {path}")
    content = target.read_text(encoding="utf-8")
    if new in content:
        return
    if old not in content:
        raise SystemExit(f"Could not apply branding patch to {path}: {description}")
    target.write_text(content.replace(old, new, 1), encoding="utf-8")


def main() -> None:
    if not (MOJO / "settings.gradle").is_file():
        raise SystemExit(f"MojoLauncher checkout not found: {MOJO}")
    if not (MOJO / "LICENSE").is_file():
        raise SystemExit("MojoLauncher LICENSE is missing; refusing to build without upstream license.")

    replace_once(
        "app_mojo/src/main/java/git/artdeell/mojo/Tools.java",
        'public static String APP_NAME = "MojoLauncher";',
        'public static String APP_NAME = "FlashLauncher";',
        "native runtime display name",
    )
    replace_once(
        "app_mojo/src/main/res/values/strings.xml",
        "<string name=\"app_short_name\">MJLauncher</string>",
        "<string name=\"app_short_name\">FlashLauncher</string>",
        "Android launcher label",
    )
    replace_once(
        "app_mojo/src/main/res/values/strings.xml",
        "<string name=\"error_fatal\">MJLauncher has unexpectedly crashed</string>",
        "<string name=\"error_fatal\">FlashLauncher has unexpectedly crashed</string>",
        "fatal error branding",
    )
    replace_once(
        "app_mojo/src/main/AndroidManifest.xml",
        'android:theme="@style/MojoLauncher.AppTheme"',
        'android:theme="@style/FlashLauncher.AppTheme"',
        "FlashLauncher native theme",
    )

    if not BRANDING_RES.is_dir():
        raise SystemExit(f"FlashLauncher Android resource overlay is missing: {BRANDING_RES}")
    shutil.copytree(BRANDING_RES, MOJO / "app_mojo/src/main/res", dirs_exist_ok=True)

    print("MojoLauncher Android runtime prepared with FlashLauncher branding and native resources.")
    print(f"Applied Android resource overlay from: {BRANDING_RES}")
    print("Upstream runtime code and LICENSE are preserved.")


if __name__ == "__main__":
    main()
