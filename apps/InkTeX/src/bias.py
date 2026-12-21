"""Minimal tie-breaking preference helper for candidate indices."""

from math import isfinite

__all__ = ["prefer"]


def _is_finite(value: float) -> bool:
    if isinstance(value, int) and not isinstance(value, bool):
        return True
    return isfinite(value)


def prefer(
    winner: int,
    rare: int,
    common: int,
    gap: float,
    penalty: float,
) -> int:
    """Return ``common`` when ``winner`` is ``rare`` within a positive finite penalty."""
    gap_finite = _is_finite(gap)
    penalty_finite = _is_finite(penalty)
    if (
        winner == rare
        and rare != common
        and gap_finite
        and penalty_finite
        and penalty > 0
        and 0 <= gap <= penalty
    ):
        return common
    return winner
