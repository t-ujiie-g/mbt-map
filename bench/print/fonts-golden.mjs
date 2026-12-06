// The print module's font reading and subsetting against HarfBuzz (COMMANDS.md `print:fonts`): every character's
// glyph and advance, the tables of subsets, and damaged files. Writes bench/results/print-fonts.json; needs the npm build and the fonts fixture.
import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import * as hb from "harfbuzzjs";
import { ROOT } from "../lib/root.mjs";

const OP_TEXT = 12;
const MAX_TEXT_GLYPHS = 4096;
/** hb-subset's flags: glyph 0 keeps its outline (NOTDEF_OUTLINE), and no glyphs are added for substitutions (NO_LAYOUT_CLOSURE). */
const FLAGS = 0x40 | 0x200;
const TABLES = ["cvt ", "fpgm", "glyf", "head", "hhea", "hmtx", "loca", "maxp", "post", "prep"];

const wasm = (await WebAssembly.instantiate(await readFile(path.join(ROOT, "npm/dist/print.wasm")), {})).instance.exports;
const HARFBUZZ = path.join(ROOT, "bench/node_modules/harfbuzzjs");
const subsetter = (await WebAssembly.instantiate(await readFile(path.join(HARFBUZZ, "dist/harfbuzz-subset.wasm")), {})).instance.exports;

function input(bytes) {
  const at = wasm.prepare_input(bytes.length);
  new Uint8Array(wasm.memory.buffer, at, bytes.length).set(bytes);
}
function output(n) {
  const at = wasm.output_addr();
  if (n < 0) throw new Error(new TextDecoder().decode(new Uint8Array(wasm.memory.buffer, at, -n)));
  return new Uint8Array(wasm.memory.buffer.slice(at, at + n));
}
/** Glyph and advance of each character of `codes`, from the print module. */
function measure(codes) {
  const text = String.fromCodePoint(...codes);
  input(new Uint8Array(Float64Array.from({ length: text.length }, (_, i) => text.charCodeAt(i)).buffer));
  return new Int32Array(output(wasm.measure()).buffer);
}
/** The print module's font of `glyphs` (ids of the font loaded). */
function ours(glyphs) {
  const ops = [297];
  for (let i = 0; i < glyphs.length; i += MAX_TEXT_GLYPHS) {
    const run = glyphs.slice(i, i + MAX_TEXT_GLYPHS);
    ops.push(OP_TEXT, 4, 10, 10, 0, 0, 0, 1, run.length, ...run);
  }
  input(new Uint8Array(new Float64Array(ops).buffer));
  output(wasm.content(0));
  return output(wasm.font_file());
}
/** hb-subset's font of `glyphs`, renumbered in order, hinting kept. */
function reference(font, glyphs) {
  const x = subsetter;
  const at = x.malloc(font.length);
  new Uint8Array(x.memory.buffer).set(font, at);
  const blob = x.hb_blob_create(at, font.length, 2, 0, 0);
  const face = x.hb_face_create(blob, 0);
  const options = x.hb_subset_input_create_or_fail();
  x.hb_subset_input_set_flags(options, FLAGS);
  const set = x.hb_subset_input_glyph_set(options);
  for (const g of glyphs) x.hb_set_add(set, g);
  const subset = x.hb_subset_or_fail(face, options);
  if (!subset) throw new Error("hb-subset failed");
  const out = x.hb_face_reference_blob(subset);
  const from = x.hb_blob_get_data(out, 0);
  const bytes = new Uint8Array(x.memory.buffer).slice(from, from + x.hb_blob_get_length(out));
  x.hb_blob_destroy(out);
  x.hb_subset_input_destroy(options);
  x.hb_blob_destroy(blob);
  x.free(at);
  return bytes;
}
/** A font file's tables by tag. */
function tables(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const out = {};
  for (let i = 0; i < view.getUint16(4); i++) {
    const at = 12 + 16 * i;
    const tag = String.fromCharCode(...bytes.subarray(at, at + 4));
    out[tag] = { bytes: bytes.subarray(view.getUint32(at + 8), view.getUint32(at + 8) + view.getUint32(at + 12)), sum: view.getUint32(at + 4) };
  }
  return out;
}
function checksum(bytes) {
  let sum = 0;
  for (let i = 0; i < bytes.length; i++) sum = (sum + (bytes[i] << (24 - 8 * (i % 4)))) >>> 0;
  return sum;
}
/** How many of two byte strings' bytes differ, a length difference included. */
function differ(a, b) {
  let n = Math.abs(a.length - b.length);
  for (let i = 0; i < Math.min(a.length, b.length); i++) if (a[i] !== b[i]) n++;
  return n;
}
/** Each glyph's bytes in a font's tables. */
function outlines(t) {
  const view = (b) => new DataView(b.buffer, b.byteOffset, b.byteLength);
  const long = view(t.head.bytes).getInt16(50) === 1;
  const loca = view(t.loca.bytes);
  const at = (i) => (long ? loca.getUint32(4 * i) : 2 * loca.getUint16(2 * i));
  return Array.from({ length: view(t.maxp.bytes).getUint16(4) }, (_, i) => t.glyf.bytes.subarray(at(i), at(i + 1)));
}
/** Compares the print module's subset of `glyphs` with hb-subset's, table by table. */
function compare(font, glyphs) {
  const mine = ours(glyphs);
  const [a, b] = [tables(mine), tables(reference(font, glyphs))];
  const result = { glyphs: new DataView(a.maxp.bytes.buffer, a.maxp.bytes.byteOffset).getUint16(4), bytes: mine.length, tables: {}, differ: 0 };
  // HarfBuzz cuts the zeros a font pads its glyphs with, which the print module keeps: glyphs are compared up to those.
  const [mineGlyphs, theirs] = [outlines(a), outlines(b)];
  result.padded = 0;
  result.tables.glyphs = mineGlyphs.length === theirs.length ? 0 : 1;
  mineGlyphs.forEach((g, i) => {
    const h = theirs[i] ?? new Uint8Array(0);
    const pad = g.subarray(h.length);
    if (pad.length) result.padded++;
    if (pad.length > 3 || pad.some((v) => v) || differ(g.subarray(0, h.length), h)) result.tables.glyphs++;
  });
  result.differ += result.tables.glyphs;
  for (const tag of TABLES) {
    if ((!a[tag] && !b[tag]) || (result.padded && (tag === "glyf" || tag === "loca"))) continue;
    let [x, y] = [a[tag]?.bytes ?? new Uint8Array(0), b[tag]?.bytes ?? new Uint8Array(0)];
    // The file's checksum adjustment depends on the tables each keeps.
    if (tag === "head") [x, y] = [x, y].map((t) => t.map((v, i) => (i >= 8 && i < 12 ? 0 : v)));
    result.tables[tag.trim()] = differ(x, y);
    result.differ += result.tables[tag.trim()];
  }
  result.extra = Object.keys(a).filter((tag) => !TABLES.includes(tag));
  result.checksums = Object.values(a).every((t, i) => Object.keys(a)[i] === "head" || checksum(t.bytes) === t.sum) && checksum(mine) === 0xb1b0afba;
  return result;
}

