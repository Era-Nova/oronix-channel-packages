#!/usr/bin/env python3
"""Records new upstream GPU driver releases in gpu/drivers.json.

For each active `kind: "ingest"` recipe it reads the upstream GitHub releases, classifies their assets
into host and guest archives of the recipe's drivers, checks the driver library in each archive and
records the asset url, its sha256 and the library's path. lib/gpu.nix builds the drivers from those
assets directly. A tag whose library fails the checks is reported and tried again on the next run.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
import urllib.request
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from scripts import drivers as drivers_json
from scripts.common import MAX_DOWNLOAD_BYTES, REPO_ROOT, kinds, load_json
from scripts.verify_driver import recipe_verify_options

_TURNIP_CANONICAL: dict[str, str] = {
    "standard": "Standard",
    "a8xx": "A8xx",
    "banners-aio": "Banners-AIO",
    "8g2-oneui": "8G2-OneUI",
    "710-720-test": "710-720-Test",
}

_PANVK_EXCLUDED_TOKENS: tuple[str, ...] = (
    "gamehub",
    "winlator",
    "bannerlator",
    "cmod",
    "ludashi",
    ".adpkg.",
)

_SAFE_RELEASE_SLUG_RE = re.compile(r"[^a-z0-9._-]+")


def classify_asset(classifier: str, asset_name: str, tag_name: str) -> tuple[str, str] | None:
    """Classify an upstream release asset into (side, variant_key), or None if ignored."""
    if not asset_name:
        return None
    lower = asset_name.lower()

    if classifier == "turnip-banner":
        if not lower.startswith("turnip") or not lower.endswith(".zip"):
            return None
        if lower.endswith("-wayland.zip"):
            return None
        is_linux = lower.endswith("-linux.zip")
        side = "guest" if is_linux else "host"
        stem = asset_name[: -(10 if is_linux else 4)]
        stem_lower = stem.lower()
        prefix = f"turnip-{tag_name.lower()}" if tag_name else ""
        if prefix and stem_lower.startswith(prefix) and (
            len(stem) == len(prefix) or stem[len(prefix)] in ("-", "_")
        ):
            rest = stem[len(prefix) :]
        elif stem_lower.startswith(("turnip-", "turnip_")):
            rest = stem[7:]
        else:
            rest = stem
        rest = rest.lstrip("-_")
        variant = "Standard" if not rest else _TURNIP_CANONICAL.get(rest.lower(), rest)
        return side, variant

    if classifier == "panvk-zenithblue":
        if not lower.endswith(".zip"):
            return None
        if not (lower.startswith("mesa-panvk") or lower.startswith("panvk")):
            return None
        if any(tok in lower for tok in _PANVK_EXCLUDED_TOKENS):
            return None
        if lower.endswith("-adrenotools.zip"):
            return "host", "PanVK-Universal"
        if lower.endswith("-emulator.zip"):
            return "guest", "PanVK-Universal"
        return None

    if classifier == "adrenotools-host-only":
        if not lower.endswith(".zip"):
            return None
        if lower.endswith(("-linux.zip", "-wayland.zip")) or any(
            tok in lower for tok in ("magisk", "ksu", ".adpkg.")
        ):
            return None
        return "host", "default"

    if classifier == "mesa-android-container-guest":
        if not lower.startswith("mesa-for-android-container_"):
            return None
        if not lower.endswith("_debian_trixie_arm64.tar.gz"):
            return None
        return "guest", "Standard"

    if classifier == "turnip-peanuts":
        if not lower.endswith(".zip") or "turnip" not in lower:
            return None
        if any(tok in lower for tok in ("-linux", "-wayland", "magisk", "ksu")):
            return None
        if "a8xx" in lower or "gen8" in lower:
            return "host", "A8xx"
        if "a6xx" in lower or "a7xx" in lower:
            return "host", "A6xx-A7xx"
        return None

    if classifier == "turnip-stevenmxz":
        if not lower.startswith("turnip") or not lower.endswith(".zip"):
            return None
        if any(tok in lower for tok in ("patch", "unified", "wayland", "linux", "magisk", "ksu")):
            return None
        if "gen8" in lower or "a8xx" in lower:
            return "host", "Gen8"
        if "oneui" in lower:
            return "host", "OneUI"
        return "host", "Standard"

    raise ValueError(f"Unknown classifier: {classifier!r}")


def _github_api_json(url: str, token: str = "") -> Any:
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "oronix-channel-packages-gpu-ingest/1.0",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _download_file(url: str, dest: Path, token: str = "") -> Path:
    headers = {"User-Agent": "oronix-channel-packages-gpu-ingest/1.0"}
    if token and url.startswith("https://api.github.com/"):
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, headers=headers)
    total = 0
    dest.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(req, timeout=120) as resp, dest.open("wb") as fp:
        while True:
            chunk = resp.read(65536)
            if not chunk:
                break
            total += len(chunk)
            if total > MAX_DOWNLOAD_BYTES:
                raise ValueError(f"Download exceeded {MAX_DOWNLOAD_BYTES} byte cap: {url}")
            fp.write(chunk)
    return dest


def ingest_recipe(
    recipe: dict[str, Any],
    drivers: dict[str, list[dict[str, Any]]],
    *,
    library: str,
    token: str = "",
) -> tuple[int, list[str]]:
    """Records the newest KEEP_VERSIONS upstream tags of one recipe. Returns (new_count, warnings)."""
    recipe_id = recipe["id"]
    upstream = recipe["upstream"]
    exclude_pre = bool(upstream.get("excludePrerelease", True))
    inc_re = re.compile(upstream["tagIncludeRegex"]) if upstream.get("tagIncludeRegex") else None
    exc_re = re.compile(upstream["tagExcludeRegex"]) if upstream.get("tagExcludeRegex") else None
    classifier = recipe["classifier"]
    driver_map: dict[str, str] = recipe["driverMap"]
    verify_opts = {side: recipe_verify_options(recipe, side) for side in ("host", "guest")}

    gh_releases = _github_api_json(
        f"https://api.github.com/repos/{upstream['repo']}/releases?per_page=30", token=token
    )
    if not isinstance(gh_releases, list):
        raise RuntimeError(f"Unexpected GitHub releases payload for {upstream['repo']}")

    new_count = 0
    warnings: list[str] = []
    processed_tags = 0

    for gh_rel in gh_releases:
        if processed_tags >= drivers_json.KEEP_VERSIONS:
            break
        if gh_rel.get("draft") or (exclude_pre and gh_rel.get("prerelease")):
            continue
        tag = str(gh_rel.get("tag_name") or "").strip()
        if not tag or (inc_re and not inc_re.search(tag)) or (exc_re and exc_re.search(tag)):
            continue

        # Group the classified assets by driver; only tags with driver assets count.
        grouped: dict[str, dict[str, dict[str, Any]]] = {}
        for asset in gh_rel.get("assets") or []:
            classified = classify_asset(classifier, str(asset.get("name") or ""), tag)
            if not classified:
                continue
            side, variant = classified
            driver = driver_map.get(variant)
            if driver:
                grouped.setdefault(driver, {})[side] = asset
        if not grouped:
            continue
        processed_tags += 1
        date = str(gh_rel.get("published_at") or gh_rel.get("created_at") or "")[:10]

        with tempfile.TemporaryDirectory(prefix=f"oronix-ingest-{recipe_id}-") as tmp:
            for driver, assets in sorted(grouped.items()):
                if drivers_json.has_version(drivers, driver, tag):
                    continue
                try:
                    sides: dict[str, dict[str, Any]] = {}
                    vk_api = ""
                    for side, asset in sorted(assets.items()):
                        url = asset["browser_download_url"]
                        archive = _download_file(url, Path(tmp) / f"{side}-{asset['name']}", token=token)
                        member = drivers_json.pick_library(archive, library)
                        sides[side] = drivers_json.describe_side(archive, member, side, url, **verify_opts[side])
                        vk_api = vk_api or drivers_json.vulkan_api_version(archive)
                    entry = drivers_json.make_entry(
                        version=tag,
                        date=date,
                        recipe=recipe_id,
                        vulkan_api_version=vk_api,
                        host=sides.get("host"),
                        guest=sides.get("guest"),
                    )
                except Exception as exc:  # noqa: BLE001
                    warnings.append(f"{recipe_id}@{tag} ({driver}): {exc}")
                    continue
                drivers_json.put(drivers, driver, entry)
                new_count += 1

    return new_count, warnings


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Record new upstream GPU driver releases in gpu/drivers.json.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--recipe", action="append", default=[], help="Only these recipe ids (any lifecycle)")
    parser.add_argument("--dry-run", action="store_true", help="Check upstream releases without writing drivers.json")
    args = parser.parse_args(argv)

    token = os.environ.get("GITHUB_TOKEN", "")
    libraries = {kind: k["library"] for kind, k in kinds(args.root).items()}
    drivers = drivers_json.load(args.root)

    total_new = 0
    all_warnings: list[str] = []
    for rpath in sorted((args.root / "recipes").glob("*.json")):
        rec = load_json(rpath)
        if rec.get("kind") != "ingest":
            continue
        if args.recipe and rec["id"] not in args.recipe:
            continue
        if not args.recipe and rec.get("lifecycle") != "active":
            continue
        added, warns = ingest_recipe(rec, drivers, library=libraries[rec["driverKind"]], token=token)
        total_new += added
        all_warnings.extend(warns)

    if total_new and not args.dry_run:
        drivers_json.save(args.root, drivers)

    for w in all_warnings:
        print(f"WARN: {w}", file=sys.stderr)
    print(f"Ingest complete: {total_new} new driver versions, {len(all_warnings)} warnings.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
