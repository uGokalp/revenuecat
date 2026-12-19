#!/usr/bin/env python3
"""Read versions.env and check or sync the files that pin those versions."""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSIONS_FILE = ROOT / "versions.env"
ADDON_VERSIONS_FILE = ROOT / "addons" / "godotx_revenue_cat" / "versions.env"

REQUIRED_KEYS = (
    "PLUGIN_VERSION",
    "GODOT_VERSION",
    "GODOT_MAVEN_VERSION",
    "GODOT_PROJECT_FEATURE",
    "REVENUECAT_IOS_VERSION",
    "REVENUECAT_IOS_UI_VERSION",
    "REVENUECAT_ANDROID_VERSION",
    "REVENUECAT_ANDROID_UI_VERSION",
    "KOTLIN_VERSION",
)


def load_versions(path: Path = VERSIONS_FILE) -> dict[str, str]:
    if not path.is_file():
        raise SystemExit(f"missing {path}")
    values: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise SystemExit(f"{path}: expected KEY=VALUE, got {raw!r}")
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip()
    missing = [key for key in REQUIRED_KEYS if key not in values or not values[key]]
    if missing:
        raise SystemExit(f"{path}: missing {', '.join(missing)}")
    return values


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def fail(errors: list[str], message: str) -> None:
    errors.append(message)


