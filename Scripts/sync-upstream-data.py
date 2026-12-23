#!/usr/bin/env python3
"""Download overlay and EE2 data, convert JS files to JSON, and write Swift indexes."""

from __future__ import annotations

import json
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Resources" / "UpstreamData"

OVERLAY_REPO = "POE2-VibeTools/poe2-currency-overlay"
OVERLAY_COMMIT = "20ea30ad1205f489a382ac2a879f2a8dd3ae6d9b"
OVERLAY_VERSION = "3.0.7"

EE2_REPO = "Kvan7/Exiled-Exchange-2"
EE2_COMMIT = "a025aebee21c7cda8076186806df482bba791204"

OVERLAY_RAW = f"https://raw.githubusercontent.com/{OVERLAY_REPO}/{OVERLAY_COMMIT}"
EE2_RAW = f"https://raw.githubusercontent.com/{EE2_REPO}/{EE2_COMMIT}"

OVERLAY_JSON = {
    "cx-catalog.json": "cx-catalog.json",
    "cx-map.json": "cx-map.json",
    "renderer/item/mod-ranges.json": "mod-ranges.json",
    "renderer/item/desecration-pool.json": "desecration-pool.json",
}

OVERLAY_JS = {
    "renderer/item/bonded-rune-ids.js": "bonded-rune-ids.json",
    "renderer/regex/pools-data.js": "pools-data.json",
    "renderer/regex/trade-map.js": "trade-map.json",
}

EE2_LANGS = ("en", "cmn-Hant")
EE2_LANG_FILES = ("items.ndjson", "stats.ndjson", "client_strings.js", "app_i18n.json")


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "POE2NativeOverlay-data-sync/0.3"})
    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 200:
            raise RuntimeError(f"HTTP {response.status} for {url}")
        return response.read()


