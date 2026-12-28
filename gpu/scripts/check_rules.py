#!/usr/bin/env python3
"""Check gpu/*.json, gpu/recipes/ and gpu/drivers.json for mistakes gpu.nix cannot see:
GPU environment variables outside the allowlist, invalid regexes, rule order, recipe fields
and driver entries. gpu.nix checks the references between lines, quirks and families.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from scripts.common import (
    FAMILY_ID_RE,
    HEX64_RE,
    LINE_ID_RE,
    RECIPE_ID_RE,
    REPO_ROOT,
    SEMVER_RE,
    TAG_RE,
    load_json,
    validate_regex,
    validate_safe_gpu_env,
)

FAULT_ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]{1,63}$")
VALID_LINE_STATUSES = frozenset({"recommended", "available", "yanked"})
VALID_FAULT_STATUSES = frozenset({"open", "fixed", "mitigated"})
VALID_RECIPE_KINDS = frozenset({"ingest", "build"})
VALID_RECIPE_LIFECYCLES = frozenset({"active", "manual", "frozen", "deprecated"})
VALID_CLASSIFIERS = frozenset(
    {
        "turnip-banner",
        "panvk-zenithblue",
        "adrenotools-host-only",
        "mesa-android-container-guest",
        "turnip-peanuts",
        "turnip-stevenmxz",
    }
)
VALID_BUILD_PROFILES = frozenset({"panvk-mesa27-zenithblue", "panvk-kirin990", "turnip-kgsl"})


def load_inputs(root: Path) -> dict[str, Any]:
    return {
        "families": load_json(root / "families.json"),
        "lines": load_json(root / "lines.json"),
        "quirks": load_json(root / "quirks.json"),
        "devices": load_json(root / "devices.json"),
        "faults": load_json(root / "faults.json"),
        "drivers": load_json(root / "drivers.json"),
        "recipes": {p.stem: load_json(p) for p in sorted((root / "recipes").glob("*.json"))},
    }


def _localized(val: Any, context: str) -> list[str]:
    if not isinstance(val, dict):
        return [f"{context}: must be an object with 'en' and 'zh-CN'"]
    return [
        f"{context}: missing or empty {lang!r} text"
        for lang in ("en", "zh-CN")
        if not isinstance(val.get(lang), str) or not val[lang].strip()
    ]


def _patterns(val: Any, context: str, *, required: bool = False) -> list[str]:
    if val is None:
        return [f"{context}: must be a non-empty list"] if required else []
    if not isinstance(val, list) or (required and not val):
        return [f"{context}: must be a {'non-empty ' if required else ''}list of strings"]
    return [
        f"{context}[{i}]: must be a single-line non-empty string"
        for i, item in enumerate(val)
        if not isinstance(item, str) or not item.strip() or any(c in item for c in "\r\n\x00")
    ]


def check_all(root: Path, inputs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    families = inputs["families"]
    lines = inputs["lines"]
    quirks = inputs["quirks"]
    devices = inputs["devices"]

    for fid, fam in families.items():
        ctx = f"families.{fid}"
        if not FAMILY_ID_RE.match(fid):
            errors.append(f"{ctx}: invalid family id")
        for req in ("displayName", "hostBackend", "hostPolicy", "hostLibPrefix", "guestLibName", "icdFileName"):
            if req not in fam:
                errors.append(f"{ctx}: missing required field {req!r}")
        errors.extend(validate_safe_gpu_env(fam.get("defaultGuestEnv", {}), ctx))

    for qid, q in quirks.items():
        errors.extend(validate_safe_gpu_env(q.get("guestEnv", {}), f"quirks.{qid}"))

    recipe_ids = set(inputs["recipes"])
    for stem, rec in inputs["recipes"].items():
        ctx = f"recipes/{stem}.json"
        if rec.get("id") != stem:
            errors.append(f"{ctx}: recipe id {rec.get('id')!r} must match filename stem {stem!r}")
        if not RECIPE_ID_RE.match(stem):
            errors.append(f"{ctx}: invalid recipe id {stem!r}")
        kind = rec.get("kind")
        if kind not in VALID_RECIPE_KINDS:
            errors.append(f"{ctx}: invalid kind {kind!r}")
        if rec.get("family") not in families:
            errors.append(f"{ctx}: unknown family {rec.get('family')!r}")
        if rec.get("lifecycle") not in VALID_RECIPE_LIFECYCLES:
            errors.append(f"{ctx}: invalid lifecycle {rec.get('lifecycle')!r}")
        targets = rec.get("targets")
        if not isinstance(targets, list) or not targets or not set(targets) <= {"host", "guest"}:
            errors.append(f"{ctx}: targets must be a non-empty subset of ['host', 'guest']")

        if kind == "ingest":
            upstream = rec.get("upstream") or {}
            if "/" not in str(upstream.get("repo") or ""):
                errors.append(f"{ctx}: ingest recipe requires upstream.repo ('owner/repo')")
            for rx_key in ("tagIncludeRegex", "tagExcludeRegex"):
                if upstream.get(rx_key):
                    errors.extend(validate_regex(upstream[rx_key], f"{ctx}.upstream.{rx_key}"))
            if rec.get("classifier") not in VALID_CLASSIFIERS:
                errors.append(f"{ctx}: unknown classifier {rec.get('classifier')!r}")
            lmap = rec.get("lineMap")
            if not isinstance(lmap, dict) or not lmap:
                errors.append(f"{ctx}: ingest recipe requires a non-empty lineMap")
            else:
                for line in lmap.values():
                    if line not in lines:
                        errors.append(f"{ctx}: lineMap references unknown line {line!r}")
        elif kind == "build":
            if rec.get("line") not in lines:
                errors.append(f"{ctx}: build recipe references unknown line {rec.get('line')!r}")
            bld = rec.get("build") or {}
            if bld.get("profile") not in VALID_BUILD_PROFILES:
                errors.append(f"{ctx}: unknown build.profile {bld.get('profile')!r}")
            if not re.fullmatch(r"[0-9a-f]{40}", str(bld.get("mesaCommit") or "")):
                errors.append(f"{ctx}: build.mesaCommit must be a 40-char lowercase hex SHA")
            if not TAG_RE.match(str(bld.get("defaultReleaseTag") or "")):
                errors.append(f"{ctx}: invalid build.defaultReleaseTag")
            for rel_patch in bld.get("localPatches") or []:
                patch_path = (root / rel_patch).resolve()
                if not patch_path.is_relative_to(root.resolve()):
                    errors.append(f"{ctx}: localPatch escapes gpu/: {rel_patch!r}")
                elif not patch_path.is_file():
                    errors.append(f"{ctx}: missing localPatch file: {rel_patch!r}")

    for lid, line in lines.items():
        ctx = f"lines.{lid}"
        if not LINE_ID_RE.match(lid):
            errors.append(f"{ctx}: invalid line id")
        if not lid.startswith(f"{line.get('family')}/"):
            errors.append(f"{ctx}: line id must start with '{line.get('family')}/'")
        if line.get("status") not in VALID_LINE_STATUSES:
            errors.append(f"{ctx}: invalid status {line.get('status')!r}")
        if line.get("status") == "yanked" and not str(line.get("yankReason") or "").strip():
            errors.append(f"{ctx}: yanked line must specify yankReason")
        if "hostNote" in line:
            errors.extend(_localized(line["hostNote"], f"{ctx}.hostNote"))
        for rec_key in [line.get("activeRecipe"), *(line.get("fallbackRecipes") or [])]:
            if rec_key not in recipe_ids:
                errors.append(f"{ctx}: recipe {rec_key!r} does not exist in recipes/")
        errors.extend(validate_safe_gpu_env(line.get("guestEnv", {}), ctx))

    errors.extend(validate_regex(str(devices.get("adrenoRegex") or ""), "devices.adrenoRegex"))
    seen_rule_ids: set[str] = set()
    seen_recommend = False
    for idx, rule in enumerate(devices.get("deviceRules") or []):
        rid = str(rule.get("id") or "")
        ctx = f"devices.deviceRules[{idx}] ({rid})"
        if not rid or rid in seen_rule_ids:
            errors.append(f"{ctx}: missing or duplicate rule id")
        seen_rule_ids.add(rid)
        if "chips" in rule:
            errors.extend(_localized(rule["chips"], f"{ctx}.chips"))
        action = rule.get("action")
        if action == "unsupported":
            if seen_recommend:
                errors.append(f"{ctx}: unsupported rule must appear BEFORE all recommend rules")
            errors.extend(_localized(rule.get("reason"), f"{ctx}.reason"))
        elif action == "recommend":
            seen_recommend = True
        else:
            errors.append(f"{ctx}: invalid action {action!r}")
        when = rule.get("when") or {}
        if when.get("rendererRegex"):
            errors.extend(validate_regex(when["rendererRegex"], f"{ctx}.when.rendererRegex"))

    seen_fault_ids: set[str] = set()
    for idx, fr in enumerate(inputs["faults"]):
        fid = str(fr.get("id") or "")
        ctx = f"faults[{idx}] ({fid})"
        if not FAULT_ID_RE.match(fid) or fid in seen_fault_ids:
            errors.append(f"{ctx}: invalid or duplicate fault rule id")
        seen_fault_ids.add(fid)
        if fr.get("family") and fr["family"] not in families:
            errors.append(f"{ctx}: unknown family {fr['family']!r}")
        for line in fr.get("lines") or []:
            if line not in lines:
                errors.append(f"{ctx}: unknown line {line!r}")
        if fr.get("status") not in VALID_FAULT_STATUSES:
            errors.append(f"{ctx}: invalid status {fr.get('status')!r}")
        if fr.get("fixedInTag") and not TAG_RE.match(fr["fixedInTag"]):
            errors.append(f"{ctx}: invalid fixedInTag {fr['fixedInTag']!r}")
        match = fr.get("match") or {}
        errors.extend(_patterns(match.get("lineContainsAll"), f"{ctx}.match.lineContainsAll", required=True))
        for key in ("lineContainsAny", "contextContainsAny", "signalHints"):
            errors.extend(_patterns(match.get(key), f"{ctx}.match.{key}"))
        for key in ("title", "cause", "fix"):
            errors.extend(_localized(fr.get(key), f"{ctx}.{key}"))
        if fr.get("workaround") is not None:
            errors.extend(_localized(fr["workaround"], f"{ctx}.workaround"))

    for lid, versions in inputs["drivers"].items():
        seen_versions: set[str] = set()
        for v in versions:
            ctx = f"drivers.{lid}.{v.get('version')}"
            if not TAG_RE.match(str(v.get("version") or "")) or v["version"] in seen_versions:
                errors.append(f"{ctx}: invalid or duplicate version")
            seen_versions.add(str(v.get("version")))
            if v.get("recipe") not in recipe_ids:
                errors.append(f"{ctx}: unknown recipe {v.get('recipe')!r}")
            if not SEMVER_RE.match(str(v.get("vulkanApiVersion") or "")):
                errors.append(f"{ctx}: invalid vulkanApiVersion {v.get('vulkanApiVersion')!r}")
            if "host" not in v and "guest" not in v:
                errors.append(f"{ctx}: provides neither host nor guest")
            for side in ("host", "guest"):
                if side in v and not HEX64_RE.match(str(v[side].get("sha256") or "")):
                    errors.append(f"{ctx}.{side}.sha256 must be 64 lowercase hex chars")
        order = [(v.get("date", ""), v.get("version", "")) for v in versions]
        if order != sorted(order, reverse=True):
            errors.append(f"drivers.{lid}: versions must be listed newest first")

    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check the GPU rules, recipes and driver list.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    args = parser.parse_args(argv)
    errors = check_all(args.root, load_inputs(args.root))
    for err in errors:
        print(f"ERROR: {err}", file=sys.stderr)
    if errors:
        return 1
    print("GPU rules, recipes and drivers are consistent.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
