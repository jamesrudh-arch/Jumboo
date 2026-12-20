#!/usr/bin/env python3
"""Snapshot tracked game/source assets; static references are hints, not dependency proof."""
import csv
import hashlib
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'production' / 'ASSET_RESET_INVENTORY.csv'


def tracked(*paths):
    return subprocess.check_output(['git', 'ls-files', '-z', '--', *paths], cwd=ROOT).decode().split('\0')[:-1]


def main():
    paths = tracked('game/assets', 'assets_source')
    refs = {}
    # Text search cannot resolve computed paths, embedded resources or engine dependencies.
    text_paths = [p for p in tracked('game', 'tools') if p.endswith(('.gd', '.tscn', '.tres', '.gltf', '.py', '.sh', '.json'))]
    text = []
    for p in text_paths:
        try:
            text.append((p, (ROOT / p).read_text(encoding='utf-8')))
        except (OSError, UnicodeError):
            continue
    for p in paths:
        asset = ROOT / p
        if not asset.is_file():
            continue
        h = hashlib.sha256()
        with asset.open('rb') as f:
            for block in iter(lambda: f.read(1024 * 1024), b''):
                h.update(block)
        # Res path and full filename are conservative hints; no absence implies unused.
        res = 'res://' + p.removeprefix('game/') if p.startswith('game/') else p
        matches = [name for name, content in text if name != p and (res in content or asset.name in content)]
        sidecar = ROOT / (p + '.import')
        refs[p] = [p, h.hexdigest(), asset.suffix.lower(), asset.stat().st_size,
                   'source' if p.startswith('assets_source/') or p.endswith('.blend') else 'unresolved',
                   str(sidecar.relative_to(ROOT)) if sidecar.is_file() else '',
                   '|'.join(matches), 'UNRESOLVED']
    with OUT.open('w', newline='', encoding='utf-8') as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(['path','sha256','type','bytes','source_or_generated','import_sidecar','text_reference_hints','review_status'])
        w.writerows(refs.values())
    print(f'INVENTORY wrote {len(refs)} files; static reference hints are incomplete; all review statuses unresolved')


if __name__ == '__main__':
    main()
