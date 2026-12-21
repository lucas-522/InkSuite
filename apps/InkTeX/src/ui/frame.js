(function () {
  'use strict';

  const DEFAULT_RATIO = 0.39;
  const MIN_RATIO = 0.24;
  const MAX_RATIO = 0.86;
  const MIN_WIDTH = 356;
  const MIN_HEIGHT = 168;
  const MARGIN = 12;
  const MARGIN_TOTAL = MARGIN * 2;

  function frame(width, height, ratio) {
    if (
      !Number.isFinite(width) ||
      !Number.isFinite(height) ||
      width <= MARGIN_TOTAL ||
      height <= MARGIN_TOTAL
    ) {
      throw new RangeError('Container width and height must be finite numbers greater than 24');
    }

    const r = Number.isFinite(ratio)
      ? Math.min(MAX_RATIO, Math.max(MIN_RATIO, ratio))
      : DEFAULT_RATIO;

    const maxWidth = width - MARGIN_TOTAL;
    const maxHeight = height - MARGIN_TOTAL;

    let frameWidth = width * r;
    let frameHeight = height * r;

    if (frameWidth < MIN_WIDTH) {
      frameWidth = MIN_WIDTH;
      frameHeight = (MIN_WIDTH / width) * height;
    }
    if (frameHeight < MIN_HEIGHT) {
      frameHeight = MIN_HEIGHT;
      frameWidth = Math.max(MIN_WIDTH, (MIN_HEIGHT / height) * width);
    }

    if (frameWidth > maxWidth) {
      frameWidth = maxWidth;
      frameHeight = (maxWidth / width) * height;
    }
    if (frameHeight > maxHeight) {
      frameHeight = maxHeight;
      frameWidth = Math.min(maxWidth, (maxHeight / height) * width);
    }

    return { width: frameWidth, height: frameHeight };
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = frame;
    module.exports.frame = frame;
  }
  if (typeof window !== 'undefined') {
    window.previewFrame = frame;
  }
})();
