#!/usr/bin/env python3
"""Protect the verified retarget source against accidental replacement."""
import hashlib
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[3]


class SourceTests(unittest.TestCase):
    def test_ual1_source_identity_and_shape(self):
        data = (ROOT / 'assets_source/cc0/quaternius_ual/UAL1_Standard.glb').read_bytes()
        self.assertEqual(hashlib.sha256(data).hexdigest(),
                         '69591853d817488edaa8fd9bf8fc1d821eaeaf789f8627b3cd23b41c4ed67997')
        self.assertEqual(data[:4], b'glTF')
        length, kind = struct.unpack_from('<II', data, 12)
        self.assertEqual(kind, 0x4e4f534a)
        doc = json.loads(data[20:20 + length])
        names = {n.get('name', '') for n in doc['nodes']}
        self.assertIn('upperarm_l', names)
        self.assertEqual(len(doc.get('animations', [])), 43)


if __name__ == '__main__':
    unittest.main()
