#!/usr/bin/env python3
"""Upstream driver ingester for the packages channel.

Polls active `kind: "ingest"` recipes from GitHub Releases, classifies Host/Guest assets,
repacks them into verified driver ZIPs (repack_driver.py, verify_driver.py), publishes the
ZIPs as releases of the channel repository and records each new version in gpu/drivers.json.
An upstream tag that fails verification is reported and retried on the next run.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from scripts import drivers as drivers_json
from scripts.common import (
    MAX_DOWNLOAD_BYTES,
    MIN_PT_LOAD_ALIGN,
    RELEASE_REPO,
    REPO_ROOT,
    load_json,
    parse_version_tuple,
    sha256_file,
)
from scripts.repack_driver import repack_driver_zip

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


def make_pack_id(line: str, tag: str) -> str:
    raw = f"{line.replace('/', '-')}-{tag}".lower()
    cleaned = _SAFE_RELEASE_SLUG_RE.sub("-", raw).strip("-")
    return cleaned[:95]


def make_github_release_tag(recipe_id: str, upstream_tag: str) -> str:
    raw = f"{recipe_id}-{upstream_tag}"
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "-", raw).strip("-")
    return cleaned[:80]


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


def _publish_gh_release(
    *,
    gh_repo: str,
    gh_tag: str,
    title: str,
    notes: str,
    assets: list[Path],
) -> None:
    view = subprocess.run(
        ["gh", "release", "view", gh_tag, "--repo", gh_repo],
        capture_output=True,
        text=True,
        check=False,
    )
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".md", delete=True) as nf:
        nf.write(notes)
        nf.flush()
        if view.returncode == 0:
            subprocess.run(
                ["gh", "release", "upload", gh_tag, "--repo", gh_repo, "--clobber", *[str(a) for a in assets]],
                check=True,
            )
        else:
            subprocess.run(
                [
                    "gh",
                    "release",
                    "create",
                    gh_tag,
                    "--repo",
                    gh_repo,
                    "--title",
                    title,
                    "--notes-file",
                    nf.name,
                    *[str(a) for a in assets],
                ],
                check=True,
            )


def ingest_recipe(
    recipe: dict[str, Any],
    families: dict[str, Any],
    drivers: dict[str, list[dict[str, Any]]],
    *,
    token: str = "",
    publish: bool = False,
    dry_run: bool = False,
    patchelf_bin: str = "patchelf",
    allow_older_patchelf: bool = False,
    release_repo: str = RELEASE_REPO,
) -> tuple[int, list[str]]:
    """Ingest up to `maxMirroredReleases` tags for one recipe. Returns (new_count, warnings)."""
    recipe_id = recipe["id"]
    upstream = recipe["upstream"]
    repo = upstream["repo"]
    max_rel = int(upstream.get("maxMirroredReleases") or 6)
    exclude_pre = bool(upstream.get("excludePrerelease", True))
    inc_re = re.compile(upstream["tagIncludeRegex"]) if upstream.get("tagIncludeRegex") else None
    exc_re = re.compile(upstream["tagExcludeRegex"]) if upstream.get("tagExcludeRegex") else None
    classifier = recipe["classifier"]
    line_map: dict[str, str] = recipe["lineMap"]
    fam = families[recipe["family"]]
    verify_cfg = recipe.get("verify") or {}
    req_ro = tuple(s.encode("utf-8") for s in (verify_cfg.get("requiredRodata") or []))
    forb_ro = tuple(s.encode("utf-8") for s in (verify_cfg.get("forbiddenRodata") or []))
    min_align = int(verify_cfg.get("hostMinPtLoadAlign") or MIN_PT_LOAD_ALIGN)
    max_glibc = parse_version_tuple(str(verify_cfg.get("maxGlibcVersion") or "2.38"))
    host_max_min_api = verify_cfg.get("hostMaxMinApi")

    api_url = f"https://api.github.com/repos/{repo}/releases?per_page=30"
    gh_releases = _github_api_json(api_url, token=token)
    if not isinstance(gh_releases, list):
        raise RuntimeError(f"Unexpected GitHub releases payload for {repo}")

    new_count = 0
    warnings: list[str] = []
    processed_tags = 0

    for gh_rel in gh_releases:
        if processed_tags >= max_rel:
            break
        if gh_rel.get("draft"):
            continue
        if exclude_pre and gh_rel.get("prerelease"):
            continue
        tag = str(gh_rel.get("tag_name") or "").strip()
        if not tag:
            continue
        if inc_re and not inc_re.search(tag):
            continue
        if exc_re and exc_re.search(tag):
            continue

        # Group classified assets by line before consuming a maxMirroredReleases slot
        grouped: dict[str, dict[str, dict[str, Any]]] = {}
        for asset in gh_rel.get("assets") or []:
            classified = classify_asset(classifier, str(asset.get("name") or ""), tag)
            if not classified:
                continue
            side, variant = classified
            line = line_map.get(variant)
            if not line or side not in recipe["targets"]:
                continue
            grouped.setdefault(line, {})[side] = asset

        if not grouped:
            continue

        processed_tags += 1

        rel_date = str(gh_rel.get("published_at") or gh_rel.get("created_at") or "")[:10]
        gh_tag = make_github_release_tag(recipe_id, tag)

        with tempfile.TemporaryDirectory(prefix=f"oronix-ingest-{recipe_id}-") as tmp:
            tmp_dir = Path(tmp)
            built_assets: list[Path] = []
            pending: dict[str, dict[str, Any]] = {}

            for line, sides in sorted(grouped.items()):
                if drivers_json.has_version(drivers, line, tag):
                    continue

                pack_id = make_pack_id(line, tag)
                try:
                    host_dl = None
                    guest_dl = None
                    if "host" in sides:
                        host_dl = _download_file(
                            sides["host"]["browser_download_url"],
                            tmp_dir / f"raw-host-{sides['host']['name']}",
                            token=token,
                        )
                    if "guest" in sides:
                        guest_dl = _download_file(
                            sides["guest"]["browser_download_url"],
                            tmp_dir / f"raw-guest-{sides['guest']['name']}",
                            token=token,
                        )

                    vk_api = ""
                    host_side: dict[str, Any] | None = None
                    guest_side: dict[str, Any] | None = None

                    # Emit separate host and guest ZIPs so either side can be picked alone
                    if host_dl is not None:
                        host_zip_name = f"{pack_id}-host.zip"
                        host_out = tmp_dir / host_zip_name
                        h_man, _ = repack_driver_zip(
                            out_zip=host_out,
                            pack_id=f"{pack_id}-host",
                            family=recipe["family"],
                            line=line,
                            version=tag,
                            upstream_repo=repo,
                            upstream_tag=tag,
                            license_spdx=recipe.get("license", "MIT"),
                            host_input=host_dl,
                            host_lib_name=f"{fam['hostLibPrefix']}.so",
                            patchelf_bin=patchelf_bin,
                            allow_older_patchelf=allow_older_patchelf,
                            min_pt_load_align=min_align,
                            host_max_min_api=host_max_min_api,
                            required_rodata=req_ro,
                            forbidden_rodata=forb_ro,
                        )
                        vk_api = h_man["vulkanApiVersion"]
                        host_side = {
                            "url": drivers_json.release_url(gh_tag, host_zip_name, release_repo),
                            "sha256": sha256_file(host_out),
                            "minApi": h_man["host"]["minApi"],
                            "needsLibHardware": h_man["host"]["needsLibHardware"],
                        }
                        built_assets.append(host_out)

                    if guest_dl is not None:
                        guest_zip_name = f"{pack_id}-guest.zip"
                        guest_out = tmp_dir / guest_zip_name
                        g_man, _ = repack_driver_zip(
                            out_zip=guest_out,
                            pack_id=f"{pack_id}-guest",
                            family=recipe["family"],
                            line=line,
                            version=tag,
                            upstream_repo=repo,
                            upstream_tag=tag,
                            license_spdx=recipe.get("license", "MIT"),
                            guest_input=guest_dl,
                            guest_lib_name=fam["guestLibName"],
                            patchelf_bin=patchelf_bin,
                            allow_older_patchelf=allow_older_patchelf,
                            min_pt_load_align=min_align,
                            max_glibc=max_glibc,
                            required_rodata=req_ro,
                            forbidden_rodata=forb_ro,
                        )
                        vk_api = vk_api or g_man["vulkanApiVersion"]
                        guest_side = {
                            "url": drivers_json.release_url(gh_tag, guest_zip_name, release_repo),
                            "sha256": sha256_file(guest_out),
                        }
                        built_assets.append(guest_out)

                    pending[line] = drivers_json.make_entry(
                        version=tag,
                        date=rel_date,
                        recipe=recipe_id,
                        vulkan_api_version=vk_api,
                        host=host_side,
                        guest=guest_side,
                    )
                except Exception as exc:  # noqa: BLE001
                    warnings.append(f"{recipe_id}@{tag} ({line}): {exc}")
                    continue

            if pending and not dry_run:
                if publish and built_assets:
                    sha_lines = [f"{sha256_file(p)}  {p.name}" for p in sorted(built_assets, key=lambda x: x.name)]
                    sha_path = tmp_dir / "SHA256SUMS.txt"
                    sha_path.write_text("\n".join(sha_lines) + "\n", encoding="utf-8")
                    built_assets.append(sha_path)
                    notes = (
                        f"## Mirrored Driver Release `{gh_tag}`\n\n"
                        f"- **Recipe:** `{recipe_id}`\n"
                        f"- **Upstream:** `{repo}` @ `{tag}`\n"
                        f"- **Format:** Oronix driver ZIP (verified ELF64, 16 KiB `PT_LOAD`, `DT_VERNEED`)\n\n"
                        f"```text\n" + "\n".join(sha_lines) + "\n```\n"
                    )
                    _publish_gh_release(
                        gh_repo=release_repo,
                        gh_tag=gh_tag,
                        title=f"Oronix GPU {recipe_id} {tag}",
                        notes=notes,
                        assets=built_assets,
                    )

                for line, entry in pending.items():
                    drivers_json.put(drivers, line, entry)
                new_count += len(pending)

    return new_count, warnings


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Ingest active upstream GPU driver recipes into gpu/drivers.json.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--recipe", action="append", default=[], help="Restrict to specific recipe id(s)")
    parser.add_argument("--publish", action="store_true", help="Publish verified driver ZIPs as GitHub releases")
    parser.add_argument("--dry-run", action="store_true", help="Verify upstream artifacts without modifying drivers.json")
    parser.add_argument("--patchelf", default="patchelf")
    parser.add_argument("--allow-older-patchelf", action="store_true")
    args = parser.parse_args(argv)

    token = os.environ.get("GITHUB_TOKEN", "")
    release_repo = os.environ.get("GITHUB_REPOSITORY", RELEASE_REPO)
    families = load_json(args.root / "families.json")
    drivers = drivers_json.load(args.root)

    filter_ids = set(args.recipe)
    total_new = 0
    all_warnings: list[str] = []

    for rpath in sorted((args.root / "recipes").glob("*.json")):
        rec = load_json(rpath)
        if rec.get("kind") != "ingest":
            continue
        if filter_ids:
            if rec["id"] not in filter_ids:
                continue
        elif rec.get("lifecycle") != "active":
            continue

        added, warns = ingest_recipe(
            rec,
            families,
            drivers,
            token=token,
            publish=args.publish,
            dry_run=args.dry_run,
            patchelf_bin=args.patchelf,
            allow_older_patchelf=args.allow_older_patchelf,
            release_repo=release_repo,
        )
        total_new += added
        all_warnings.extend(warns)

    if total_new > 0 and not args.dry_run:
        drivers_json.save(args.root, drivers)

    for w in all_warnings:
        print(f"WARN: {w}", file=sys.stderr)
    print(f"Ingest complete: {total_new} new driver versions, {len(all_warnings)} warnings.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