// The ranges the print module leaves to images (sfnt/script.mbt).
const source = await readFile(path.join(ROOT, "sfnt/script.mbt"), "utf8");
const shaped = [...source.matchAll(/\((0x[0-9A-F]+), (0x[0-9A-F]+)\)/g)].map((m) => [Number(m[1]), Number(m[2])]);
if (shaped.length < 10) throw new Error("sfnt/script.mbt: ranges not found");
const needsShaping = (code) => shaped.some(([from, to]) => code >= from && code <= to);

const CASES = [
  { file: "Lato-Regular.ttf", texts: ["N", "Tokyo Station 1:25,000", "Ünïcödé Ångström ffi © OpenStreetMap"] },
  { file: "MPLUS1p-Regular.ttf", texts: ["東京駅周辺の地図", "縮尺 1:10,000 出典：国土地理院ベクトルタイル"] },
];
const results = { harfbuzzjs: JSON.parse(await readFile(path.join(HARFBUZZ, "package.json"), "utf8")).version, fonts: [] };
let ok = true;
for (const { file, texts } of CASES) {
  const bytes = new Uint8Array(await readFile(path.join(ROOT, "bench/fixtures/fonts", file)));
  input(bytes);
  const [unitsPerEm, ascent, descent] = new Int32Array(output(wasm.font()).buffer);
  const face = new hb.Face(new hb.Blob(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength)));
  const font = new hb.Font(face);
  const extents = font.hExtents();

  // Every character of the font and some it lacks: its glyph and advance.
  const codes = [...face.collectUnicodes(), 0x0378, 0xffff, 0x10ffff];
  const lookup = { characters: codes.length, differ: 0, withheld: 0 };
  const all = new Set();
  for (let i = 0; i < codes.length; i += 2000) {
    const part = codes.slice(i, i + 2000);
    const got = measure(part);
    part.forEach((code, k) => {
      const glyph = font.nominalGlyph(code) ?? 0;
      if (needsShaping(code) && got[2 * k] === 0) return void lookup.withheld++;
      if (got[2 * k] !== glyph || got[2 * k + 1] !== font.glyphHAdvance(glyph)) lookup.differ++;
      if (got[2 * k]) all.add(got[2 * k]);
    });
  }
  // Damaged copies of the file: each is refused with a message or read, never a trap, and the font after it still reads.
  const damaged = { files: 400, refused: 0, read: 0, trapped: 0 };
  let seed = 12345;
  const random = (n) => (seed = (Math.imul(seed, 1103515245) + 12345) >>> 0) % n;
  for (let i = 0; i < damaged.files; i++) {
    const copy = i % 4 === 0 ? bytes.slice(0, random(bytes.length)) : bytes.slice();
    // Half of the changes fall in the directory and the first tables, where the offsets and counts are.
    for (let k = 0; k < 1 + random(8); k++) if (copy.length) copy[random(k % 2 ? copy.length : Math.min(copy.length, 4096))] = random(256);
    try {
      input(copy);
      output(wasm.font());
      measure([0x41, 0x3042, 0x6771, 0x1f600]);
      ours([...all].filter((_, k) => k % 97 === i % 97));
      damaged.read++;
    } catch (e) {
      if (e instanceof WebAssembly.RuntimeError || e instanceof RangeError) damaged.trapped++;
      else damaged.refused++;
    }
  }
  input(bytes);
  output(wasm.font());
  const subsets = {};
  for (const text of texts) {
    const pairs = measure(Array.from(text, (c) => c.codePointAt(0)));
    subsets[text] = compare(bytes, [...pairs.filter((_, i) => i % 2 === 0)]);
  }
  subsets["every character"] = compare(bytes, [...all]);
  const metrics = unitsPerEm === face.upem && ascent === extents.ascender && descent === extents.descender;
  results.fonts.push({ file, bytes: bytes.length, unitsPerEm, metrics, lookup, damaged, subsets });
  ok &&= metrics && lookup.differ === 0 && damaged.trapped === 0 && damaged.refused > 0 && damaged.read > 0 && Object.values(subsets).every((s) => s.differ === 0 && s.checksums && s.extra.length === 0);
}
results.ok = ok;
await writeFile(path.join(ROOT, "bench/results/print-fonts.json"), JSON.stringify(results, null, 2) + "\n");
console.log(JSON.stringify(results, null, 1));
if (!ok) process.exit(1);
