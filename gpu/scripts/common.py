#!/usr/bin/env python3
"""Shared constants, ELF allowlists and I/O helpers for the GPU driver tooling (standard library only)."""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import tarfile
import zipfile
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent

MAX_DOWNLOAD_BYTES = 256 * 1024 * 1024
MAX_MEMBER_BYTES = 256 * 1024 * 1024

MIN_PT_LOAD_ALIGN = 16384  # 16 KiB pages on Android 15+
DEFAULT_MAX_GLIBC = (2, 38)
DEFAULT_MAX_GLIBCXX = (3, 4, 29)
DEFAULT_MAX_CXXABI = (1, 3, 13)

# The libraries a host driver may link against on Android.
ALLOWED_HOST_DT_NEEDED: frozenset[str] = frozenset(
    {
        "libc.so",
        "libm.so",
        "libdl.so",
        "liblog.so",
        "libz.so",
        "libnativewindow.so",
        "libsync.so",
        "libhardware.so",
    }
)

BIONIC_VERNEED_API: dict[str, int] = {
    "LIBC": 28,
    "LIBC_N": 28,
    "LIBC_O": 28,
    "LIBC_P": 28,
    "LIBC_Q": 29,
    "LIBC_R": 30,
    "LIBC_S": 31,
    "LIBC_T": 33,
    "LIBC_U": 34,
    "LIBC_V": 35,
    "LIBC_W": 36,
}


def kinds(root: Path = REPO_ROOT) -> dict[str, dict[str, str]]:
    """The library and ICD manifest names of each driver kind, as lib/gpu.nix uses them."""
    return load_json(root / "kinds.json")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fp:
        for chunk in iter(lambda: fp.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def utc_today() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")


def dump_json(obj: Any) -> str:
    return json.dumps(obj, indent=2, ensure_ascii=False) + "\n"


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, obj: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(dump_json(obj), encoding="utf-8")


def parse_version_tuple(raw: str) -> tuple[int, ...]:
    parts = [p for p in raw.strip().split(".") if p != ""]
    if not parts or any(not p.isdigit() for p in parts):
        raise ValueError(f"Invalid numeric version string: {raw!r}")
    return tuple(int(p) for p in parts)


def archive_members(archive: Path) -> list[str]:
    """The regular files of a ZIP or tar archive, by the path lib/gpu.nix finds them at after unpacking."""
    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as zf:
            return sorted(i.filename for i in zf.infolist() if not i.is_dir())
    with tarfile.open(archive, "r:*") as tf:
        return sorted(i.name.removeprefix("./") for i in tf.getmembers() if i.isreg())


def read_member(archive: Path, member: str) -> bytes:
    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as zf:
            info = zf.getinfo(member)
            if info.file_size > MAX_MEMBER_BYTES:
                raise ValueError(f"{member} in {archive.name} is {info.file_size} bytes")
            return zf.read(info)
    with tarfile.open(archive, "r:*") as tf:
        for info in tf.getmembers():
            if info.isreg() and info.name.removeprefix("./") == member:
                if info.size > MAX_MEMBER_BYTES:
                    raise ValueError(f"{member} in {archive.name} is {info.size} bytes")
                fh = tf.extractfile(info)
                assert fh is not None
                return fh.read()
    raise KeyError(f"{member} not in {archive.name}")
