'use strict';

const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const frame = require('../src/ui/frame.js');

function assertClose(actual, expected, tol = 1e-9) {
  const scale = Math.max(1, Math.abs(expected));
  assert.ok(
    Math.abs(actual - expected) <= tol * scale,
    `Expected ${actual} to be close to ${expected}`
  );
}

function assertValidFrame(containerWidth, containerHeight, result) {
  assert.equal(typeof result, 'object');
  assert.ok(result !== null);
  assert.ok(Number.isFinite(result.width) && result.width > 0);
  assert.ok(Number.isFinite(result.height) && result.height > 0);
  assert.ok(
    result.width <= containerWidth - 24,
    `width ${result.width} exceeds max ${containerWidth - 24}`
  );
  assert.ok(
    result.height <= containerHeight - 24,
    `height ${result.height} exceeds max ${containerHeight - 24}`
  );
  const actualAspect = result.width / result.height;
  const expectedAspect = containerWidth / containerHeight;
  assert.ok(
    Math.abs(actualAspect - expectedAspect) <= 1e-9 * expectedAspect,
    `aspect ${actualAspect} does not match ${expectedAspect}`
  );
}

describe('frame exports', () => {
  it('exports function as CommonJS default and named property', () => {
    const mod = require('../src/ui/frame.js');
    assert.equal(typeof mod, 'function');
    assert.strictEqual(mod.frame, mod);
  });

  it('attaches window.previewFrame when window is defined', () => {
    const resolved = require.resolve('../src/ui/frame.js');
    const prevWindow = globalThis.window;
    const prevCache = require.cache[resolved];
    try {
      delete require.cache[resolved];
      globalThis.window = {};
      const reloaded = require('../src/ui/frame.js');
      assert.strictEqual(globalThis.window.previewFrame, reloaded);
      assert.deepStrictEqual(globalThis.window.previewFrame(1000, 500, 0.5), {
        width: 500,
        height: 250,
      });
    } finally {
      if (prevWindow === undefined) {
        delete globalThis.window;
      } else {
        globalThis.window = prevWindow;
      }
      if (prevCache) {
        require.cache[resolved] = prevCache;
      }
    }
  });
});

describe('frame normal cases', () => {
  it('uses default ratio 0.39 when ratio is omitted', () => {
    const res = frame(1920, 1080);
    assertValidFrame(1920, 1080, res);
    assertClose(res.width, 748.8);
    assertClose(res.height, 421.2);
  });

  it('uses explicit valid ratios including boundaries 0.24 and 0.86', () => {
    const mid = frame(1000, 500, 0.5);
    assertValidFrame(1000, 500, mid);
    assert.deepStrictEqual(mid, { width: 500, height: 250 });

    const low = frame(2000, 1000, 0.24);
    assertValidFrame(2000, 1000, low);
    assertClose(low.width, 480);
    assertClose(low.height, 240);

    const high = frame(1000, 800, 0.86);
    assertValidFrame(1000, 800, high);
    assertClose(high.width, 860);
    assertClose(high.height, 688);
  });

  it('supports decimal container dimensions and decimal results', () => {
    const res = frame(1200.5, 800.25, 0.5);
    assertValidFrame(1200.5, 800.25, res);
    assert.deepStrictEqual(res, { width: 600.25, height: 400.125 });
  });

  it('enforces min width 356 while preserving aspect ratio', () => {
    const res = frame(800, 600, 0.39);
    assertValidFrame(800, 600, res);
    assert.equal(res.width, 356);
    assertClose(res.height, 267);
  });

  it('enforces min height 168 while preserving aspect ratio', () => {
    const res = frame(1200, 300, 0.39);
    assertValidFrame(1200, 300, res);
    assertClose(res.width, 672);
    assert.equal(res.height, 168);
  });

  it('handles simultaneous min width and min height binding cleanly', () => {
    const res = frame(623, 294, 0.39);
    assertValidFrame(623, 294, res);
    assert.equal(res.width, 356);
    assert.equal(res.height, 168);
  });
});

