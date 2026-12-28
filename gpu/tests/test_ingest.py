#!/usr/bin/env python3
"""Unit tests for upstream asset classification and ingestion into drivers.json (scripts/ingest.py)."""

from __future__ import annotations

import io
import json
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

from scripts.common import REPO_ROOT, Rejected, load_json, sha256_file
from scripts import drivers as drivers_json
from scripts.ingest import classify_asset, ingest_recipe
from tests.elf_builder import write_valid_guest_so, write_valid_host_so


class IngestTests(unittest.TestCase):
    def test_classify_turnip_banner(self) -> None:
        tag = "v27.0.0-20261225-r2"
        self.assertEqual(
            classify_asset("turnip-banner", f"Turnip-{tag}.zip", tag),
            ("host", "Standard"),
        )
        self.assertEqual(
            classify_asset("turnip-banner", f"Turnip-{tag}-Linux.zip", tag),
            ("guest", "Standard"),
        )
        self.assertEqual(
            classify_asset("turnip-banner", f"Turnip-{tag}-A8xx-Linux.zip", tag),
            ("guest", "A8xx"),
        )
        self.assertEqual(
            classify_asset("turnip-banner", f"Turnip-{tag}-8G2-OneUI.zip", tag),
            ("host", "8G2-OneUI"),
        )
        # Termux Bionic -Wayland.zip must be ignored
        self.assertIsNone(classify_asset("turnip-banner", f"Turnip-{tag}-Wayland.zip", tag))

    def test_classify_panvk_zenithblue(self) -> None:
        self.assertEqual(
            classify_asset("panvk-zenithblue", "Mesa-PanVK-Android-v27.0.0-adrenotools.zip", "v27.0.0"),
            ("host", "PanVK-Universal"),
        )
        self.assertEqual(
            classify_asset("panvk-zenithblue", "Mesa-PanVK-v27.0.0-EMULATOR.zip", "v27.0.0"),
            ("guest", "PanVK-Universal"),
        )
        self.assertIsNone(
            classify_asset("panvk-zenithblue", "Mesa-PanVK-Winlator-cmod-adrenotools.zip", "v27.0.0")
        )

    def test_put_replaces_a_version_and_keeps_the_newest(self) -> None:
        drivers: dict = {}

        def entry(version: str, date: str, api: str = "1.4.0") -> dict:
            return drivers_json.make_entry(
                version=version, date=date, recipe="r", vulkan_api_version=api, host={"url": "u"}
            )

        for i in range(1, 5):
            drivers_json.put(drivers, "turnip-standard", entry(f"v{i}", f"2026-0{i}-01"))
        self.assertEqual([v["version"] for v in drivers["turnip-standard"]], ["v4", "v3", "v2"])
        drivers_json.put(drivers, "turnip-standard", entry("v3", "2026-03-01", "1.4.1"))
        self.assertEqual(len(drivers["turnip-standard"]), 3)
        self.assertEqual(drivers["turnip-standard"][1]["vulkanApiVersion"], "1.4.1")
        self.assertTrue(drivers_json.has_version(drivers, "turnip-standard", "v2"))
        drivers_json.put(drivers, "turnip-standard", entry("v0", "2025-12-01"))
        self.assertFalse(drivers_json.has_version(drivers, "turnip-standard", "v0"))

    def test_pick_library_in_zip_and_tar(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            adrenotools = tmp_dir / "a.zip"
            with zipfile.ZipFile(adrenotools, "w") as zf:
                zf.writestr("meta.json", json.dumps({"libraryName": "vulkan.ad07xx.so"}))
                zf.writestr("vulkan.ad07xx.so", b"x")
                zf.writestr("libfoo.so", b"x")
            self.assertEqual(drivers_json.pick_library(adrenotools, "libvulkan_freedreno.so"), "vulkan.ad07xx.so")

            deb = tmp_dir / "mesa.tar.gz"
            with tarfile.open(deb, "w:gz") as tf:
                for name in ("./usr/lib/aarch64-linux-gnu/libvulkan_freedreno.so", "./usr/lib/aarch64-linux-gnu/libEGL_mesa.so"):
                    info = tarfile.TarInfo(name)
                    info.size = 1
                    tf.addfile(info, io.BytesIO(b"x"))
            self.assertEqual(
                drivers_json.pick_library(deb, "libvulkan_freedreno.so"),
                "usr/lib/aarch64-linux-gnu/libvulkan_freedreno.so",
            )

            ambiguous = tmp_dir / "b.zip"
            with zipfile.ZipFile(ambiguous, "w") as zf:
                zf.writestr("one.so", b"x")
                zf.writestr("two.so", b"x")
            with self.assertRaises(Rejected):
                drivers_json.pick_library(ambiguous, "libvulkan_freedreno.so")

    def test_classify_mesa_android_container_guest(self) -> None:
        self.assertEqual(
            classify_asset(
                "mesa-android-container-guest",
                "mesa-for-android-container_27.0.0-devel-20261129-r2_debian_trixie_arm64.tar.gz",
                "mesa-27.0.0-devel-20261129-r2",
            ),
            ("guest", "Standard"),
        )
        for ignored in (
            "mesa-for-android-container_27.0.0-devel-20261129-r2_ubuntu_noble_arm64.tar.gz",
            "mesa-for-android-container_27.0.0-devel-20261129-r2_alpine_3.24_arm64.tar.gz",
            "mesa-for-android-container_27.0.0-devel-20261129-r2_debian_trixie_amd64.tar.gz",
            "turnip_27.0.0-devel-20261129-r1_debian_trixie_arm64.tar.gz",
            "panvk_27.0.0-devel-20261025-r1_debian_trixie_arm64.tar.gz",
        ):
            self.assertIsNone(
                classify_asset("mesa-android-container-guest", ignored, "mesa-27.0.0-devel-20261129-r2")
            )

    def test_classify_turnip_peanuts(self) -> None:
        self.assertEqual(
            classify_asset("turnip-peanuts", "Turnip_A6xx_A7xx_P1-Fix.zip", "P1-Fix"),
            ("host", "A6xx-A7xx"),
        )
        self.assertEqual(
            classify_asset("turnip-peanuts", "Turnip_A8xx_P1-Fix.zip", "P1-Fix"),
            ("host", "A8xx"),
        )
        self.assertEqual(
            classify_asset(
                "turnip-peanuts",
                "Turnip-Peanuts-A6xx-A7xx-27.0.0-devel-2648b2059f.zip",
                "turnip-peanuts-2648b2059f-r42",
            ),
            ("host", "A6xx-A7xx"),
        )
        self.assertEqual(
            classify_asset(
                "turnip-peanuts",
                "Turnip-Peanuts-A8xx-Gen8-27.0.0-devel-b6d490eaa1.zip",
                "turnip-peanuts-2648b2059f-r42",
            ),
            ("host", "A8xx"),
        )
        for ignored in (
            "Turnip_A6xx_A7xx_P1-Fix-Linux.zip",
            "Turnip_A8xx_P1-Fix-Wayland.zip",
            "Turnip_Magisk_P1-Fix.zip",
            "README.txt",
        ):
            self.assertIsNone(classify_asset("turnip-peanuts", ignored, "P1-Fix"))

    def test_classify_turnip_stevenmxz(self) -> None:
        self.assertEqual(
            classify_asset("turnip-stevenmxz", "Turnip_v27.0.0-R4.zip", "v27-r4"),
            ("host", "Standard"),
        )
        self.assertEqual(
            classify_asset("turnip-stevenmxz", "Turnip_v27.0.0-R4-Oneui.zip", "v27-r4"),
            ("host", "OneUI"),
        )
        self.assertEqual(
            classify_asset("turnip-stevenmxz", "Turnip_Gen8_V41.zip", "v27-r4"),
            ("host", "Gen8"),
        )
        self.assertEqual(
            classify_asset("turnip-stevenmxz", "Turnip_v27.0.0-R3.zip", "v40"),
            ("host", "Standard"),
        )
        # Proprietary Qualcomm zips & game-specific patched/unified zips must be ignored
        for ignored in (
            "v891.17.zip",
            "891.11.zip",
            "Turnip_v27.0.0-R4-patch.zip",
            "Turnip_Gen8_V41_patched.zip",
            "Turnip_Gen8_V39_Patched.zip",
            "Turnip_v27.0.0-R4-Unified.zip",
            "Turnip_v27.0.0-R4-Linux.zip",
        ):
            self.assertIsNone(classify_asset("turnip-stevenmxz", ignored, "v27-r4"))

    def test_classify_adrenotools_host_only_for_fristonerr(self) -> None:
        self.assertEqual(
            classify_asset("adrenotools-host-only", "PanVK-FristOneRR-v4.0.1.zip", "v4.0.1"),
            ("host", "default"),
        )
        for ignored in (
            "SHA256SUMS.txt",
            "PanVK-FristOneRR-v4.0.1-Linux.zip",
            "PanVK-FristOneRR-v4.0.1-Wayland.zip",
            "panvk_faux123_universal_v2.0.0.adpkg.zip",
        ):
            self.assertIsNone(classify_asset("adrenotools-host-only", ignored, "v4.0.1"))

    def test_records_upstream_assets_and_skips_tags_without_driver_assets(self) -> None:
        recipe = load_json(REPO_ROOT / "recipes/turnip-banner.json")
        tag = "v27.0.0-20261225-r2"
        host_url = f"https://example.invalid/Turnip-{tag}.zip"
        guest_url = f"https://example.invalid/Turnip-{tag}-Linux.zip"
        fake_releases = [
            {"tag_name": "v27.0.1-empty", "draft": False, "prerelease": False, "assets": []},
            {
                "tag_name": tag,
                "draft": False,
                "prerelease": False,
                "published_at": "2026-12-18T00:00:00Z",
                "assets": [
                    {"name": f"Turnip-{tag}.zip", "browser_download_url": host_url},
                    {"name": f"Turnip-{tag}-Linux.zip", "browser_download_url": guest_url},
                ],
            },
        ]
        drivers: dict = {}
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            host_zip = tmp_dir / "host.zip"
            with zipfile.ZipFile(host_zip, "w") as zf:
                zf.writestr("meta.json", json.dumps({"libraryName": "vulkan.ad07xx.so", "driverVersion": "Vulkan 1.4.367"}))
                zf.write(write_valid_host_so(tmp_dir / "h.so"), "vulkan.ad07xx.so")
            guest_zip = tmp_dir / "guest.zip"
            with zipfile.ZipFile(guest_zip, "w") as zf:
                zf.write(write_valid_guest_so(tmp_dir / "g.so"), "lib/libvulkan_freedreno.so")
            archives = {host_url: host_zip, guest_url: guest_zip}

            def fake_download(url: str, dest: Path, **_kwargs) -> Path:
                dest.write_bytes(archives[url].read_bytes())
                return dest

            with (
                mock.patch("scripts.ingest._github_api_json", return_value=fake_releases),
                mock.patch("scripts.ingest._download_file", side_effect=fake_download),
            ):
                added, warns = ingest_recipe(recipe, drivers, library="libvulkan_freedreno.so")

            self.assertEqual(warns, [])
            self.assertEqual(added, 1)
            [entry] = drivers["turnip-standard"]
            self.assertEqual(entry["version"], tag)
            self.assertEqual(entry["date"], "2026-12-18")
            self.assertEqual(entry["vulkanApiVersion"], "1.4.367")
            self.assertEqual(
                entry["host"],
                {"url": host_url, "sha256": sha256_file(host_zip), "path": "vulkan.ad07xx.so", "minApi": 28},
            )
            self.assertEqual(
                entry["guest"],
                {"url": guest_url, "sha256": sha256_file(guest_zip), "path": "lib/libvulkan_freedreno.so"},
            )


if __name__ == "__main__":
    unittest.main()
