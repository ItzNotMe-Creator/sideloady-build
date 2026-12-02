"""Read the limited, non-personal portion of an Apple Devices backup."""
import plistlib
from pathlib import Path


def read_plist(path: Path) -> dict:
    limit = 16 * 1024 * 1024
    with path.open("rb") as stream:
        raw = stream.read(limit + 1)
    if len(raw) > limit:
        raise ValueError(f"{path.name} exceeds the 16 MiB inspection limit.")
    try:
        value = plistlib.loads(raw)
    except (ValueError, OverflowError, TypeError) as error:
        raise ValueError(f"{path.name} is not a valid property list.") from error
    if not isinstance(value, dict):
        raise ValueError(f"{path.name} must contain a dictionary.")
    return value


def inspect_backup(folder: Path) -> dict[str, str]:
    info = read_plist(folder / "Info.plist")
    manifest = read_plist(folder / "Manifest.plist")
    status = read_plist(folder / "Status.plist")
    encrypted = manifest.get("IsEncrypted")
    models = {
        "iPhone15,4": ("iPhone 15", "Unavailable"),
        "iPhone15,5": ("iPhone 15 Plus", "Unavailable"),
        "iPhone16,1": ("iPhone 15 Pro", "Documented by Apple"),
        "iPhone16,2": ("iPhone 15 Pro Max", "Documented by Apple"),
    }
    identifier = metadata(info, "Product Type")
    model, aod = models.get(identifier, ("Unverified", "Unverified"))
    return {
        "Model": model,
        "Product identifier": identifier,
        "iOS version": metadata(info, "Product Version"),
        "OS build": metadata(info, "Build Version"),
        "Native AOD support": aod,
        "Configuration writes": "Blocked",
        "Backup encryption": ("Enabled" if encrypted else "Disabled") if isinstance(encrypted, bool) else "Unknown",
        "Backup snapshot state": metadata(status, "SnapshotState"),
        "Manifest database present": "Yes" if (folder / "Manifest.db").is_file() else "No",
    }


def metadata(record: dict, key: str) -> str:
    value = record.get(key)
    return value if isinstance(value, str) and value.isprintable() and 0 < len(value) <= 64 else "Unknown"
