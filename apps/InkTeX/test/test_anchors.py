from __future__ import annotations

import unittest

from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"src"))
from anchors import equals_pairs


class TestEqualsPairs(unittest.TestCase):
    def test_empty_and_single(self) -> None:
        self.assertEqual(equals_pairs([], 10.0), [])
        self.assertEqual(equals_pairs((), 10.0), [])
        self.assertEqual(equals_pairs([(0, 0, 8, 1)], 10.0), [])

    def test_normal_single_and_multiple_pairs(self) -> None:
        boxes = [
            (10, 20, 18, 21),
            (10, 23, 18, 24),
            (30, 18, 32, 28),
            (40, 50, 48, 51),
            (41, 54, 49, 55),
            (60, 50, 62, 52),
        ]
        self.assertEqual(equals_pairs(boxes, 10.0), [(0, 1), (3, 4)])

    def test_negative_coordinates_and_scale_invariance(self) -> None:
        base = [
            (-20.0, -10.0, -12.0, -9.0),
            (-20.0, -7.0, -12.0, -6.0),
        ]
        self.assertEqual(equals_pairs(base, 10.0), [(0, 1)])
        for factor in (0.01, 100.0):
            scaled = [tuple(v * factor for v in b) for b in base]
            self.assertEqual(equals_pairs(scaled, 10.0 * factor), [(0, 1)])

    def test_reversed_stroke_and_pair_order(self) -> None:
        single_reversed = [
            (10, 24, 18, 25),
            (10, 20, 18, 21),
        ]
        self.assertEqual(equals_pairs(single_reversed, 10.0), [(1, 0)])

        multi_reversed = [
            (0, 44, 8, 45),
            (0, 40, 8, 41),
            (0, 14, 8, 15),
            (0, 10, 8, 11),
        ]
        self.assertEqual(equals_pairs(multi_reversed, 10.0), [(3, 2), (1, 0)])

    def test_cross_line_and_intervening_strokes(self) -> None:
        cross_line = [
            (0, 0, 8, 1),
            (0, 12, 8, 13),
        ]
        self.assertEqual(equals_pairs(cross_line, 10.0), [])

        multiline = [
            (0, 0, 8, 1),
            (20, 0, 22, 10),
            (0, 20, 8, 21),
            (0, 43, 8, 44),
            (0, 3, 8, 4),
            (0, 40, 8, 41),
        ]
        self.assertEqual(equals_pairs(multiline, 10.0), [(0, 4), (5, 3)])

    def test_fraction_line_not_matched(self) -> None:
        too_wide_fraction = [
            (0, 0, 8, 1),
            (0, 3, 25, 4),
        ]
        self.assertEqual(equals_pairs(too_wide_fraction, 10.0), [])

        within_width_but_low_overlap_ratio = [
            (4, 0, 12, 1),
            (0, 3, 16, 4),
        ]
        self.assertEqual(equals_pairs(within_width_but_low_overlap_ratio, 10.0), [])

        equals_above_fraction = [
            (0, 0, 8, 1),
            (0, 3, 8, 4),
            (0, 6, 25, 7),
        ]
        self.assertEqual(equals_pairs(equals_above_fraction, 10.0), [(0, 1)])

    def test_greedy_nearest_neighbor_and_no_reuse(self) -> None:
        closer_top = [
            (0, 0, 8, 1),
            (0, 2, 8, 3),
            (0, 6, 8, 7),
        ]
        self.assertEqual(equals_pairs(closer_top, 10.0), [(0, 1)])

        closer_bottom = [
            (0, 0, 8, 1),
            (0, 4, 8, 5),
            (0, 6, 8, 7),
        ]
        self.assertEqual(equals_pairs(closer_bottom, 10.0), [(1, 2)])

        aligned_beats_shifted = [
            (10, 0, 20, 1),
            (13, 2, 23, 3),
            (10, 3, 20, 4),
        ]
        self.assertEqual(equals_pairs(aligned_beats_shifted, 10.0), [(0, 2)])

        four_bars = [
            (0, 0, 8, 1),
            (0, 2, 8, 3),
            (0, 6, 8, 7),
            (0, 8, 8, 9),
        ]
        self.assertEqual(equals_pairs(four_bars, 10.0), [(0, 1), (2, 3)])

    def test_deterministic_tie_breaking_across_permutations(self) -> None:
        b0 = (0, 0, 8, 1)
        b1 = (0, 3, 8, 4)
        b2 = (0, 6, 8, 7)
        for perm in ([b0, b1, b2], [b2, b1, b0], [b1, b2, b0]):
            result = equals_pairs(perm, 10.0)
            self.assertEqual(len(result), 1)
            u, d = result[0]
            self.assertEqual((perm[u], perm[d]), (b0, b1))

    def test_exact_boundaries(self) -> None:
        unit = 10.0
        self.assertEqual(equals_pairs([(0, 0, 2.5, 0.5), (0, 2, 2.5, 2.5)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 2.49, 0.5), (0, 2, 2.49, 2.5)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 18.0, 1.0), (0, 3, 18.0, 4.0)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 18.01, 1.0), (0, 3, 18.01, 4.0)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 10, 0), (0, 3, 10, 3)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 10, 2.8), (0, 4, 10, 6.8)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 10, 2.81), (0, 4, 10, 6.81)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 10, 0.4), (0, 1.2, 10, 1.6)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 10, 0.4), (0, 1.19, 10, 1.59)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 10, 1.0), (0, 6.5, 10, 7.5)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 10, 1.0), (0, 6.51, 10, 7.51)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 10, 1), (3.5, 3, 13.5, 4)], unit), [(0, 1)])
        self.assertEqual(equals_pairs([(0, 0, 10, 1), (3.51, 3, 13.51, 4)], unit), [])

        self.assertEqual(equals_pairs([(0, 0, 10, 1), (2, 0, 12, 1)], unit), [])

        float_edge = [
            (10.0, 10.0, 11.8, 10.1),
            (10.0, 10.12, 11.8, 10.22),
        ]
        self.assertEqual(equals_pairs(float_edge, 1.0), [(0, 1)])

    def test_invalid_unit_raises(self) -> None:
        for bad_unit in (0, -1, -0.0, float("nan"), float("inf"), float("-inf"), True, False, "10", None):
            with self.subTest(unit=bad_unit):
                with self.assertRaises(ValueError):
                    equals_pairs([], bad_unit)  # type: ignore[arg-type]

    def test_invalid_boxes_raises(self) -> None:
        for bad_boxes in (None, 123, "1234", b"1234", {}):
            with self.subTest(boxes=bad_boxes):
                with self.assertRaises(ValueError):
                    equals_pairs(bad_boxes, 10.0)  # type: ignore[arg-type]

        invalid_elements = [
            None,
            (0, 0, 10),
            (0, 0, 10, 1, 2),
            "1234",
            (10, 0, 5, 1),
            (0, 5, 10, 1),
            (float("nan"), 0, 10, 1),
            (0, float("inf"), 10, 1),
            (0, 0, float("-inf"), 1),
            (False, 0, 10, 1),
            ("0", 0, 10, 1),
            (0, None, 10, 1),
        ]
        for bad_elem in invalid_elements:
            with self.subTest(elem=bad_elem):
                with self.assertRaises(ValueError):
                    equals_pairs([(0, 0, 8, 1), (0, 3, 8, 4), bad_elem], 10.0)  # type: ignore[list-item]


if __name__ == "__main__":
    unittest.main()
