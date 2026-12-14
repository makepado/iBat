#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Validates iBattery/Localization/Localizable.xcstrings completeness across en, ko, ja
# and verifies 1:1 parity with keys referenced in iBattery Swift sources.

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

REQUIRED_LOCALES = ("en", "ko", "ja")
FORMAT_TOKEN_RE = re.compile(r"%(%|(?:\d+\$)?[-+ #0]*(?:\d+)?(?:\.\d+)?(?:ll|l|hh|h|z|t|j)?[diuoxXfFeEgGaAcsp@])")


def extract_placeholders(value: str) -> list[str]:
    tokens: list[str] = []
    for match in FORMAT_TOKEN_RE.finditer(value):
        token = match.group(0)
        if token == "%%":
            continue
        tokens.append(token)
    return sorted(tokens) if any("$" in t for t in tokens) else tokens


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    catalog_path = repo_root / "iBattery" / "Localization" / "Localizable.xcstrings"
    swift_root = repo_root / "iBattery"

    if not catalog_path.is_file():
        print(f"ERROR: Missing String Catalog at {catalog_path}", file=sys.stderr)
        return 1

    data = json.loads(catalog_path.read_text(encoding="utf-8"))
    if data.get("sourceLanguage") != "en":
        print(f"ERROR: Expected sourceLanguage 'en', got {data.get('sourceLanguage')!r}", file=sys.stderr)
        return 1

    strings: dict = data.get("strings", {})
    if not strings:
        print("ERROR: String Catalog contains no keys", file=sys.stderr)
        return 1

    errors: list[str] = []
    for key, entry in sorted(strings.items()):
        locs = entry.get("localizations", {})
        placeholders_by_locale: dict[str, list[str]] = {}
        for locale in REQUIRED_LOCALES:
            loc_entry = locs.get(locale)
            if not loc_entry:
                errors.append(f"[{key}] missing locale '{locale}'")
                continue
            unit = loc_entry.get("stringUnit", {})
            state = unit.get("state")
            value = unit.get("value", "")
            if state != "translated":
                errors.append(f"[{key}] locale '{locale}' state is {state!r}, expected 'translated'")
            if not isinstance(value, str) or not value.strip():
                errors.append(f"[{key}] locale '{locale}' has empty translation")
                continue
            placeholders_by_locale[locale] = extract_placeholders(value)

        if len(placeholders_by_locale) == len(REQUIRED_LOCALES):
            baseline = placeholders_by_locale["en"]
            for locale in ("ko", "ja"):
                if placeholders_by_locale[locale] != baseline:
                    errors.append(
                        f"[{key}] placeholder mismatch between en {baseline} and {locale} {placeholders_by_locale[locale]}"
                    )

    referenced_keys: set[str] = set()
    key_pattern = re.compile(r'\bm\.(?:text|format)\(\s*"([^"]+)"')
    for swift_file in swift_root.rglob("*.swift"):
        content = swift_file.read_text(encoding="utf-8")
        for match in key_pattern.finditer(content):
            referenced_keys.add(match.group(1))

    missing_in_catalog = sorted(referenced_keys - set(strings.keys()))
    unused_in_code = sorted(set(strings.keys()) - referenced_keys)

    for k in missing_in_catalog:
        errors.append(f"Swift code references key '{k}' missing from Localizable.xcstrings")
    for k in unused_in_code:
        errors.append(f"Localizable.xcstrings contains unused key '{k}' not referenced in Swift code")

    if errors:
        print("Localization verification FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"OK: {len(strings)} localization keys verified across {', '.join(REQUIRED_LOCALES)} "
        f"({len(referenced_keys)} referenced in Swift sources)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
