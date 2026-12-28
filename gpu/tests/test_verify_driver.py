#!/usr/bin/env python3
"""Unit tests for the driver verifier (scripts/verify_driver.py)."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from scripts.verify_driver import verify_library
from tests.elf_builder import PF_R, PF_W, PF_X, build_synthetic_elf, write_valid_guest_so, write_valid_host_so


class VerifyDriverTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="oronix-test-verify-")
        self.tmp = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_valid_host_and_guest_libraries(self) -> None:
        host_so = write_valid_host_so(self.tmp / "libvulkan_freedreno.so")
        h_rep = verify_library(host_so, "host")
        self.assertTrue(h_rep.ok, h_rep.errors)
        self.assertEqual(h_rep.details["host"]["derivedMinApi"], 28)

        guest_so = write_valid_guest_so(self.tmp / "libvulkan_freedreno.so")
        g_rep = verify_library(guest_so, "guest")
        self.assertTrue(g_rep.ok, g_rep.errors)
        self.assertEqual(g_rep.details["guest"]["maxGlibc"], "2.38")

    def test_host_derives_libc_r_api30_and_enforces_cap(self) -> None:
        host_so = write_valid_host_so(
            self.tmp / "libvulkan_freedreno.so",
            verneed={"libc.so": ["LIBC_P", "LIBC_R"]},
        )
        rep = verify_library(host_so, "host", host_max_min_api=29)
        self.assertFalse(rep.ok)
        self.assertEqual(rep.details["host"]["derivedMinApi"], 30)
        self.assertTrue(any("API 30" in e for e in rep.errors), rep.errors)

    def test_guest_rejects_glibc_above_ceiling(self) -> None:
        guest_so = write_valid_guest_so(
            self.tmp / "libvulkan_panfrost.so",
            verneed={"libc.so.6": ["GLIBC_2.39"]},
        )
        rep = verify_library(guest_so, "guest")
        self.assertFalse(rep.ok)
        self.assertTrue(any("GLIBC_2.39" in e for e in rep.errors), rep.errors)

    def test_rejects_4k_pt_load_and_misaligned_vaddr(self) -> None:
        so_4k = write_valid_host_so(self.tmp / "h4k.so", pt_load_align=0x1000)
        rep = verify_library(so_4k, "host")
        self.assertFalse(rep.ok)
        self.assertTrue(any("alignment" in e for e in rep.errors), rep.errors)

        so_mis = write_valid_guest_so(self.tmp / "gmis.so", pt_load_vaddr_misalign=0x1000)
        rep2 = verify_library(so_mis, "guest")
        self.assertFalse(rep2.ok)
        self.assertTrue(any("misaligned" in e for e in rep2.errors), rep2.errors)

    def test_rejects_wx_load_exec_stack_interp_textrel(self) -> None:
        bad = self.tmp / "bad.so"
        bad.write_bytes(
            build_synthetic_elf(
                pt_load_flags=PF_R | PF_W | PF_X,
                gnu_stack_exec=True,
                add_pt_interp=True,
                dt_textrel=True,
                dt_rpath="/tmp/bad",
                dt_runpath="/var/tmp/panvk",
                dt_needed=["libc.so.6", "libLLVM-18.so", "libSPIRV-Tools.so"],
                exported_symbols=[],
            )
        )
        rep = verify_library(bad, "guest")
        self.assertFalse(rep.ok)
        joined = "\n".join(rep.errors)
        for token in (
            "PF_W|PF_X",
            "PT_INTERP",
            "PT_GNU_STACK",
            "DT_TEXTREL",
            "vk_icdGetInstanceProcAddr",
            "vk_icdNegotiateLoaderICDInterfaceVersion",
        ):
            self.assertIn(token, joined)

    def test_host_rejects_x11_and_glibc(self) -> None:
        bad_host = write_valid_host_so(
            self.tmp / "bad_host.so",
            dt_needed=["libc.so", "libc.so.6", "libX11.so.6"],
        )
        rep = verify_library(bad_host, "host")
        self.assertFalse(rep.ok)
        joined = "\n".join(rep.errors)
        self.assertIn("libc.so.6", joined)
        self.assertIn("libX11.so.6", joined)

    def test_rodata_markers_required_and_forbidden(self) -> None:
        so = write_valid_guest_so(
            self.tmp / "panvk.so",
            rodata=b"A" * 100 + b"PANVK_KBASE_DRI3\x00dup() failed: %m\x00",
        )
        rep = verify_library(
            so,
            "guest",
            required_rodata=(b"PANVK_KBASE_DRI3", b"sync_file duplication failed: %m"),
            forbidden_rodata=(b"dup() failed: %m",),
        )
        self.assertFalse(rep.ok)
        joined = "\n".join(rep.errors)
        self.assertIn("sync_file duplication failed: %m", joined)
        self.assertIn("dup() failed: %m", joined)


if __name__ == "__main__":
    unittest.main()
