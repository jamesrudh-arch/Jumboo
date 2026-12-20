import pathlib
import sys
import types
import unittest
from unittest.mock import patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
with patch.dict(sys.modules, {'bpy': types.ModuleType('bpy')}):
    from build_marcus_makehuman import point_segment_distance_squared as distance


class BoneSegmentDistanceTests(unittest.TestCase):
    def test_projection_within_segment(self):
        self.assertAlmostEqual(distance((0.5, 1, 0), (0, 0, 0), (1, 0, 0)), 1)

    def test_projection_beyond_end_is_clamped(self):
        # A head vertex on a leg's infinite axis is not adjacent to the leg segment.
        self.assertAlmostEqual(distance((0, 0, 2), (0, 0, 0), (0, 0, 1)), 1)
        self.assertAlmostEqual(distance((0, 0, -2), (0, 0, 0), (0, 0, 1)), 4)

    def test_zero_length_bone(self):
        self.assertAlmostEqual(distance((1, 2, 3), (0, 0, 0), (0, 0, 0)), 14)


if __name__ == '__main__':
    unittest.main()