describe('frame out-of-range ratio and margin priority', () => {
  it('clamps ratio below 0.24 and above 0.86', () => {
    const expectedLow = frame(2000, 1000, 0.24);
    for (const r of [0.1, 0, -0.5, -100]) {
      const res = frame(2000, 1000, r);
      assertValidFrame(2000, 1000, res);
      assert.deepStrictEqual(res, expectedLow);
    }

    const expectedHigh = frame(1000, 800, 0.86);
    for (const r of [0.9, 1, 2.5, 100]) {
      const res = frame(1000, 800, r);
      assertValidFrame(1000, 800, res);
      assert.deepStrictEqual(res, expectedHigh);
    }
  });

  it('falls back to default ratio 0.39 for non-finite or non-numeric ratio', () => {
    const expected = frame(1000, 600);
    for (const r of [undefined, NaN, Infinity, -Infinity, null, '0.5', {}]) {
      assert.deepStrictEqual(frame(1000, 600, r), expected);
    }
  });

  it('prioritizes aspect ratio and 12px margins over min size on small containers', () => {
    const small = frame(300, 200);
    assertValidFrame(300, 200, small);
    assertClose(small.width, 264);
    assert.equal(small.height, 176);
    assert.ok(small.width < 356);

    const tight = frame(400, 200);
    assertValidFrame(400, 200, tight);
    assertClose(tight.width, 352);
    assert.equal(tight.height, 176);

    const tiny = frame(100, 50);
    assertValidFrame(100, 50, tiny);
    assertClose(tiny.width, 52);
    assert.equal(tiny.height, 26);

    const ratioExceedsMargin = frame(50, 40, 0.86);
    assertValidFrame(50, 40, ratioExceedsMargin);
    assertClose(ratioExceedsMargin.width, 20);
    assert.equal(ratioExceedsMargin.height, 16);
  });
});

describe('frame extreme sizes', () => {
  it('handles containers just above the 24px threshold', () => {
    const square = frame(24.5, 24.5);
    assertValidFrame(24.5, 24.5, square);
    assertClose(square.width, 0.5);
    assertClose(square.height, 0.5);

    const sliver = frame(24 + 1e-6, 100);
    assertValidFrame(24 + 1e-6, 100, sliver);
    assertClose(sliver.width, 1e-6);
  });

  it('handles extreme aspect ratios', () => {
    const ultraWide = frame(10000, 40);
    assertValidFrame(10000, 40, ultraWide);
    assertClose(ultraWide.width, 4000);
    assert.equal(ultraWide.height, 16);

    const ultraTall = frame(40, 10000);
    assertValidFrame(40, 10000, ultraTall);
    assert.equal(ultraTall.width, 16);
    assertClose(ultraTall.height, 4000);
  });

  it('handles huge containers without overflowing', () => {
    const large = frame(1e9, 5e8, 0.5);
    assertValidFrame(1e9, 5e8, large);
    assert.deepStrictEqual(large, { width: 5e8, height: 2.5e8 });

    const hugeSquare = frame(1e308, 1e308, 0.5);
    assertValidFrame(1e308, 1e308, hugeSquare);
    assertClose(hugeSquare.width, 5e307);
    assertClose(hugeSquare.height, 5e307);

    const hugeWide = frame(1e308, 25, 0.39);
    assertValidFrame(1e308, 25, hugeWide);
    assertClose(hugeWide.width, 4e306);
    assert.equal(hugeWide.height, 1);

    const hugeTall = frame(25, 1e308, 0.39);
    assertValidFrame(25, 1e308, hugeTall);
    assert.equal(hugeTall.width, 1);
    assertClose(hugeTall.height, 4e306);
  });
});

describe('frame invalid inputs', () => {
  it('throws RangeError when either container side is <= 24', () => {
    const cases = [
      [24, 100],
      [100, 24],
      [24, 24],
      [23.9999, 500],
      [500, 23.9999],
      [0, 500],
      [500, 0],
      [-100, 500],
      [500, -100],
    ];
    for (const [w, h] of cases) {
      assert.throws(() => frame(w, h), RangeError);
    }
  });

  it('throws RangeError for non-finite or non-numeric container dimensions', () => {
    const cases = [
      [NaN, 500],
      [500, NaN],
      [Infinity, 500],
      [500, Infinity],
      [-Infinity, 500],
      [500, -Infinity],
      ['500', 500],
      [500, '500'],
      [null, 500],
      [500, undefined],
      [undefined, undefined],
      [{}, 500],
      [500, [500]],
      [true, 500],
    ];
    for (const [w, h] of cases) {
      assert.throws(() => frame(w, h), RangeError);
    }
  });
});
