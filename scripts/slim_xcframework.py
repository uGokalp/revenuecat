#!/usr/bin/env python3
"""Copy only the iOS device and simulator slices a Godot iOS export needs."""

from __future__ import annotations

import argparse
import plistlib
import shutil
from pathlib import Path

KEEP_IDENTIFIERS = {
    "ios-arm64",
    "ios-arm64_x86_64-simulator",
}


def slim_xcframework(src: Path, dst: Path) -> None:
    if not src.is_dir():
        raise SystemExit(f"missing xcframework: {src}")
    if dst.exists():
        shutil.rmtree(dst)
    dst.mkdir(parents=True)

    info_path = src / "Info.plist"
    with info_path.open("rb") as handle:
        info = plistlib.load(handle)

    kept = []
    for library in info.get("AvailableLibraries", []):
        identifier = library.get("LibraryIdentifier")
        if identifier not in KEEP_IDENTIFIERS:
            continue
        source_slice = src / identifier
        if not source_slice.is_dir():
            raise SystemExit(f"{src}: missing slice {identifier}")
        shutil.copytree(source_slice, dst / identifier, symlinks=True)
        dsyms = dst / identifier / "dSYMs"
        if dsyms.exists():
            shutil.rmtree(dsyms)
        library = dict(library)
        library.pop("DebugSymbolsPath", None)
        kept.append(library)

    if len(kept) != len(KEEP_IDENTIFIERS):
        found = {item.get("LibraryIdentifier") for item in kept}
        missing = KEEP_IDENTIFIERS - found
        raise SystemExit(f"{src}: missing required slices {sorted(missing)}")

    info["AvailableLibraries"] = kept
    with (dst / "Info.plist").open("wb") as handle:
        plistlib.dump(info, handle)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()
    slim_xcframework(Path(args.source), Path(args.destination))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
