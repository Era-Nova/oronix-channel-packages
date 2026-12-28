#!/usr/bin/env python3
"""Read and write gpu/drivers.json, the driver versions gpu.nix builds.

Each line maps to its versions, newest first. A version names the driver ZIP of each side it
provides by URL and sha256; `add` records the ZIPs of a Mesa build.
"""

from __future__ import annotations

import argparse
import json
import sys
import zipfile
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from scripts.common import RELEASE_REPO, REPO_ROOT, load_json, sha256_file, utc_today, write_json

DRIVERS_JSON = "drivers.json"
MIN_HOST_VERSION_CODE = 27


def load(root: Path) -> dict[str, list[dict[str, Any]]]:
    return load_json(root / DRIVERS_JSON)


def save(root: Path, drivers: dict[str, list[dict[str, Any]]]) -> None:
    write_json(root / DRIVERS_JSON, dict(sorted(drivers.items())))


def has_version(drivers: dict[str, list[dict[str, Any]]], line: str, version: str) -> bool:
    return any(v["version"] == version for v in drivers.get(line, []))


def put(drivers: dict[str, list[dict[str, Any]]], line: str, entry: dict[str, Any]) -> None:
    """Records `entry`, replacing a version of the same name, and keeps the line newest first."""
    versions = [v for v in drivers.get(line, []) if v["version"] != entry["version"]]
    versions.append(entry)
    versions.sort(key=lambda v: (v["date"], v["version"]), reverse=True)
    drivers[line] = versions


def release_url(release_tag: str, name: str, repo: str = RELEASE_REPO) -> str:
    return f"https://github.com/{repo}/releases/download/{release_tag}/{name}"


def make_entry(
    *,
    version: str,
    date: str,
    recipe: str,
    vulkan_api_version: str,
    host: dict[str, Any] | None = None,
    guest: dict[str, Any] | None = None,
) -> dict[str, Any]:
    entry: dict[str, Any] = {
        "version": version,
        "date": date,
        "vulkanApiVersion": vulkan_api_version,
        "minHostVersionCode": MIN_HOST_VERSION_CODE,
        "recipe": recipe,
    }
    if host is not None:
        entry["host"] = host
    if guest is not None:
        entry["guest"] = guest
    return entry


def _manifest(zip_path: Path) -> dict[str, Any]:
    with zipfile.ZipFile(zip_path, "r") as zf:
        return json.loads(zf.read("oronix-driver.json").decode("utf-8"))


def entry_from_zips(
    *,
    recipe: str,
    release_tag: str,
    host_zip: Path | None,
    guest_zip: Path | None,
    repo: str = RELEASE_REPO,
) -> dict[str, Any]:
    if host_zip is None and guest_zip is None:
        raise ValueError("At least one of host_zip or guest_zip is required")
    vk_api = ""
    host = guest = None
    if host_zip is not None:
        man = _manifest(host_zip)
        vk_api = man["vulkanApiVersion"]
        host = {
            "url": release_url(release_tag, host_zip.name, repo),
            "sha256": sha256_file(host_zip),
            "minApi": man["host"]["minApi"],
            "needsLibHardware": man["host"]["needsLibHardware"],
        }
    if guest_zip is not None:
        man = _manifest(guest_zip)
        vk_api = vk_api or man["vulkanApiVersion"]
        guest = {"url": release_url(release_tag, guest_zip.name, repo), "sha256": sha256_file(guest_zip)}
    return make_entry(
        version=release_tag,
        date=utc_today(),
        recipe=recipe,
        vulkan_api_version=vk_api,
        host=host,
        guest=guest,
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Record built driver ZIPs in gpu/drivers.json.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    add = sub.add_parser("add", help="Record the ZIPs of a release as a version of a line")
    add.add_argument("--root", type=Path, default=REPO_ROOT)
    add.add_argument("--recipe", required=True)
    add.add_argument("--line", required=True)
    add.add_argument("--tag", required=True)
    add.add_argument("--host-zip", type=Path, default=None)
    add.add_argument("--guest-zip", type=Path, default=None)
    add.add_argument("--repo", default=RELEASE_REPO)
    args = parser.parse_args(argv)

    drivers = load(args.root)
    entry = entry_from_zips(
        recipe=args.recipe,
        release_tag=args.tag,
        host_zip=args.host_zip,
        guest_zip=args.guest_zip,
        repo=args.repo,
    )
    put(drivers, args.line, entry)
    save(args.root, drivers)
    print(f"Recorded {args.line} {args.tag} in {DRIVERS_JSON}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
