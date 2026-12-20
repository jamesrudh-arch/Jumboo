#!/usr/bin/env python3
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from toolchain_preflight import version_matches


class ExactVersionTests(unittest.TestCase):
    def test_accepts_exact_version_only(self):
        for reported in ('4.7.2', '4.7.2.stable.official', '4.7.2.stable.custom_build'):
            self.assertTrue(version_matches(reported, '4.7.2'), reported)
        for reported in ('4.7.stable.custom_build', '4.7.20.stable', '4.7.1.stable', '', '4.8.2', '4.7.2.dev', '4.7.2.rc1', '4.7.2-beta'):
            self.assertFalse(version_matches(reported, '4.7.2'), reported)


if __name__ == '__main__':
    unittest.main()
