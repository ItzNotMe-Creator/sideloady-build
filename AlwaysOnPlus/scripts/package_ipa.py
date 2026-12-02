#!/usr/bin/env python3
"""Package an unsigned device bundle and validate the resulting ZIP."""
import argparse
import plistlib
import stat
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

BUNDLE = "Payload/AlwaysOnPlus.app/"


def validate(ipa: Path) -> None:
    with ZipFile(ipa) as archive:
        assert archive.testzip() is None, "Corrupt ZIP entry"
        names = archive.namelist()
        assert len(names) == len(set(names)), "Duplicate ZIP entries"
        assert all(name.startswith(BUNDLE) and ".." not in name.split("/") for name in names)
        assert not any(name.endswith("embedded.mobileprovision") or "/_CodeSignature/" in name for name in names)
        info = plistlib.loads(archive.read(BUNDLE + "Info.plist"))
        assert info["CFBundleIdentifier"] == "org.alwaysonplus.diagnostics"
        assert info["CFBundlePackageType"] == "APPL"
        assert info["CFBundleSupportedPlatforms"] == ["iPhoneOS"]
        executable = archive.getinfo(BUNDLE + info["CFBundleExecutable"])
        assert executable.external_attr >> 16 & stat.S_IXUSR, "Executable bit missing"
        with archive.open(executable) as binary:
            header = binary.read(8)
        assert header == bytes.fromhex("cffaedfe0c000001"), "Expected arm64 Mach-O"


def package(app: Path, ipa: Path) -> None:
    if app.name != "AlwaysOnPlus.app" or not app.is_dir():
        raise ValueError("Expected an AlwaysOnPlus.app directory")
    ipa.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(ipa, "w", ZIP_DEFLATED) as archive:
        for path in sorted(app.rglob("*")):
            if path.is_symlink():
                raise ValueError(f"Unexpected symlink in app bundle: {path.name}")
            if path.is_file():
                archive.write(path, BUNDLE + path.relative_to(app).as_posix())
    validate(ipa)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--app", type=Path)
    args = parser.parse_args()
    if args.app:
        package(args.app, args.ipa)
    else:
        validate(args.ipa)
