// The pixels bench/print/golden.mjs sends through the print worker, made the same way in the page and in Node.

/** A `width` x `height` image as premultiplied RGBA: noise over gradients (gradients alone if `smooth`, as JPEG keeps them), a third of it see-through. */
export function pattern(width, height, smooth = false) {
  let seed = 11;
  const random = () => (seed = (seed * 48271) % 2147483647) & 255;
  const rgba = new Uint8Array(width * height * 4);
  for (let y = 0, i = 0; y < height; y++) {
    for (let x = 0; x < width; x++, i += 4) {
      const a = smooth ? 255 - ((x * 128) / width) : (x + y) % 3 === 0 ? random() : 255;
      const color = [(x * 255) / width, (y * 255) / height, smooth ? ((x + y) * 255) / (width + height) : random()];
      for (let c = 0; c < 3; c++) rgba[i + c] = Math.round((color[c] * a) / 255);
      rgba[i + 3] = a;
    }
  }
  return rgba;
}

/** `rgba` (premultiplied) over white, as RGB. */
export function overWhite(rgba) {
  const rgb = new Uint8Array((rgba.length / 4) * 3);
  for (let i = 0, o = 0; i < rgba.length; i += 4) {
    for (let c = 0; c < 3; c++) rgb[o++] = Math.min(255, rgba[i + c] + 255 - rgba[i + 3]);
  }
  return rgb;
}
