#!/usr/bin/env python3
"""Builds InvestiQ/Resources/<lang>.lproj/Localizable.strings from Localization/*.json.

Source format: {"key": {"en": "...", "ru": "...", "cs": "..."}, ...}. All three languages are
mandatory (docs/UI_UX.md, spec §28). Arguments are pre-formatted strings: use %@ or %1$@, %2$@.

Plain .strings files, not a String Catalog (.xcstrings): Xcode re-serialises a catalog in its own
format whenever it builds the target, even with string extraction off, so the generated file showed up
as a local change after every build and blocked `git pull`. Xcode never rewrites .strings files, and at
run time the result is the same (Xcode compiles a catalog into these files).
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Localization"
RESOURCES = ROOT / "InvestiQ" / "Resources"
LANGUAGES = ["en", "ru", "cs"]
HEADER = "/* Generated from Localization/*.json by scripts/build_strings.py. Do not edit by hand. */\n"


def load_sources():
    merged = {}
    for path in sorted(SOURCES.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        for key, values in data.items():
            if key in merged:
                sys.exit(f"duplicate key {key} in {path.name}")
            merged[key] = values
    return merged


def escape(text):
    """Escapes a value for the .strings format (quotes, backslashes, control characters)."""
    return (text.replace("\\", "\\\\").replace('"', '\\"')
            .replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r"))


def output_path(language):
    return RESOURCES / f"{language}.lproj" / "Localizable.strings"


def render(entries, language):
    lines = [HEADER]
    for key in sorted(entries):
        lines.append(f'"{escape(key)}" = "{escape(entries[key][language])}";\n')
    return "".join(lines)


def main():
    entries = load_sources()
    for key, values in entries.items():
        missing = [lang for lang in LANGUAGES if not values.get(lang)]
        if missing:
            sys.exit(f"key {key} misses translations: {missing}")
    for language in LANGUAGES:
        path = output_path(language)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(render(entries, language), encoding="utf-8")
    print(f"wrote {len(entries)} keys × {len(LANGUAGES)} languages to InvestiQ/Resources/<lang>.lproj/Localizable.strings")


if __name__ == "__main__":
    main()
