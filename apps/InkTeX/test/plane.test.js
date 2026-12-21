'use strict';

const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const { worldPoint, zoomAt, panBy } = require('../src/ui/plane.js');

function assertClose(actual, expected, epsilon = 1e-12) {
  assert.ok(
    Math.abs(actual - expected) <= epsilon,
    `expected ${actual} to be within ${epsilon} of ${expected}`
  );
}

describe('worldPoint', () => {
  it('converts screen coordinates to world coordinates for identity and scaled views', () => {
    assert.deepStrictEqual(worldPoint({ x: 0, y: 0, k: 1 }, [12, -34]), [12, -34]);
    assert.deepStrictEqual(worldPoint({ x: 100, y: -50, k: 2 }, [140, -10]), [20, 20]);
    assert.deepStrictEqual(worldPoint({ x: 10, y: 20, k: 0.5 }, [15, 10]), [10, -20]);
  });

  it('normalizes negative zero and does not mutate inputs', () => {
    const view = Object.freeze({ x: -0, y: 0, k: 1 });
    const point = Object.freeze([-0, -0]);
    const result = worldPoint(view, point);

    assert.deepStrictEqual(result, [0, 0]);
    assert.ok(Object.is(result[0], 0));
    assert.ok(Object.is(result[1], 0));
    assert.notStrictEqual(result, point);
  });

  it('accepts arbitrary positive finite k outside zoom clamp bounds', () => {
    assert.deepStrictEqual(worldPoint({ x: 0, y: 0, k: 0.05 }, [5, -10]), [100, -200]);
    assert.deepStrictEqual(worldPoint({ x: 20, y: 40, k: 10 }, [120, 140]), [10, 10]);
  });
});

describe('zoomAt', () => {
  it('preserves the world coordinate under the screen focal point when zooming in and out', () => {
    const initial = Object.freeze({ x: 20, y: -30, k: 2 });
    const focus = Object.freeze([120, 70]);
    const before = worldPoint(initial, focus);

    const zoomedIn = zoomAt(initial, focus, 2);
    assert.deepStrictEqual(zoomedIn, { x: -80, y: -130, k: 4 });
    assert.deepStrictEqual(worldPoint(zoomedIn, focus), before);
    assert.notStrictEqual(zoomedIn, initial);

    const zoomedBack = zoomAt(zoomedIn, focus, 0.5);
    assert.deepStrictEqual(zoomedBack, { x: 20, y: -30, k: 2 });
    assert.deepStrictEqual(worldPoint(zoomedBack, focus), before);
  });

  it('keeps anchor invariant across non-power-of-two zoom sequences', () => {
    let view = { x: -123.45, y: 678.9, k: 1.3 };
    const focus = [333.5, -127.25];
    const anchor = worldPoint(view, focus);

    for (const factor of [1.7, 0.6, 2.3, 0.35, 1.15]) {
      view = zoomAt(view, focus, factor);
      const current = worldPoint(view, focus);
      assertClose(current[0], anchor[0]);
      assertClose(current[1], anchor[1]);
    }
  });

  it('clamps zoom scale at upper bound 8 while preserving anchor', () => {
    const view = Object.freeze({ x: 10, y: 20, k: 4 });
    const focus = Object.freeze([50, 60]);
    const anchor = worldPoint(view, focus);

    const clamped = zoomAt(view, focus, 3);
    assert.deepStrictEqual(clamped, { x: -30, y: -20, k: 8 });
    assert.deepStrictEqual(worldPoint(clamped, focus), anchor);

    const alreadyMax = zoomAt(clamped, focus, 2);
    assert.deepStrictEqual(alreadyMax, clamped);
    assert.notStrictEqual(alreadyMax, clamped);
  });

  it('clamps zoom scale at lower bound 0.1 while preserving anchor', () => {
    const view = Object.freeze({ x: 10, y: 20, k: 0.2 });
    const focus = Object.freeze([30, 40]);
    const anchor = worldPoint(view, focus);

    const clamped = zoomAt(view, focus, 0.25);
    assert.strictEqual(clamped.k, 0.1);
    assertClose(clamped.x, 20);
    assertClose(clamped.y, 30);
    const after = worldPoint(clamped, focus);
    assertClose(after[0], anchor[0]);
    assertClose(after[1], anchor[1]);

    const alreadyMin = zoomAt(clamped, focus, 0.5);
    assert.deepStrictEqual(alreadyMin, clamped);
    assert.notStrictEqual(alreadyMin, clamped);
  });

  it('handles extreme positive factors and out-of-range initial k gracefully', () => {
    const view = { x: 10, y: 20, k: 2 };
    const focus = [50, 60];

    const overflowZoom = zoomAt(view, focus, 1e308);
    assert.deepStrictEqual(overflowZoom, { x: -110, y: -100, k: 8 });
    assert.deepStrictEqual(worldPoint(overflowZoom, focus), [20, 20]);

    const underflowZoom = zoomAt(view, focus, Number.MIN_VALUE);
    assert.strictEqual(underflowZoom.k, 0.1);
    assertClose(underflowZoom.x, 48);
    assertClose(underflowZoom.y, 58);
    const underflowAnchor = worldPoint(underflowZoom, focus);
    assertClose(underflowAnchor[0], 20);
    assertClose(underflowAnchor[1], 20);

    const clampedFromHigh = zoomAt({ x: 0, y: 0, k: 10 }, [100, 200], 1);
    assert.deepStrictEqual(clampedFromHigh, { x: 20, y: 40, k: 8 });
    assert.deepStrictEqual(worldPoint(clampedFromHigh, [100, 200]), [10, 20]);

    const clampedFromLow = zoomAt({ x: 0, y: 0, k: 0.05 }, [10, 20], 1);
    assert.strictEqual(clampedFromLow.k, 0.1);
    assertClose(clampedFromLow.x, -10);
    assertClose(clampedFromLow.y, -20);
    const lowAnchor = worldPoint(clampedFromLow, [10, 20]);
    assertClose(lowAnchor[0], 200);
    assertClose(lowAnchor[1], 400);
  });

  it('returns a new object without drift when factor is 1 inside bounds', () => {
    const view = Object.freeze({ x: 13.7, y: -42.3, k: 0.3 });
    const result = zoomAt(view, [100, 200], 1);
    assert.deepStrictEqual(result, view);
    assert.notStrictEqual(result, view);
  });
});

