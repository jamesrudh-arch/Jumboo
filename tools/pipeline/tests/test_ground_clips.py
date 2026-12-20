#!/usr/bin/env python3
import pathlib
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from ground_clips import group_corrections


class GroundGroupingTests(unittest.TestCase):
    def test_missing_tracks_are_not_treated_as_shared_accessors(self):
        planned = [('missing1', 'a', {}, .2), ('missing2', 'b', {}, .3),
                   ('shared1', 'c', {}, .1), ('shared2', 'd', {}, .4)]
        tracks = {'a': None, 'b': None, 'c': (1, 42, 5), 'd': (1, 42, 5)}
        with patch('ground_clips.hips_track', side_effect=lambda doc, anim: tracks[anim]):
            grouped, missing, count = group_corrections({}, planned)
        self.assertEqual(missing, ['missing1', 'missing2'])
        self.assertEqual([x[0] for x in grouped], ['shared2'])
        self.assertEqual(count, 1)


if __name__ == '__main__':
    unittest.main()