def check() -> int:
    versions = load_versions()
    errors: list[str] = []

    makefile = read(ROOT / "Makefile")
    if "include versions.env" not in makefile and "-include versions.env" not in makefile:
        fail(errors, "Makefile does not include versions.env")
    if re.search(r"^GODOT_VERSION\s*=", makefile, re.M):
        fail(errors, "Makefile still hardcodes GODOT_VERSION")
    if re.search(r"^REVENUECAT_VERSION\s*=\s*[0-9]", makefile, re.M):
        fail(errors, "Makefile still hardcodes REVENUECAT_VERSION")

    podfile = read(ROOT / "source" / "ios" / "revenue_cat" / "Podfile")
    if "versions.env" not in podfile:
        fail(errors, "Podfile does not read versions.env")
    if re.search(r"pod 'RevenueCat',\s*'[0-9]", podfile):
        fail(errors, "Podfile still hardcodes the RevenueCat iOS version")
    if re.search(r"pod 'RevenueCatUI'", podfile):
        fail(errors, "core Podfile still depends on RevenueCatUI")

    ui_podfile = read(ROOT / "source" / "ios" / "revenue_cat_ui" / "Podfile")
    if "versions.env" not in ui_podfile:
        fail(errors, "UI Podfile does not read versions.env")
    if "REVENUECAT_IOS_UI_VERSION" not in ui_podfile:
        fail(errors, "UI Podfile does not use REVENUECAT_IOS_UI_VERSION from versions.env")

    gradle = read(ROOT / "source" / "android" / "revenue_cat" / "build.gradle.kts")
    if "versions.env" not in gradle:
        fail(errors, "build.gradle.kts does not read versions.env")
    kotlin_pin = re.search(r'org.jetbrains.kotlin.android"\) version "([^"]+)"', gradle)
    if not kotlin_pin or kotlin_pin.group(1) != versions["KOTLIN_VERSION"]:
        fail(
            errors,
            "build.gradle.kts Kotlin "
            f"{kotlin_pin.group(1) if kotlin_pin else '<missing>'} != {versions['KOTLIN_VERSION']}",
        )
    if "revenueCatAndroidVersion" not in gradle:
        fail(errors, "build.gradle.kts does not use REVENUECAT_ANDROID_VERSION from versions.env")
    if "purchases-ui" in gradle:
        fail(errors, "core build.gradle.kts still depends on purchases-ui")

    ui_gradle = read(ROOT / "source" / "android" / "revenue_cat_ui" / "build.gradle.kts")
    if "versions.env" not in ui_gradle:
        fail(errors, "UI build.gradle.kts does not read versions.env")
    ui_kotlin_pin = re.search(r'org.jetbrains.kotlin.android"\) version "([^"]+)"', ui_gradle)
    if not ui_kotlin_pin or ui_kotlin_pin.group(1) != versions["KOTLIN_VERSION"]:
        fail(
            errors,
            "UI build.gradle.kts Kotlin "
            f"{ui_kotlin_pin.group(1) if ui_kotlin_pin else '<missing>'} != {versions['KOTLIN_VERSION']}",
        )
    if "revenueCatAndroidUiVersion" not in ui_gradle:
        fail(errors, "UI build.gradle.kts does not use REVENUECAT_ANDROID_UI_VERSION from versions.env")

    plugin_cfg = read(ROOT / "addons" / "godotx_revenue_cat" / "plugin.cfg")
    match = re.search(r'^version="([^"]+)"', plugin_cfg, re.M)
    if not match or match.group(1) != versions["PLUGIN_VERSION"]:
        fail(
            errors,
            "plugin.cfg version "
            f"{match.group(1) if match else '<missing>'} != {versions['PLUGIN_VERSION']}",
        )

    export_plugin = read(ROOT / "addons" / "godotx_revenue_cat" / "export_plugin.gd")
    if "versions.env" not in export_plugin:
        fail(errors, "export_plugin.gd does not read versions.env")
    if re.search(r'"default_value":\s*"10\.', export_plugin):
        fail(errors, "export_plugin.gd still hardcodes the RevenueCat Android version")

    if not ADDON_VERSIONS_FILE.is_file():
        fail(errors, f"missing {ADDON_VERSIONS_FILE.relative_to(ROOT)}")
    elif ADDON_VERSIONS_FILE.read_text(encoding="utf-8") != VERSIONS_FILE.read_text(encoding="utf-8"):
        fail(errors, "addons/godotx_revenue_cat/versions.env differs from versions.env")

    readme = read(ROOT / "README.md")
    expected_rows = {
        "Godot": versions["GODOT_VERSION"],
        "RevenueCat iOS SDK": versions["REVENUECAT_IOS_VERSION"],
        "RevenueCat iOS UI SDK": versions["REVENUECAT_IOS_UI_VERSION"],
        "RevenueCat Android SDK": versions["REVENUECAT_ANDROID_VERSION"],
        "RevenueCat Android UI SDK": versions["REVENUECAT_ANDROID_UI_VERSION"],
        "Kotlin": versions["KOTLIN_VERSION"],
        "Plugin": versions["PLUGIN_VERSION"],
    }
    for label, expected in expected_rows.items():
        row = re.search(rf"\| {re.escape(label)} \| ([^|]+) \|", readme)
        if not row:
            fail(errors, f"README.md missing version row for {label}")
            continue
        actual = row.group(1).strip().replace("‑", "-")
        if actual != expected:
            fail(errors, f"README.md {label} {actual!r} != {expected!r}")

    project = read(ROOT / "project.godot")
    feature = re.search(r'config/features=PackedStringArray\("([^"]+)"\)', project)
    if not feature or feature.group(1) != versions["GODOT_PROJECT_FEATURE"]:
        fail(
            errors,
            "project.godot feature "
            f"{feature.group(1) if feature else '<missing>'} != {versions['GODOT_PROJECT_FEATURE']}",
        )

    if versions["REVENUECAT_IOS_VERSION"] != versions["REVENUECAT_IOS_UI_VERSION"]:
        fail(
            errors,
            "REVENUECAT_IOS_VERSION "
            f"{versions['REVENUECAT_IOS_VERSION']!r} != REVENUECAT_IOS_UI_VERSION "
            f"{versions['REVENUECAT_IOS_UI_VERSION']!r}",
        )
    if versions["REVENUECAT_ANDROID_VERSION"] != versions["REVENUECAT_ANDROID_UI_VERSION"]:
        fail(
            errors,
            "REVENUECAT_ANDROID_VERSION "
            f"{versions['REVENUECAT_ANDROID_VERSION']!r} != REVENUECAT_ANDROID_UI_VERSION "
            f"{versions['REVENUECAT_ANDROID_UI_VERSION']!r}",
        )

    presets = read(ROOT / "export_presets.cfg")
    for key, expected in (
        ("revenue_cat/revenue_cat_version", versions["REVENUECAT_ANDROID_VERSION"]),
        ("revenue_cat/revenue_cat_ui_version", versions["REVENUECAT_ANDROID_UI_VERSION"]),
    ):
        match = re.search(rf'^{re.escape(key)}="([^"]+)"', presets, re.M)
        if not match:
            fail(errors, f"export_presets.cfg missing {key}")
        elif match.group(1) != expected:
            fail(errors, f"export_presets.cfg {key} {match.group(1)!r} != {expected!r}")

    if errors:
        print("version pin check failed:")
        for error in errors:
            print(f"  - {error}")
        return 1

    print("version pins match versions.env")
    for key in REQUIRED_KEYS:
        print(f"  {key}={versions[key]}")
    return 0


