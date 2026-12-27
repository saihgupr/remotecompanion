#!/usr/bin/env python3
"""Validate docs/addons.json and sync the add-ons table in README.md."""

from __future__ import annotations

import argparse
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "docs" / "addons.json"
README = ROOT / "README.md"
START = "<!-- ADDONS:START -->"
END = "<!-- ADDONS:END -->"
REQUIRED_FIELDS = (
    "id",
    "name",
    "app",
    "category",
    "author",
    "source",
    "repo",
    "summary",
    "features",
)
VALID_SOURCES = {"official", "community"}


def validate(data: dict) -> list[dict]:
    if data.get("version") != 1:
        raise ValueError("docs/addons.json: version must be 1")
    categories = data.get("categories")
    if not isinstance(categories, list) or not categories:
        raise ValueError("docs/addons.json: categories must be a non-empty list")
    addons = data.get("addons")
    if not isinstance(addons, list) or not addons:
        raise ValueError("docs/addons.json: addons must be a non-empty list")

    seen_ids: set[str] = set()
    for i, addon in enumerate(addons):
        for field in REQUIRED_FIELDS:
            if not addon.get(field):
                raise ValueError(f"docs/addons.json: addons[{i}] missing {field!r}")
        aid = addon["id"]
        if aid in seen_ids:
            raise ValueError(f"docs/addons.json: duplicate id {aid!r}")
        seen_ids.add(aid)
        if addon["category"] not in categories:
            raise ValueError(
                f"docs/addons.json: {aid!r} has unknown category {addon['category']!r}"
            )
        if addon["source"] not in VALID_SOURCES:
            raise ValueError(
                f"docs/addons.json: {aid!r} source must be one of {sorted(VALID_SOURCES)}"
            )
        if not str(addon["repo"]).startswith("https://"):
            raise ValueError(f"docs/addons.json: {aid!r} repo must be an https URL")
        if not isinstance(addon["features"], list) or not addon["features"]:
            raise ValueError(f"docs/addons.json: {aid!r} features must be non-empty")
    return addons


def render_table(addons: list[dict]) -> str:
    lines = [
        "| Category | App | Add-on | What it adds |",
        "| :--- | :--- | :--- | :--- |",
    ]
    for addon in addons:
        desc = addon.get("readmeSummary") or addon["summary"]
        lines.append(
            f"| {addon['category']} | {addon['app']} | [{addon['name']}]({addon['repo']}) | {desc} |"
        )
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Validate and verify README.md is up to date without writing",
    )
    args = parser.parse_args()

    data = json.loads(CATALOG.read_text(encoding="utf-8"))
    addons = validate(data)
    table = render_table(addons)

    readme_text = README.read_text(encoding="utf-8")
    if START not in readme_text or END not in readme_text:
        raise ValueError(f"README.md missing {START} / {END} markers")

    before, rest = readme_text.split(START, 1)
    _, after = rest.split(END, 1)
    updated = f"{before}{START}\n{table}\n{END}{after}"

    if args.check:
        if updated != readme_text:
            print("README.md add-ons table is out of date. Run python3 tools/sync-addons-readme.py", file=sys.stderr)
            return 1
        print(f"OK: {len(addons)} add-ons validated and README.md is in sync")
        return 0

    README.write_text(updated, encoding="utf-8")
    print(f"Updated README.md with {len(addons)} add-ons from docs/addons.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
