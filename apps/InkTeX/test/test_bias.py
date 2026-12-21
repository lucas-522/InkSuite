"""Unit tests for bias.prefer."""

import math
import unittest

import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"src"))
from bias import prefer


class TestPrefer(unittest.TestCase):
    def test_switches_rare_to_common_within_penalty(self) -> None:
        self.assertEqual(prefer(0, 0, 1, 0.25, 0.5), 1)
        self.assertEqual(
            prefer(winner=0, rare=0, common=1, gap=1, penalty=2),
            1,
        )
        self.assertEqual(prefer(-2, -2, -1, 0.1, 0.5), -1)

    def test_keeps_winner_when_gap_outside_range(self) -> None:
        self.assertEqual(prefer(0, 0, 1, 0.51, 0.5), 0)
        self.assertEqual(prefer(0, 0, 1, -0.01, 0.5), 0)
        self.assertEqual(prefer(0, 0, 1, math.nextafter(0.0, -math.inf), 0.5), 0)
        self.assertEqual(prefer(0, 0, 1, math.nextafter(0.5, math.inf), 0.5), 0)

    def test_equality_boundaries(self) -> None:
        self.assertEqual(prefer(0, 0, 1, 0, 0.5), 1)
        self.assertEqual(prefer(0, 0, 1, 0.0, 0.5), 1)
        self.assertEqual(prefer(0, 0, 1, -0.0, 0.5), 1)
        self.assertEqual(prefer(0, 0, 1, 0.5, 0.5), 1)
        self.assertEqual(prefer(0, 0, 1, 3, 3), 1)

        winner = 10**20
        rare = 10**20
        common = int("1" + "0" * 20)
        result = prefer(winner, rare, common, 0.1, 0.5)
        self.assertEqual(result, winner)
        self.assertIs(result, winner)

        self.assertEqual(prefer(1, 0, 1, 0.1, 0.5), 1)

    def test_preference_disabled_when_penalty_non_positive(self) -> None:
        cases = [
            (0.0, 0.0),
            (0, 0),
            (0.0, -0.0),
            (0.1, 0.0),
            (0.0, -0.5),
            (-0.5, -0.5),
            (-0.2, -0.1),
            (0.1, -1.0),
        ]
        for gap, penalty in cases:
            with self.subTest(gap=gap, penalty=penalty):
                self.assertEqual(prefer(0, 0, 1, gap, penalty), 0)

    def test_non_finite_gap_or_penalty_returns_winner(self) -> None:
        cases = [
            (math.inf, 0.5),
            (-math.inf, 0.5),
            (math.nan, 0.5),
            (0.0, math.inf),
            (0.5, math.inf),
            (0.0, -math.inf),
            (0.0, math.nan),
            (0.5, math.nan),
            (math.inf, math.inf),
            (-math.inf, math.inf),
            (math.nan, math.nan),
            (math.nan, math.inf),
        ]
        for gap, penalty in cases:
            with self.subTest(gap=gap, penalty=penalty):
                self.assertEqual(prefer(0, 0, 1, gap, penalty), 0)

    def test_third_class_unchanged(self) -> None:
        cases = [
            (2, 0, 1, 0.0, 0.5),
            (2, 0, 1, 0.25, 0.5),
            (2, 0, 1, 0.5, 0.5),
            (2, 0, 1, 1.0, 0.5),
            (2, 0, 1, 0.0, 0.0),
            (2, 0, 1, math.nan, math.inf),
            (-3, 0, 1, 0.1, 0.5),
            (2, 0, 0, 0.1, 0.5),
        ]
        for winner, rare, common, gap, penalty in cases:
            with self.subTest(
                winner=winner,
                rare=rare,
                common=common,
                gap=gap,
                penalty=penalty,
            ):
                self.assertEqual(prefer(winner, rare, common, gap, penalty), winner)

    def test_large_finite_integers(self) -> None:
        big = 10**400
        self.assertEqual(prefer(0, 0, 1, big, big), 1)
        self.assertEqual(prefer(0, 0, 1, big + 1, big), 0)

    def test_invalid_numeric_types_raise_type_error(self) -> None:
        invalid_cases = [
            (0, 0, 1, None, 0.5),
            (0, 0, 1, 0.1, None),
            (0, 0, 1, "0.1", 0.5),
            (0, 0, 1, 0.1, "0.5"),
            (0, 0, 1, complex(0.1, 0.0), 0.5),
            (2, 0, 1, None, 0.5),
        ]
        for winner, rare, common, gap, penalty in invalid_cases:
            with self.subTest(winner=winner, gap=gap, penalty=penalty):
                with self.assertRaises(TypeError):
                    prefer(winner, rare, common, gap, penalty)


if __name__ == "__main__":
    unittest.main()