def sync() -> int:
    versions = load_versions()
    ADDON_VERSIONS_FILE.write_text(VERSIONS_FILE.read_text(encoding="utf-8"), encoding="utf-8")

    plugin_cfg_path = ROOT / "addons" / "godotx_revenue_cat" / "plugin.cfg"
    plugin_cfg = read(plugin_cfg_path)
    plugin_cfg = re.sub(
        r'^version="[^"]+"',
        f'version="{versions["PLUGIN_VERSION"]}"',
        plugin_cfg,
        count=1,
        flags=re.M,
    )
    plugin_cfg_path.write_text(plugin_cfg, encoding="utf-8")

    readme_path = ROOT / "README.md"
    readme = read(readme_path)
    replacements = {
        "Godot": versions["GODOT_VERSION"],
        "Plugin": versions["PLUGIN_VERSION"],
        "RevenueCat iOS SDK": versions["REVENUECAT_IOS_VERSION"],
        "RevenueCat iOS UI SDK": versions["REVENUECAT_IOS_UI_VERSION"],
        "RevenueCat Android SDK": versions["REVENUECAT_ANDROID_VERSION"],
        "RevenueCat Android UI SDK": versions["REVENUECAT_ANDROID_UI_VERSION"],
        "Kotlin": versions["KOTLIN_VERSION"],
    }
    for label, value in replacements.items():
        readme, count = re.subn(
            rf"(\| {re.escape(label)} \| )([^|]+)( \|)",
            rf"\g<1>{value}\g<3>",
            readme,
            count=1,
        )
        if count != 1:
            raise SystemExit(f"README.md: could not update row {label}")
    readme_path.write_text(readme, encoding="utf-8")

    project_path = ROOT / "project.godot"
    project = read(project_path)
    project, count = re.subn(
        r'config/features=PackedStringArray\("[^"]+"\)',
        f'config/features=PackedStringArray("{versions["GODOT_PROJECT_FEATURE"]}")',
        project,
        count=1,
    )
    if count != 1:
        raise SystemExit("project.godot: could not update config/features")
    project_path.write_text(project, encoding="utf-8")

    print("synced plugin.cfg, README.md, project.godot, and addon versions.env from versions.env")
    return check()


def github_latest(repo: str) -> str:
    request = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/releases/latest",
        headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": "godotx-revenuecat-version-check",
        },
    )
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(request, timeout=30) as response:
        payload = json.load(response)
    tag = payload.get("tag_name")
    if not tag:
        raise SystemExit(f"{repo}: latest release has no tag_name")
    return str(tag)


def parse_version(value: str) -> tuple[int, ...]:
    parts = []
    for piece in value.split("."):
        digits = re.match(r"(\d+)", piece)
        parts.append(int(digits.group(1)) if digits else 0)
    return tuple(parts)


def report_latest() -> int:
    versions = load_versions()
    ios_pin = versions["REVENUECAT_IOS_VERSION"]
    android_pin = versions["REVENUECAT_ANDROID_VERSION"]
    try:
        ios_latest = github_latest("RevenueCat/purchases-ios")
        android_latest = github_latest("RevenueCat/purchases-android")
    except urllib.error.URLError as error:
        print(f"could not query official RevenueCat releases: {error}")
        return 1

    print(f"iOS pin {ios_pin}; latest official {ios_latest}")
    print(f"Android pin {android_pin}; latest official {android_latest}")

    newer = False
    if parse_version(ios_latest) > parse_version(ios_pin):
        ios_major_changed = parse_version(ios_latest)[0] != parse_version(ios_pin)[0]
        print(
            "iOS RevenueCat is newer than the pin"
            + (" (major version differs; do not auto-bump)" if ios_major_changed else "")
        )
        newer = True
    if parse_version(android_latest) > parse_version(android_pin):
        android_major_changed = parse_version(android_latest)[0] != parse_version(android_pin)[0]
        print(
            "Android RevenueCat is newer than the pin"
            + (" (major version differs; do not auto-bump)" if android_major_changed else "")
        )
        newer = True
    if not newer:
        print("pins match the latest official RevenueCat releases")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("check", "sync", "latest"))
    args = parser.parse_args()
    if args.command == "check":
        return check()
    if args.command == "sync":
        return sync()
    return report_latest()


if __name__ == "__main__":
    sys.exit(main())
