#!/usr/bin/env python3
"""Tests for gpu/*.json, recipes, the GPU env allowlist, golden device fixtures and generated docs."""

from __future__ import annotations

import copy
import shutil
import tempfile
import unittest
from pathlib import Path

from scripts.check_rules import check_all, load_inputs
from scripts.common import REPO_ROOT, validate_safe_gpu_env
from scripts.gen_compat_docs import generate_docs, render_compatibility_md
from scripts.match_device import run_fixtures


class RulesTests(unittest.TestCase):
    def test_repo_rules_recipes_and_drivers_check_cleanly(self) -> None:
        errors = check_all(REPO_ROOT, load_inputs(REPO_ROOT))
        self.assertEqual(errors, [], f"Check errors: {errors}")

    def test_all_golden_device_fixtures_pass(self) -> None:
        total, failures = run_fixtures(REPO_ROOT / "devices.json", REPO_ROOT / "tests/device_fixtures.json")
        self.assertGreaterEqual(total, 20)
        self.assertEqual(failures, [], f"Fixture failures: {failures}")

    def test_closed_gpu_env_allowlist_rejects_dangerous_vars(self) -> None:
        self.assertEqual(validate_safe_gpu_env({"PANVK_KBASE_DRI3": "1", "TU_DEBUG": "sysmem"}, "ok"), [])
        for bad_key in ("LD_PRELOAD", "LD_LIBRARY_PATH", "PATH", "VK_DRIVER_FILES", "ORONIX_TOKEN", "HOME"):
            errs = validate_safe_gpu_env({bad_key: "x"}, "bad")
            self.assertTrue(errs, f"Expected {bad_key} to be rejected")
        self.assertTrue(validate_safe_gpu_env({"TU_DEBUG": "a\nLD_PRELOAD=/x"}, "nl"))
        self.assertTrue(validate_safe_gpu_env({"TU_DEBUG": "$(id)"}, "cmd"))

    def test_unsupported_after_recommend_rule_is_rejected(self) -> None:
        inputs = copy.deepcopy(load_inputs(REPO_ROOT))
        inputs["devices"]["deviceRules"].append(
            {
                "id": "late-unsupported",
                "action": "unsupported",
                "when": {"rendererRegex": "bogus"},
                "reason": {"en": "No", "zh-CN": "不支持"},
            }
        )
        errors = check_all(REPO_ROOT, inputs)
        self.assertTrue(any("BEFORE all recommend rules" in e for e in errors), errors)

    def test_driver_entries_are_checked(self) -> None:
        inputs = copy.deepcopy(load_inputs(REPO_ROOT))
        versions = inputs["drivers"]["turnip/standard"]
        versions.append(dict(versions[0], version="v0-old", date="2000-01-01", recipe="nope"))
        versions.insert(0, dict(versions[-1], version="v0-misplaced", recipe=versions[1]["recipe"]))
        errors = check_all(REPO_ROOT, inputs)
        self.assertTrue(any("unknown recipe 'nope'" in e for e in errors), errors)
        self.assertTrue(any("newest first" in e for e in errors), errors)

    def test_compat_docs_generation_and_drift_check(self) -> None:
        inputs = load_inputs(REPO_ROOT)
        en_md = render_compatibility_md(inputs, lang="en")
        zh_md = render_compatibility_md(inputs, lang="zh-CN")
        self.assertIn("panvk/universal", en_md)
        self.assertIn("mali-csf-0x88", en_md)
        self.assertIn("mali-v15-unsupported", en_md)
        self.assertIn("panvk-kbase-v27.0.0-oronix.2", zh_md)
        self.assertIn("玄戒 O1", zh_md)

        with tempfile.TemporaryDirectory(prefix="oronix-docs-test-") as tmp:
            root = Path(tmp) / "gpu"
            shutil.copytree(REPO_ROOT, root, ignore=shutil.ignore_patterns("docs", "__pycache__"))
            ok_before, drift_before = generate_docs(root, check=True)
            self.assertFalse(ok_before)
            self.assertEqual(len(drift_before), 2)

            ok_write, written = generate_docs(root, check=False)
            self.assertTrue(ok_write)
            self.assertEqual(written, ["docs/COMPATIBILITY.md", "docs/COMPATIBILITY_zh.md"])

            ok_after, drift_after = generate_docs(root, check=True)
            self.assertTrue(ok_after)
            self.assertEqual(drift_after, [])


if __name__ == "__main__":
    unittest.main()
