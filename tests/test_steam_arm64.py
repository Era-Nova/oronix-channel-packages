#!/usr/bin/env python3
"""Unit tests for pkgs/steam-arm64.nix wrapper behavior and runtime invariants."""

from __future__ import annotations

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
STEAM_NIX = REPO_ROOT / "pkgs" / "steam-arm64.nix"


def _extract_shell_script(nix_src: str, var_name: str, subs: dict[str, str]) -> str:
    marker = f'{var_name} = pkgs.writeShellScriptBin "'
    start = nix_src.index(marker)
    body_start = nix_src.index("''\n", start) + 3
    body_end = nix_src.index("\n  '';", body_start)
    body = nix_src[body_start:body_end]

    lines = body.splitlines()
    non_empty = [line for line in lines if line.strip()]
    indent = min(len(line) - len(line.lstrip(" ")) for line in non_empty)
    dedented = "\n".join(line[indent:] if len(line) >= indent else line for line in lines)

    for key, val in subs.items():
        dedented = dedented.replace("${" + key + "}", val)
    dedented = dedented.replace("''${", "${")
    return "#!/bin/sh\n" + dedented + "\n"


def _make_executable(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    path.chmod(0o755)


class TestSteamArm64Nix(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.nix_src = STEAM_NIX.read_text(encoding="utf-8")

    def _render_wrapper(self, tmp: Path) -> Path:
        fake_tools = tmp / "fake-tools"
        (fake_tools / "bin").mkdir(parents=True, exist_ok=True)
        fake_libs = tmp / "fake-libs"
        (fake_libs / "lib").mkdir(parents=True, exist_ok=True)
        fake_vk = tmp / "fake-vk" / "lib"
        fake_vk.mkdir(parents=True, exist_ok=True)

        script_text = _extract_shell_script(
            self.nix_src,
            "oronixSteamArm64",
            {
                "steamArm64Tools": str(fake_tools),
                "steamArm64Libs": str(fake_libs),
                "vulkanLoaderLib": str(fake_vk),
                "caCertFile": str(tmp / "ca.crt"),
                "x11LocaleDir": str(tmp / "x11-locale"),
            },
        )
        wrapper = tmp / "oronix-steam-arm64"
        _make_executable(wrapper, script_text)
        return wrapper

    def _render_gpu_run(self, tmp: Path) -> Path:
        script_text = _extract_shell_script(self.nix_src, "oronixGpuRun", {})
        gpu_run = tmp / "oronix-gpu-run"
        _make_executable(gpu_run, script_text)
        return gpu_run

    def test_package_lists_and_lib_precedence(self) -> None:
        libs_block = re.search(r"steamArm64Libs\s*=\s*pkgs\.buildEnv\s*\{(.*?)\n  \};", self.nix_src, re.S)
        self.assertIsNotNone(libs_block)
        libs_text = libs_block.group(1)
        for required in ("libva", "libvdpau", "libsm", "libice", "brotli", "libssh2"):
            self.assertRegex(libs_text, rf"\b{re.escape(required)}\b")
        # Must NOT ship nixpkgs sdl3 which shadows Valve's libSDL3.so.0 (SDL_TryLockJoysticks).
        self.assertNotRegex(libs_text, r"\bsdl3\b")

        tools_block = re.search(r"steamArm64Tools\s*=\s*pkgs\.buildEnv\s*\{(.*?)\n  \};", self.nix_src, re.S)
        self.assertIsNotNone(tools_block)
        tools_text = tools_block.group(1)
        for required in ("lsof", "pciutils", "util-linux", "procps", "curl", "unzip"):
            self.assertRegex(tools_text, rf"\b{re.escape(required)}\b")

        self.assertIn(
            '/run/opengl-driver/lib:$VULKAN_LIB:$STEAM_ROOT/steamrtarm64:$STEAM_ROOT/steamrtarm64/panorama:$STEAM_ROOT/steamrtarm64/libs:$LIBS_DIR:$COMPAT_DIR',
            self.nix_src,
        )

    def test_rendered_script_syntax(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            wrapper = self._render_wrapper(tmp)
            gpu_run = self._render_gpu_run(tmp)
            for script in (wrapper, gpu_run):
                self.assertNotIn("''${", script.read_text(encoding="utf-8"))
                subprocess.run(["sh", "-n", str(script)], check=True)
                subprocess.run(["bash", "-n", str(script)], check=True)

    def test_gallium_driver_pulse_and_rc42_restart(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            wrapper = self._render_wrapper(tmp)
            home = tmp / "home"
            steam_root = home / ".local" / "share" / "Steam"

            # Fake steam binary: exits 42 on first run, dumps env and exits 0 on second run.
            count_file = tmp / "run-count"
            dump_file = tmp / "env-dump"
            fake_steam = steam_root / "steamrtarm64" / "steam"
            _make_executable(
                fake_steam,
                f"""#!/bin/sh
n=0
[ -f "{count_file}" ] && n="$(cat "{count_file}")"
n=$((n + 1))
printf '%s\\n' "$n" > "{count_file}"
if [ "$n" -eq 1 ]; then
  exit 42
fi
{{
  printf 'GALLIUM_DRIVER=%s\\n' "${{GALLIUM_DRIVER:-}}"
  printf 'MESA_LOADER_DRIVER_OVERRIDE=%s\\n' "${{MESA_LOADER_DRIVER_OVERRIDE:-}}"
  printf 'GIO_EXTRA_MODULES=%s\\n' "${{GIO_EXTRA_MODULES:-}}"
  printf 'PULSE_CLIENTCONFIG=%s\\n' "${{PULSE_CLIENTCONFIG:-}}"
  printf 'PULSE_CONF_EXISTS=%s\\n' "$([ -f "${{PULSE_CLIENTCONFIG:-}}" ] && cat "$PULSE_CLIENTCONFIG" || echo missing)"
}} > "{dump_file}"
exit 0
""",
            )

            base_env = {
                "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                "HOME": str(home),
                "DISPLAY": ":0",
                "ORONIX_STEAM_ROOT": str(steam_root),
                "GALLIUM_DRIVER": "zink",
                "MESA_LOADER_DRIVER_OVERRIDE": "zink",
                "GIO_EXTRA_MODULES": "/some/dir",
            }

            # 1. Launch handles the rc=42 restart and clears the inherited zink for llvmpipe & sets pulse autospawn=no.
            run1 = subprocess.run(
                [str(wrapper)],
                env=base_env,
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertIn("code 42", run1.stdout)
            self.assertEqual(count_file.read_text(encoding="utf-8").strip(), "2")

            dumped = dict(
                line.split("=", 1) for line in dump_file.read_text(encoding="utf-8").splitlines() if "=" in line
            )
            self.assertEqual(dumped["GALLIUM_DRIVER"], "")
            self.assertEqual(dumped["MESA_LOADER_DRIVER_OVERRIDE"], "")
            self.assertEqual(dumped["GIO_EXTRA_MODULES"], "")
            self.assertTrue(dumped["PULSE_CLIENTCONFIG"].endswith("/pulse-client.conf"))
            self.assertEqual(dumped["PULSE_CONF_EXISTS"], "autospawn = no")

            # 2. Explicit custom GALLIUM_DRIVER and PULSE_SERVER are preserved.
            count_file.write_text("1\n", encoding="utf-8")
            custom_env = dict(base_env)
            custom_env["GALLIUM_DRIVER"] = "swrast"
            custom_env["PULSE_SERVER"] = "tcp:127.0.0.1:4713"
            subprocess.run([str(wrapper)], env=custom_env, capture_output=True, text=True, check=True)
            dumped2 = dict(
                line.split("=", 1) for line in dump_file.read_text(encoding="utf-8").splitlines() if "=" in line
            )
            self.assertEqual(dumped2["GALLIUM_DRIVER"], "swrast")
            self.assertEqual(dumped2["PULSE_CLIENTCONFIG"], "")

    def test_x11_ui_overrides_and_oronix_gpu_run_roundtrip(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            wrapper = self._render_wrapper(tmp)
            gpu_run = self._render_gpu_run(tmp)
            home = tmp / "home"
            steam_root = home / ".local" / "share" / "Steam"

            ui_dump = tmp / "ui-env"
            game_dump = tmp / "game-env"
            game_nox11_dump = tmp / "game-nox11-env"
            game_keep_dump = tmp / "game-keep-env"

            # Fake steam binary: dumps its own (X11 UI) env, then simulates launching child games via oronix-gpu-run.
            fake_steam = steam_root / "steamrtarm64" / "steam"
            _make_executable(
                fake_steam,
                f"""#!/bin/sh
{{
  printf 'DISPLAY=%s\\n' "${{DISPLAY:-}}"
  printf 'WAYLAND_DISPLAY=%s\\n' "${{WAYLAND_DISPLAY:-}}"
  printf 'SDL_VIDEODRIVER=%s\\n' "${{SDL_VIDEODRIVER:-}}"
  printf 'SDL_VIDEO_DRIVER=%s\\n' "${{SDL_VIDEO_DRIVER:-}}"
  printf 'GDK_BACKEND=%s\\n' "${{GDK_BACKEND:-}}"
  printf 'GALLIUM_DRIVER=%s\\n' "${{GALLIUM_DRIVER:-}}"
  printf 'MESA_LOADER_DRIVER_OVERRIDE=%s\\n' "${{MESA_LOADER_DRIVER_OVERRIDE:-}}"
  printf 'VK_ICD_FILENAMES=%s\\n' "${{VK_ICD_FILENAMES:-}}"
  printf 'LD_PRELOAD=%s\\n' "${{LD_PRELOAD:-}}"
  printf 'ORONIX_STEAM_ORIG_CAPTURED=%s\\n' "${{ORONIX_STEAM_ORIG_CAPTURED:-}}"
  printf 'ORONIX_ORIG_WAYLAND_DISPLAY=%s\\n' "${{ORONIX_ORIG_WAYLAND_DISPLAY:-}}"
  printf 'ORONIX_ORIG_GALLIUM_DRIVER=%s\\n' "${{ORONIX_ORIG_GALLIUM_DRIVER:-}}"
  printf 'ORONIX_ORIG_MESA_LOADER_DRIVER_OVERRIDE=%s\\n' "${{ORONIX_ORIG_MESA_LOADER_DRIVER_OVERRIDE:-}}"
  printf 'ORONIX_ORIG_NIX_LD_LIBRARY_PATH=%s\\n' "${{ORONIX_ORIG_NIX_LD_LIBRARY_PATH:-}}"
}} > "{ui_dump}"

"{gpu_run}" --print-env > "{game_dump}"
"{gpu_run}" --no-x11 --print-env > "{game_nox11_dump}"
"{gpu_run}" --keep-steam-libs --print-env > "{game_keep_dump}"
exit 0
""",
            )

            # Simulate launching from an Oronix Wayland terminal (e.g. kitty) with Zink + Wayland env.
            kitty_env = {
                "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                "HOME": str(home),
                "DISPLAY": ":0",
                "WAYLAND_DISPLAY": "wayland-0",
                "SDL_VIDEODRIVER": "wayland",
                "SDL_VIDEO_DRIVER": "wayland",
                "GDK_BACKEND": "wayland",
                "GALLIUM_DRIVER": "zink",
                "MESA_LOADER_DRIVER_OVERRIDE": "zink",
                "GIO_EXTRA_MODULES": "/nix/store/orig-gio",
                "VK_ICD_FILENAMES": "/run/opengl-driver/share/vulkan/icd.d/freedreno_icd.aarch64.json",
                "LD_PRELOAD": "/usr/lib/zink_kopper.so",
                "NIX_LD_LIBRARY_PATH": "/run/opengl-driver/lib:/orig/nix-ld",
                "ORONIX_STEAM_ROOT": str(steam_root),
            }
            subprocess.run([str(wrapper)], env=kitty_env, capture_output=True, text=True, check=True)

            def parse_dump(path: Path) -> dict[str, str]:
                return dict(
                    line.split("=", 1) for line in path.read_text(encoding="utf-8").splitlines() if "=" in line
                )

            ui = parse_dump(ui_dump)
            self.assertEqual(ui["DISPLAY"], ":0")
            self.assertEqual(ui["WAYLAND_DISPLAY"], "wayland-0")
            self.assertEqual(ui["SDL_VIDEODRIVER"], "x11")
            self.assertEqual(ui["SDL_VIDEO_DRIVER"], "x11")
            self.assertEqual(ui["GDK_BACKEND"], "x11")
            self.assertEqual(ui["GALLIUM_DRIVER"], "")
            self.assertEqual(ui["MESA_LOADER_DRIVER_OVERRIDE"], "")
            self.assertEqual(ui["VK_ICD_FILENAMES"], kitty_env["VK_ICD_FILENAMES"])
            self.assertEqual(ui["LD_PRELOAD"], "/usr/lib/zink_kopper.so")
            self.assertEqual(ui["ORONIX_STEAM_ORIG_CAPTURED"], "1")
            self.assertEqual(ui["ORONIX_ORIG_GALLIUM_DRIVER"], "zink")
            self.assertEqual(ui["ORONIX_ORIG_MESA_LOADER_DRIVER_OVERRIDE"], "zink")
            self.assertEqual(ui["ORONIX_ORIG_NIX_LD_LIBRARY_PATH"], "/run/opengl-driver/lib:/orig/nix-ld")

            game = parse_dump(game_dump)
            self.assertEqual(game["DISPLAY"], ":0")
            self.assertEqual(game["WAYLAND_DISPLAY"], "wayland-0")
            self.assertEqual(game["XDG_SESSION_TYPE"], "wayland")
            self.assertEqual(game["SDL_VIDEODRIVER"], "wayland")
            self.assertEqual(game["SDL_VIDEO_DRIVER"], "wayland")
            self.assertEqual(game["GDK_BACKEND"], "wayland")
            self.assertEqual(game["MESA_LOADER_DRIVER_OVERRIDE"], "zink")
            self.assertEqual(game["GALLIUM_DRIVER"], "zink")
            self.assertEqual(game["VK_ICD_FILENAMES"], kitty_env["VK_ICD_FILENAMES"])
            self.assertEqual(game["LD_PRELOAD"], "/usr/lib/zink_kopper.so")
            self.assertEqual(game["NIX_LD_LIBRARY_PATH"], "/run/opengl-driver/lib:/orig/nix-ld")

            game_nox11 = parse_dump(game_nox11_dump)
            self.assertEqual(game_nox11["DISPLAY"], "")
            self.assertEqual(game_nox11["WAYLAND_DISPLAY"], "wayland-0")
            self.assertEqual(game_nox11["GALLIUM_DRIVER"], "zink")

            game_keep = parse_dump(game_keep_dump)
            self.assertIn("steamrtarm64", game_keep["NIX_LD_LIBRARY_PATH"])

            # Verify oronix-gpu-run also executes commands directly and unsets Steam NIX_LD_LIBRARY_PATH when orig was empty.
            res = subprocess.run(
                [str(gpu_run), "--no-x11", "/bin/sh", "-c", 'printf "%s|%s|%s" "${DISPLAY:-}" "${GALLIUM_DRIVER:-}" "${NIX_LD_LIBRARY_PATH:-}"'],
                env={
                    "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                    "DISPLAY": ":0",
                    "GALLIUM_DRIVER": "swrast",
                    "NIX_LD_LIBRARY_PATH": "/tmp/steam/steamrtarm64:/tmp/compat",
                    "ORONIX_STEAM_ORIG_CAPTURED": "1",
                    "ORONIX_ORIG_NIX_LD_LIBRARY_PATH": "",
                },
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertEqual(res.stdout, "|zink|")


if __name__ == "__main__":
    unittest.main()
