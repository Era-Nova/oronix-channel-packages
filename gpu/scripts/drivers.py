#!/usr/bin/env python3
"""Read and write gpu/drivers.json, the driver versions lib/gpu.nix builds.

Each driver id (see gpu.nix) maps to its versions, newest first, at most KEEP_VERSIONS. A host side, and
a guest side taken from a release, name their source archive by url and sha256 and the library inside it
by path; `describe_side` checks that library before it is recorded. A guest side built by lib/gpu.nix
names the sources it is built from instead: the Mesa commit, the upstream patch sets and the files under
gpu/patches, copied from the build recipe so each version keeps building from its own sources.
`add` records a build recipe's host archive with its guest sources.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tempfile
from pathlib import Path, PurePosixPath
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from scripts.common import REPO_ROOT, Rejected, archive_members, load_json, read_member, sha256_file, utc_today, write_json
from scripts.verify_driver import verify_library

DRIVERS_JSON = "drivers.json"
KEEP_VERSIONS = 3

_VK_VER_RE = re.compile(r"\b(1\.[0-9]+\.[0-9]+)\b")


def load(root: Path) -> dict[str, list[dict[str, Any]]]:
    return load_json(root / DRIVERS_JSON)


def save(root: Path, drivers: dict[str, list[dict[str, Any]]]) -> None:
    write_json(root / DRIVERS_JSON, dict(sorted(drivers.items())))


def has_version(drivers: dict[str, list[dict[str, Any]]], driver: str, version: str) -> bool:
    return any(v["version"] == version for v in drivers.get(driver, []))


def put(drivers: dict[str, list[dict[str, Any]]], driver: str, entry: dict[str, Any]) -> None:
    """Records `entry`, replacing a version of the same name, keeping the newest KEEP_VERSIONS."""
    versions = [v for v in drivers.get(driver, []) if v["version"] != entry["version"]]
    versions.append(entry)
    versions.sort(key=lambda v: (v["date"], v["version"]), reverse=True)
    drivers[driver] = versions[:KEEP_VERSIONS]


def release_url(repo: str, tag: str, name: str) -> str:
    return f"https://github.com/{repo}/releases/download/{tag}/{name}"


def pick_library(archive: Path, library: str) -> str:
    """The member of `archive` holding the driver library named `library` or the one meta.json names."""
    members = archive_members(archive)
    libs = [m for m in members if m.endswith(".so")]
    for name in (library, _meta(archive, members).get("libraryName", "")):
        found = [m for m in libs if PurePosixPath(m).name == name]
        if len(found) == 1:
            return found[0]
    vulkan = [m for m in libs if PurePosixPath(m).name.startswith("libvulkan_")]
    for candidates in (vulkan, libs):
        if len(candidates) == 1:
            return candidates[0]
    raise Rejected(f"no single driver library in {archive.name}: {libs}")


def _meta(archive: Path, members: list[str]) -> dict[str, Any]:
    """AdrenoTools meta.json, when the archive has one."""
    for m in members:
        if PurePosixPath(m).name == "meta.json":
            try:
                doc = json.loads(read_member(archive, m).decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                return {}
            return doc if isinstance(doc, dict) else {}
    return {}


def vulkan_api_version(archive: Path) -> str:
    """The Vulkan version the archive's meta.json or ICD manifest declares, or ''."""
    members = archive_members(archive)
    m = _VK_VER_RE.search(str(_meta(archive, members).get("driverVersion") or ""))
    if m:
        return m.group(1)
    for name in members:
        base = PurePosixPath(name).name
        if base.endswith(".json") and "icd" in base:
            try:
                doc = json.loads(read_member(archive, name).decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                continue
            ver = str((doc.get("ICD") or {}).get("api_version") or "")
            if _VK_VER_RE.fullmatch(ver):
                return ver
    return ""


def describe_side(
    archive: Path, member: str, side: str, url: str, **verify: Any
) -> dict[str, Any]:
    """The drivers.json entry for one side, after its library passes verify_library."""
    with tempfile.TemporaryDirectory(prefix="oronix-driver-") as tmp:
        so = Path(tmp) / PurePosixPath(member).name
        so.write_bytes(read_member(archive, member))
        report = verify_library(so, side, **verify)
    if not report.ok:
        raise Rejected(f"{archive.name}:{member}: " + "; ".join(report.errors))
    entry: dict[str, Any] = {"url": url, "sha256": sha256_file(archive), "path": member}
    if side == "host":
        entry["minApi"] = report.details["host"]["derivedMinApi"]
    return entry


def mesa_guest(root: Path, build: dict[str, Any]) -> dict[str, Any]:
    """The guest side lib/gpu.nix builds from a build recipe's Mesa commit and patches."""
    patches = build["patches"] + build["guestPatches"]
    missing = [p for p in patches if not (root / "patches" / p).is_file()]
    if missing:
        raise ValueError(f"no such files under gpu/patches: {missing}")
    return {
        "mesa": {"rev": build["mesaCommit"], "hash": build["mesaHash"]},
        "upstream": [{k: up[k] for k in ("url", "rev", "hash", "paths")} for up in build["upstream"]],
        "patches": patches,
    }


def make_entry(
    *,
    version: str,
    date: str,
    recipe: str,
    vulkan_api_version: str,
    host: dict[str, Any] | None = None,
    guest: dict[str, Any] | None = None,
) -> dict[str, Any]:
    if host is None and guest is None:
        raise Rejected(f"{recipe} {version}: no host or guest library")
    if not vulkan_api_version:
        raise Rejected(f"{recipe} {version}: no Vulkan API version")
    entry: dict[str, Any] = {
        "version": version,
        "date": date,
        "vulkanApiVersion": vulkan_api_version,
        "recipe": recipe,
    }
    if host is not None:
        entry["host"] = host
    if guest is not None:
        entry["guest"] = guest
    return entry


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Record a driver build in gpu/drivers.json.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    add = sub.add_parser(
        "add", help="Record a build recipe's host archive and guest sources as a version of its driver"
    )
    add.add_argument("--root", type=Path, default=REPO_ROOT)
    add.add_argument("--recipe", required=True)
    add.add_argument("--tag", required=True)
    add.add_argument("--repo", required=True, help="Repository whose release `--tag` holds the host archive")
    add.add_argument("--host-archive", type=Path, required=True)
    add.add_argument("--host-max-min-api", type=int, default=None)
    args = parser.parse_args(argv)

    recipe = load_json(args.root / "recipes" / f"{args.recipe}.json")
    library = load_json(args.root / "kinds.json")[recipe["driverKind"]]["library"]
    host = describe_side(
        args.host_archive,
        pick_library(args.host_archive, library),
        "host",
        release_url(args.repo, args.tag, args.host_archive.name),
        host_max_min_api=args.host_max_min_api,
    )

    drivers = load(args.root)
    put(
        drivers,
        recipe["driver"],
        make_entry(
            version=args.tag,
            date=utc_today(),
            recipe=args.recipe,
            vulkan_api_version=vulkan_api_version(args.host_archive),
            host=host,
            guest=mesa_guest(args.root, recipe["build"]),
        ),
    )
    save(args.root, drivers)
    print(f"Recorded {recipe['driver']} {args.tag} in {DRIVERS_JSON}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
