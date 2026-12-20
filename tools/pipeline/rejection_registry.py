#!/usr/bin/env python3
"""Fail closed on exact SHA-256 matches with permanently rejected asset bytes.

Exact hashes do not detect modified derivatives or visual/source matches; manual review
is still required. The scanner deliberately includes ignored files in active asset trees.
"""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / 'production' / 'ASSET_REJECTIONS.json'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def rejected_hashes(registry=REGISTRY):
    doc = json.loads(Path(registry).read_text(encoding='utf-8'))
    if doc.get('schema') != 1 or not isinstance(doc.get('rejections'), list):
        raise ValueError('invalid rejection registry')
    result = {}
    for entry in doc['rejections']:
        h = entry.get('sha256', '')
        if len(h) != 64 or any(c not in '0123456789abcdef' for c in h):
            raise ValueError('invalid rejection SHA-256')
        for field in ('former_path', 'reason', 'date', 'replacement', 'verification'):
            if not isinstance(entry.get(field), str) or not entry[field]:
                raise ValueError('missing rejection field: ' + field)
        result[h] = entry
    return result


def assert_allowed(data, label, registry=REGISTRY):
    entry = rejected_hashes(registry).get(digest(data))
    if entry:
        raise ValueError(f"rejected asset {label}: {entry['former_path']} ({entry['reason']})")


def scan(paths, registry=REGISTRY):
    rejected = rejected_hashes(registry)
    errors = []
    for root in paths:
        root = Path(root)
        if not root.is_dir():
            raise ValueError(f'asset root missing: {root}')
        for path in sorted(root.rglob('*')):
            if path.is_file() and not path.is_symlink():
                h = hashlib.sha256()
                with path.open('rb') as f:
                    for block in iter(lambda: f.read(1024 * 1024), b''):
                        h.update(block)
                if h.hexdigest() in rejected:
                    errors.append(str(path))
    return errors


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--registry', type=Path, default=REGISTRY)
    p.add_argument('paths', nargs='*', type=Path, default=[ROOT / 'game/assets', ROOT / 'assets_source'])
    args = p.parse_args()
    try:
        errors = scan(args.paths, args.registry)
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print('REJECTIONS FAIL:', exc)
        return 1
    if errors:
        for path in errors:
            print('REJECTIONS FAIL:', path)
        return 1
    print('REJECTIONS PASS: no exact rejected hashes in scanned asset trees; visual/source identity not checked')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
