// A TrueType font made here for the print checks: a box for every ASCII character from "!" to "~", narrower for
// lower case, and an empty glyph for the space. 1000 units an em, 800 above the baseline and 200 below.

const [FIRST, LAST] = [0x20, 0x7e];

class Bytes {
  bytes = [];
  u16(...values) {
    for (const v of values) this.bytes.push((v >> 8) & 255, v & 255);
    return this;
  }
  u32(...values) {
    for (const v of values) this.u16(v >>> 16, v & 0xffff);
    return this;
  }
  zeros(n) {
    for (let i = 0; i < n; i++) this.bytes.push(0);
    return this;
  }
}

/** A box `width` wide from the baseline to 700: one contour of four points, coordinates as 16-bit steps. */
const box = (width) => new Bytes().u16(1, 50, 0, width, 700, 3, 0).u16(0x0101, 0x0101).u16(50, 0, width - 50, 0).u16(0, 700, 0, -700 & 0xffff).bytes;

/** The font's advance for a character. */
export const tinyAdvance = (char) => (char === " " ? 300 : /[a-z]/.test(char) ? 500 : 600);

/** The font file: glyph 0, then a glyph a character from the space on. */
export function tinyFont() {
  const chars = Array.from({ length: LAST - FIRST + 1 }, (_, i) => String.fromCharCode(FIRST + i));
  const glyphs = [box(500), ...chars.map((c) => (c === " " ? [] : box(tinyAdvance(c) - 50)))];
  const [glyf, loca, hmtx] = [new Bytes(), new Bytes(), new Bytes()];
  glyphs.forEach((g, i) => {
    loca.u16(glyf.bytes.length / 2);
    glyf.bytes.push(...g);
    hmtx.u16(i ? tinyAdvance(chars[i - 1]) : 600, g.length ? 50 : 0);
  });
  loca.u16(glyf.bytes.length / 2);
  const count = glyphs.length;
  const head = new Bytes().u32(0x00010000, 0x00010000, 0, 0x5f0f3cf5).u16(0x000b, 1000).zeros(16).u16(50, 0, 600, 700, 0, 8, 2, 0, 0);
  const hhea = new Bytes().u32(0x00010000).u16(800, -200 & 0xffff, 0, 600, 0, 0, 600, 1, 0, 0).zeros(8).u16(0, count);
  const maxp = new Bytes().u32(0x00010000).u16(count, 4, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0);
  // One segment from the space to "~" as glyphs 1 on, then the closing segment (format 4).
  const cmap = new Bytes().u16(0, 1, 3, 1).u32(12).u16(4, 32, 0, 4, 4, 1, 0, LAST, 0xffff, 0, FIRST, 0xffff, (1 - FIRST) & 0xffff, 1, 0, 0);
  const post = new Bytes().u32(0x00030000).zeros(28);
  const name = new Bytes().u16(0, 1, 18, 3, 1, 0x409, 6, 16, 0).u16(...Array.from("TinyBox-", (c) => c.charCodeAt(0)));
  const tables = Object.entries({ cmap, glyf, head, hhea, hmtx, loca, maxp, name, post });
  const file = new Bytes().u32(0x00010000).u16(tables.length, 128, 3, tables.length * 16 - 128);
  let offset = 12 + 16 * tables.length;
  for (const [tag, table] of tables) {
    file.u16((tag.charCodeAt(0) << 8) | tag.charCodeAt(1), (tag.charCodeAt(2) << 8) | tag.charCodeAt(3)).u32(0, offset, table.bytes.length);
    offset += (table.bytes.length + 3) & ~3;
  }
  for (const [, table] of tables) file.bytes.push(...table.zeros((4 - (table.bytes.length % 4)) % 4).bytes);
  return new Uint8Array(file.bytes);
}
