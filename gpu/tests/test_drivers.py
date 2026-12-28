#!/usr/bin/env python3
"""Unit tests for the guest sources recorded from build recipes (scripts/drivers.py)."""

from __future__ import annotations

import unittest

from scripts.common import REPO_ROOT, load_json
from scripts.drivers import mesa_guest


class MesaGuestTests(unittest.TestCase):
    def test_guest_pins_the_recipe_sources(self) -> None:
        build = load_json(REPO_ROOT / "recipes" / "panvk-kbase-hotfix.json")["build"]
        guest = mesa_guest(REPO_ROOT, build)
        self.assertEqual(guest["mesa"], {"rev": build["mesaCommit"], "hash": build["mesaHash"]})
        [up] = guest["upstream"]
        self.assertEqual(set(up), {"url", "rev", "hash", "paths"})
        self.assertEqual(guest["patches"], build["patches"])

    def test_guest_patches_follow_the_shared_patches(self) -> None:
        build = load_json(REPO_ROOT / "recipes" / "turnip-mesa-fallback.json")["build"]
        build = dict(build, patches=["panvk-kbase-hotfix/0176-kbase-close-imported-sync-files-mesa27.patch"])
        self.assertEqual(
            mesa_guest(REPO_ROOT, build)["patches"],
            [
                "panvk-kbase-hotfix/0176-kbase-close-imported-sync-files-mesa27.patch",
                "turnip-mesa-fallback/0001-kgsl-drm-node.patch",
            ],
        )

    def test_missing_patch_file_is_rejected(self) -> None:
        build = load_json(REPO_ROOT / "recipes" / "turnip-mesa-fallback.json")["build"]
        with self.assertRaises(ValueError):
            mesa_guest(REPO_ROOT, dict(build, guestPatches=["turnip-mesa-fallback/missing.patch"]))


if __name__ == "__main__":
    unittest.main()
