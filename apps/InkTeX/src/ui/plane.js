(function (root) {
  'use strict';

  var MIN_ZOOM = 0.1;
  var MAX_ZOOM = 8;

  function normalizeZero(value) {
    return value === 0 ? 0 : value;
  }

  function assertFiniteNumber(value, name) {
    if (typeof value !== 'number' || !Number.isFinite(value)) {
      throw new TypeError(name + ' must be a finite number');
    }
    return value;
  }

  function assertPositiveFiniteNumber(value, name) {
    if (typeof value !== 'number' || !Number.isFinite(value) || value <= 0) {
      throw new TypeError(name + ' must be a positive finite number');
    }
    return value;
  }

  function readView(view) {
    if (typeof view !== 'object' || view === null || Array.isArray(view)) {
      throw new TypeError('view must be an object with { x, y, k }');
    }
    return {
      x: assertFiniteNumber(view.x, 'view.x'),
      y: assertFiniteNumber(view.y, 'view.y'),
      k: assertPositiveFiniteNumber(view.k, 'view.k')
    };
  }

  function readPoint(point) {
    if (!Array.isArray(point) || point.length !== 2) {
      throw new TypeError('point must be a [x, y] coordinate pair');
    }
    return [
      assertFiniteNumber(point[0], 'point[0]'),
      assertFiniteNumber(point[1], 'point[1]')
    ];
  }

  function worldPoint(view, point) {
    var v = readView(view);
    var p = readPoint(point);
    return [
      normalizeZero((p[0] - v.x) / v.k),
      normalizeZero((p[1] - v.y) / v.k)
    ];
  }

  function zoomAt(view, point, factor) {
    var v = readView(view);
    var p = readPoint(point);
    var f = assertPositiveFiniteNumber(factor, 'factor');

    var nextK = Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, v.k * f));
    if (nextK === v.k) {
      return {
        x: normalizeZero(v.x),
        y: normalizeZero(v.y),
        k: nextK
      };
    }

    var wx = (p[0] - v.x) / v.k;
    var wy = (p[1] - v.y) / v.k;

    return {
      x: normalizeZero(p[0] - wx * nextK),
      y: normalizeZero(p[1] - wy * nextK),
      k: nextK
    };
  }

  function panBy(view, dx, dy) {
    var v = readView(view);
    var deltaX = assertFiniteNumber(dx, 'dx');
    var deltaY = assertFiniteNumber(dy, 'dy');

    return {
      x: normalizeZero(v.x + deltaX),
      y: normalizeZero(v.y + deltaY),
      k: v.k
    };
  }

  var api = {
    worldPoint: worldPoint,
    zoomAt: zoomAt,
    panBy: panBy
  };

  if (typeof module === 'object' && module !== null && typeof module.exports === 'object' && module.exports !== null) {
    module.exports = api;
  } else if (root) {
    root.worldPoint = worldPoint;
    root.zoomAt = zoomAt;
    root.panBy = panBy;
  }
})(typeof globalThis !== 'undefined' ? globalThis : typeof window !== 'undefined' ? window : typeof self !== 'undefined' ? self : this);
