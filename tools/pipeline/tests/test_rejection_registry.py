import json
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from rejection_registry import assert_allowed, digest, scan


class RejectionTests(unittest.TestCase):
    def test_reintroduced_bytes_under_new_name_fail(self):
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            registry = root / 'registry.json'
            data = b'rejected model bytes'
            registry.write_text(json.dumps({'schema': 1, 'rejections': [{
                'sha256': digest(data), 'former_path': 'old.glb', 'reason': 'broken',
                'date': '2026-11-27', 'replacement': 'none', 'verification': 'rejected'}]}))
            assets = root / 'assets'
            assets.mkdir()
            (assets / 'renamed.glb').write_bytes(data)
            self.assertEqual(len(scan([assets], registry)), 1)
            with self.assertRaises(ValueError):
                assert_allowed(data, 'download', registry)
            (assets / 'renamed.glb').write_bytes(b'other data')
            self.assertEqual(scan([assets], registry), [])

    def test_missing_or_invalid_registry_fails_closed(self):
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            with self.assertRaises(OSError):
                scan([root], root / 'missing.json')
            bad = root / 'bad.json'
            bad.write_text('{"schema": 1, "rejections": [{"sha256": "bad"}]}')
            with self.assertRaises(ValueError):
                scan([root], bad)


if __name__ == '__main__':
    unittest.main()
