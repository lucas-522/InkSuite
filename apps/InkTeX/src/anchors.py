from __future__ import annotations

from collections.abc import Sequence
import math
from typing import NamedTuple

_MIN_WIDTH_RATIO = 0.25
_MAX_WIDTH_RATIO = 1.8
_MAX_HEIGHT_RATIO = 0.28
_MIN_CENTER_DIST_RATIO = 0.12
_MAX_CENTER_DIST_RATIO = 0.65
_MIN_OVERLAP_RATIO = 0.65
_REL_TOL = 1e-9


class _Stroke(NamedTuple):
    index: int
    left: float
    top: float
    right: float
    bottom: float
    width: float
    cx: float
    cy: float


def _to_finite_float(value: object, name: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{name} must be a finite real number")
    try:
        num = float(value)
    except OverflowError as exc:
        raise ValueError(f"{name} must be a finite real number") from exc
    if not math.isfinite(num):
        raise ValueError(f"{name} must be a finite real number")
    return num


def _parse_box(box: object, index: int) -> tuple[float, float, float, float]:
    if isinstance(box, (str, bytes, bytearray)) or not isinstance(box, Sequence):
        raise ValueError(f"boxes[{index}] must be a 4-element bounding box")
    if len(box) != 4:
        raise ValueError(f"boxes[{index}] must have exactly 4 coordinates")
    left = _to_finite_float(box[0], f"boxes[{index}][0]")
    top = _to_finite_float(box[1], f"boxes[{index}][1]")
    right = _to_finite_float(box[2], f"boxes[{index}][2]")
    bottom = _to_finite_float(box[3], f"boxes[{index}][3]")
    if left > right or top > bottom:
        raise ValueError(f"boxes[{index}] must not be inverted")
    return left, top, right, bottom


def equals_pairs(
    boxes: Sequence[Sequence[float]],
    unit: float,
) -> list[tuple[int, int]]:
    """Find candidate equals-sign horizontal stroke pairs.

    Args:
        boxes: Sequence of bounding boxes (left, top, right, bottom) in natural
            order, with finite non-inverted coordinates.
        unit: Positive typical character height.

    Returns:
        List of (upper_index, lower_index) pairs sorted by upper stroke top y
        ascending, using each stroke at most once.
    """
    unit_f = _to_finite_float(unit, "unit")
    if unit_f <= 0.0:
        raise ValueError("unit must be positive")

    if isinstance(boxes, (str, bytes, bytearray)) or not isinstance(boxes, Sequence):
        raise ValueError("boxes must be a sequence of bounding boxes")

    tol = _REL_TOL * unit_f
    min_width = _MIN_WIDTH_RATIO * unit_f - tol
    max_width = _MAX_WIDTH_RATIO * unit_f + tol
    min_dy = _MIN_CENTER_DIST_RATIO * unit_f - tol
    max_dy = _MAX_CENTER_DIST_RATIO * unit_f + tol

    horizontals: list[_Stroke] = []
    meta_by_index: dict[int, tuple[float, float, float]] = {}

    for idx, raw_box in enumerate(boxes):
        left, top, right, bottom = _parse_box(raw_box, idx)
        width = right - left
        height = bottom - top
        if not (math.isfinite(width) and math.isfinite(height)):
            continue
        if not (min_width <= width <= max_width):
            continue
        if height > _MAX_HEIGHT_RATIO * width + tol:
            continue
        cx = left + 0.5 * width
        cy = top + 0.5 * height
        horizontals.append(_Stroke(idx, left, top, right, bottom, width, cx, cy))
        meta_by_index[idx] = (top, cy, left)

    if len(horizontals) < 2:
        return []

    horizontals.sort(key=lambda s: (s.cy, s.top, s.left, s.index))

    candidates: list[
        tuple[float, float, float, float, float, float, float, int, int]
    ] = []

    count = len(horizontals)
    for i in range(count):
        upper = horizontals[i]
        for j in range(i + 1, count):
            lower = horizontals[j]
            dy = lower.cy - upper.cy
            if dy > max_dy:
                break
            if dy < min_dy:
                continue
            overlap = min(upper.right, lower.right) - max(upper.left, lower.left)
            max_w = max(upper.width, lower.width)
            if overlap < _MIN_OVERLAP_RATIO * max_w - tol:
                continue
            dx = abs(upper.cx - lower.cx)
            norm_dx = dx / unit_f
            norm_dy = dy / unit_f
            score = norm_dx + norm_dy
            candidates.append(
                (
                    score,
                    norm_dx,
                    norm_dy,
                    upper.top,
                    upper.left,
                    lower.top,
                    lower.left,
                    upper.index,
                    lower.index,
                )
            )

    candidates.sort()

    used: set[int] = set()
    pairs: list[tuple[int, int]] = []
    for candidate in candidates:
        upper_idx = candidate[7]
        lower_idx = candidate[8]
        if upper_idx in used or lower_idx in used:
            continue
        used.add(upper_idx)
        used.add(lower_idx)
        pairs.append((upper_idx, lower_idx))

    pairs.sort(key=lambda pair: (*meta_by_index[pair[0]], pair[0], pair[1]))
    return pairs