def write_bytes(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def convert_js(source: Path, dest: Path) -> None:
    script = r"""
const fs = require('fs');
const vm = require('vm');
const source = fs.readFileSync(process.argv[1], 'utf8');
const context = { window: {}, module: { exports: {} }, exports: {} };
vm.createContext(context);
const transformed = source
  .replace(/export\s+default\s+/, 'module.exports = ')
  .replace(/^\s*export\s+\{[^}]*\}\s*;?\s*$/gm, '');
vm.runInContext(transformed, context, { timeout: 5000 });
let value = context.module.exports;
if (!value || (typeof value === 'object' && !Array.isArray(value) && Object.keys(value).length === 0)) {
  const keys = Object.keys(context.window);
  if (keys.length === 1) value = context.window[keys[0]];
  else if (keys.length > 1) value = context.window;
}
if (value === undefined) {
  console.error('JS conversion produced no value');
  process.exit(2);
}
fs.writeFileSync(process.argv[2], JSON.stringify(value));
"""
    subprocess.run(
        ["node", "-e", script, str(source), str(dest)],
        check=True,
    )
    json.loads(dest.read_text(encoding="utf-8"))


def restore_client_string_regexes(source: Path, dest: Path) -> None:
    """JSON conversion drops RegExp values. Keep the original pattern for the Swift parser."""
    import re

    text = source.read_text(encoding="utf-8")
    extracted = {}
    for match in re.finditer(r"^\s*([A-Z0-9_]+):\s*/(.+)/([a-z]*)\s*,?\s*$", text, re.M):
        extracted[match.group(1)] = {"$regex": match.group(2), "$flags": match.group(3)}
    data = json.loads(dest.read_text(encoding="utf-8"))
    missing = [key for key, value in data.items() if value == {} and key not in extracted]
    if missing:
        raise RuntimeError(f"client string regexes missing for {dest}: {missing}")
    data.update(extracted)
    dest.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def ndjson_lines(path: Path) -> list[tuple[int, dict]]:
    rows = []
    with path.open(encoding="utf-8") as handle:
        for index, line in enumerate(handle):
            text = line.strip()
            if not text:
                continue
            rows.append((index, json.loads(text)))
    return rows


def write_index(path: Path, mapping: dict[str, int]) -> None:
    path.write_text(json.dumps(mapping, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


def build_indexes(lang_dir: Path) -> dict[str, int]:
    items = ndjson_lines(lang_dir / "items.ndjson")
    stats = ndjson_lines(lang_dir / "stats.ndjson")
    by_name: dict[str, int] = {}
    by_ref: dict[str, int] = {}
    for line, record in items:
        name_key = f"{record.get('namespace')}::{record.get('name')}"
        ref_key = f"{record.get('namespace')}::{record.get('refName')}"
        by_name.setdefault(name_key, line)
        by_ref.setdefault(ref_key, line)
    stats_ref: dict[str, int] = {}
    stats_matcher: dict[str, int] = {}
    for line, record in stats:
        ref = record.get("ref")
        if isinstance(ref, str):
            stats_ref.setdefault(ref, line)
        for matcher in record.get("matchers") or []:
            for field in ("string", "advanced"):
                value = matcher.get(field)
                if isinstance(value, str) and value:
                    stats_matcher.setdefault(value, line)
    write_index(lang_dir / "items-name.index.json", by_name)
    write_index(lang_dir / "items-ref.index.json", by_ref)
    write_index(lang_dir / "stats-ref.index.json", stats_ref)
    write_index(lang_dir / "stats-matcher.index.json", stats_matcher)
    return {
        "items": len(items),
        "stats": len(stats),
        "itemNames": len(by_name),
        "itemRefs": len(by_ref),
        "statRefs": len(stats_ref),
        "statMatchers": len(stats_matcher),
    }


def main() -> int:
    if OUT.exists():
        for child in OUT.rglob("*"):
            if child.is_file():
                child.unlink()
    overlay_dir = OUT / "overlay"
    ee2_dir = OUT / "ee2"
    overlay_dir.mkdir(parents=True, exist_ok=True)
    ee2_dir.mkdir(parents=True, exist_ok=True)

    for remote, local in OVERLAY_JSON.items():
        write_bytes(overlay_dir / local, fetch(f"{OVERLAY_RAW}/{remote}"))
        json.loads((overlay_dir / local).read_text(encoding="utf-8"))

    js_tmp = OUT / ".js-tmp"
    js_tmp.mkdir(parents=True, exist_ok=True)
    for remote, local in OVERLAY_JS.items():
        source = js_tmp / Path(remote).name
        write_bytes(source, fetch(f"{OVERLAY_RAW}/{remote}"))
        convert_js(source, overlay_dir / local)

    write_bytes(ee2_dir / "LICENSE", fetch(f"{OVERLAY_RAW}/renderer/vendor/ee2/LICENSE"))
    write_bytes(ee2_dir / "item-drop.json", fetch(f"{EE2_RAW}/renderer/public/data/item-drop.json"))
    json.loads((ee2_dir / "item-drop.json").read_text(encoding="utf-8"))

    lang_stats = {}
    for lang in EE2_LANGS:
        lang_dir = ee2_dir / lang
        lang_dir.mkdir(parents=True, exist_ok=True)
        for name in EE2_LANG_FILES:
            write_bytes(lang_dir / name, fetch(f"{EE2_RAW}/renderer/public/data/{lang}/{name}"))
        convert_js(lang_dir / "client_strings.js", lang_dir / "client_strings.json")
        restore_client_string_regexes(lang_dir / "client_strings.js", lang_dir / "client_strings.json")
        (lang_dir / "client_strings.js").unlink()
        json.loads((lang_dir / "app_i18n.json").read_text(encoding="utf-8"))
        lang_stats[lang] = build_indexes(lang_dir)

    for leftover in js_tmp.glob("*"):
        leftover.unlink()
    js_tmp.rmdir()

    manifest = {
        "overlay": {
            "repo": OVERLAY_REPO,
            "commit": OVERLAY_COMMIT,
            "version": OVERLAY_VERSION,
        },
        "ee2": {
            "repo": EE2_REPO,
            "commit": EE2_COMMIT,
            "languages": list(EE2_LANGS),
            "indexFormat": "json-line-number",
            "indexReason": "EE2 *.index.bin stores FNV-1a hashes and UTF-16 offsets into a JavaScript string. Phase 3 will parse in Swift, so the sync step writes line-number JSON indexes and keeps the original ndjson.",
        },
        "counts": lang_stats,
    }
    (OUT / "UPSTREAM.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