describe('panBy', () => {
  it('translates the view offset by screen pixels without changing scale', () => {
    const view = Object.freeze({ x: 10, y: -20, k: 2 });
    const panned = panBy(view, 35, 15);

    assert.deepStrictEqual(panned, { x: 45, y: -5, k: 2 });
    assert.notStrictEqual(panned, view);

    const screen = [100, 80];
    assert.deepStrictEqual(
      worldPoint(panned, [screen[0] + 35, screen[1] + 15]),
      worldPoint(view, screen)
    );
  });

  it('supports negative deltas, zero deltas, and normalizes -0', () => {
    const view = Object.freeze({ x: 10, y: -20, k: 1.5 });
    const backToOrigin = panBy(view, -10, 20);
    assert.deepStrictEqual(backToOrigin, { x: 0, y: 0, k: 1.5 });
    assert.ok(Object.is(backToOrigin.x, 0));
    assert.ok(Object.is(backToOrigin.y, 0));

    const zeroPan = panBy({ x: -0, y: -0, k: 1 }, 0, -0);
    assert.deepStrictEqual(zeroPan, { x: 0, y: 0, k: 1 });
    assert.ok(Object.is(zeroPan.x, 0));
    assert.ok(Object.is(zeroPan.y, 0));
  });
});

describe('argument validation', () => {
  const validView = { x: 0, y: 0, k: 1 };
  const validPoint = [0, 0];

  it('throws TypeError for invalid view arguments', () => {
    const invalidViews = [
      null,
      undefined,
      42,
      'view',
      true,
      [0, 0, 1],
      {},
      { x: 0, y: 0 },
      { x: NaN, y: 0, k: 1 },
      { x: Infinity, y: 0, k: 1 },
      { x: 0, y: -Infinity, k: 1 },
      { x: '0', y: 0, k: 1 },
      { x: 0, y: null, k: 1 },
      { x: 0, y: 0, k: 0 },
      { x: 0, y: 0, k: -0 },
      { x: 0, y: 0, k: -1 },
      { x: 0, y: 0, k: NaN },
      { x: 0, y: 0, k: Infinity },
      { x: 0, y: 0, k: -Infinity },
      { x: 0, y: 0, k: '1' }
    ];

    for (const badView of invalidViews) {
      assert.throws(() => worldPoint(badView, validPoint), TypeError);
      assert.throws(() => zoomAt(badView, validPoint, 2), TypeError);
      assert.throws(() => panBy(badView, 10, 20), TypeError);
    }
  });

  it('throws TypeError for invalid point arguments', () => {
    const sparse = new Array(2);
    const invalidPoints = [
      null,
      undefined,
      { x: 0, y: 0 },
      '0,0',
      [],
      [1],
      [1, 2, 3],
      sparse,
      [NaN, 0],
      [0, NaN],
      [Infinity, 0],
      [0, -Infinity],
      ['0', 0],
      [0, undefined],
      [null, 0]
    ];

    for (const badPoint of invalidPoints) {
      assert.throws(() => worldPoint(validView, badPoint), TypeError);
      assert.throws(() => zoomAt(validView, badPoint, 2), TypeError);
    }
  });

  it('throws TypeError for invalid zoom factor arguments', () => {
    const invalidFactors = [
      0,
      -0,
      -0.5,
      -2,
      NaN,
      Infinity,
      -Infinity,
      '2',
      null,
      undefined,
      true,
      {}
    ];

    for (const badFactor of invalidFactors) {
      assert.throws(() => zoomAt(validView, validPoint, badFactor), TypeError);
    }
  });

  it('throws TypeError for invalid pan deltas', () => {
    const invalidDeltas = [NaN, Infinity, -Infinity, '10', null, undefined, false, []];

    for (const badDelta of invalidDeltas) {
      assert.throws(() => panBy(validView, badDelta, 0), TypeError);
      assert.throws(() => panBy(validView, 0, badDelta), TypeError);
    }
  });
});
