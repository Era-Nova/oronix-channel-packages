#!/usr/bin/env python3
"""Unit tests for upstream asset classification and ingestion into drivers.json (scripts/ingest.py)."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path
from unittest import mock

from scripts.common import REPO_ROOT, dump_json, load_json, write_deterministic_zip
from scripts import drivers as drivers_json
from scripts.ingest import (
    classify_asset,
    ingest_recipe,
    make_github_release_tag,
    make_pack_id,
)
from tests.elf_builder import write_valid_host_so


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

    def test_put_replaces_a_version_and_keeps_newest_first(self) -> None:
        drivers: dict = {}
        old = drivers_json.make_entry(version="v1", date="2026-01-01", recipe="r", vulkan_api_version="1.4.0")
        new = drivers_json.make_entry(version="v2", date="2026-02-01", recipe="r", vulkan_api_version="1.4.0")
        drivers_json.put(drivers, "turnip/standard", old)
        drivers_json.put(drivers, "turnip/standard", new)
        self.assertEqual([v["version"] for v in drivers["turnip/standard"]], ["v2", "v1"])
        rebuilt = dict(old, vulkanApiVersion="1.4.1")
        drivers_json.put(drivers, "turnip/standard", rebuilt)
        self.assertEqual(len(drivers["turnip/standard"]), 2)
        self.assertEqual(drivers["turnip/standard"][1]["vulkanApiVersion"], "1.4.1")
        self.assertTrue(drivers_json.has_version(drivers, "turnip/standard", "v1"))

    def test_id_and_tag_helpers(self) -> None:
        self.assertEqual(make_pack_id("panvk/kirin990", "v1.0.004-oronix.1"), "panvk-kirin990-v1.0.004-oronix.1")
        self.assertEqual(make_github_release_tag("turnip-banner", "v27.0.0-r2"), "turnip-banner-v27.0.0-r2")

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

    def test_unmatched_releases_do_not_consume_max_mirrored_slots(self) -> None:
        families = load_json(REPO_ROOT / "families.json")
        recipe = dict(load_json(REPO_ROOT / "recipes/turnip-peanuts.json"))
        recipe["upstream"] = dict(recipe["upstream"], maxMirroredReleases=1)
        fake_releases = [
            {"tag_name": "P2-empty", "draft": False, "prerelease": False, "published_at": "2026-12-20T00:00:00Z", "assets": []},
            {"tag_name": "P1-empty", "draft": False, "prerelease": False, "published_at": "2026-12-19T00:00:00Z", "assets": []},
            {
                "tag_name": "P1-Fix",
                "draft": False,
                "prerelease": False,
                "published_at": "2026-12-18T00:00:00Z",
                "assets": [
                    {
                        "name": "Turnip_A6xx_A7xx_P1-Fix.zip",
                        "browser_download_url": "https://example.invalid/Turnip_A6xx_A7xx_P1-Fix.zip",
                    }
                ],
            },
        ]
        drivers: dict = {}
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            host_so = write_valid_host_so(
                tmp_dir / "vulkan.ad0xxx.so",
                rodata=b"Turnip Adreno\x00/dev/kgsl-3d0\x00",
            )
            fake_zip = tmp_dir / "Turnip_A6xx_A7xx_P1-Fix.zip"
            write_deterministic_zip(
                fake_zip,
                {
                    "vulkan.ad0xxx.so": host_so.read_bytes(),
                    "meta.json": dump_json(
                        {
                            "schemaVersion": 1,
                            "name": "Turnip_A6xx_A7xx_P1-Fix",
                            "driverVersion": "Vulkan 1.4.367",
                            "minApi": 30,
                            "libraryName": "vulkan.ad0xxx.so",
                        }
                    ).encode("utf-8"),
                },
            )

            def fake_download(_url: str, dest: Path, **_kwargs) -> Path:
                dest.write_bytes(fake_zip.read_bytes())
                return dest

            with (
                mock.patch("scripts.ingest._github_api_json", return_value=fake_releases),
                mock.patch("scripts.ingest._download_file", side_effect=fake_download) as dl_mock,
            ):
                added, warns = ingest_recipe(recipe, families, drivers, dry_run=False)
                self.assertEqual(warns, [])
                self.assertEqual(added, 1)
                self.assertEqual(dl_mock.call_count, 1)
                [entry] = drivers["turnip/peanuts"]
                self.assertEqual(entry["version"], "P1-Fix")
                self.assertEqual(entry["recipe"], "turnip-peanuts")
                self.assertEqual(entry["host"]["minApi"], 28)
                self.assertTrue(entry["host"]["url"].startswith(
                    "https://github.com/Era-Nova/oronix-channel-packages/releases/download/turnip-peanuts-P1-Fix/"
                ))


if __name__ == "__main__":
    unittest.main()
