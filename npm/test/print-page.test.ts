import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { GAP, pageLayout, type PageSpec } from "../src/print/layout.ts";
import { OP, drawPage, type Color, type DisplayList, type PageTools } from "../src/print/page.ts";

/** Text 2 mm wide a character (shrunk to fit) and as high as asked; colors by name. */
function tools(): PageTools & { texts: [string, number, number][] } {
  const texts: [string, number, number][] = [];
  const colors: Record<string, Color> = { red: [1, 0, 0, 1], blue: [0, 0, 1, 0.5], black: [0, 0, 0, 1] };
  return {
    texts,
    text: async (text, size, maxWidth) => {
      texts.push([text, size, maxWidth]);
      return { image: texts.length, width: Math.min(maxWidth, text.length * 2), height: size };
    },
    color: (css) => colors[css],
  };
}

/** The list (of one piece) as operations: each its name and numbers. */
function read(pieces: DisplayList): [string, ...number[]][] {
  assert.equal(pieces.length, 1);
  const list = pieces[0] as Float64Array;
  const arity: Record<number, number> = { 1: 2, 2: 2, 3: 6, 4: 0, 5: 4, 6: 5, 7: 7, 8: 5, 9: 0, 10: 0, 11: 1 };
  const names = Object.fromEntries(Object.entries(OP).map(([name, code]) => [code, name]));
  const out: [string, ...number[]][] = [];
  for (let i = 0; i < list.length; ) {
    // A text's eight numbers end with the count of the glyphs after them.
    const n = list[i] === OP.text ? 8 + list[i + 8] : arity[list[i]];
    out.push([names[list[i]], ...list.subarray(i + 1, i + 1 + n)]);
    i += 1 + n;
  }
  return out;
}

const draw = async (page: PageSpec, more: { bearing?: number; border?: number; bar?: { meters: number; width: number; label: string } | null } = {}, t = tools()) =>
  read(await drawPage({ page, layout: pageLayout(page), bar: more.bar ?? null, bearing: more.bearing ?? 0, map: 0, border: more.border ?? 0.25 }, t));
const close = (a: number[], b: number[]) => assert.ok(a.length === b.length && a.every((v, i) => Math.abs(v - b[i]) < 1e-9), `${a} vs ${b}`);

test("OP: the codes of pdf/content.mbt", () => {
  const source = readFileSync(new URL("../../pdf/content.mbt", import.meta.url), "utf8");
  const codes = Object.fromEntries([...source.matchAll(/pub const OP_([A-Z]+) : Int32 = (\d+)/g)].map((m) => [m[1].toLowerCase(), Number(m[2])]));
  assert.deepEqual(codes, OP);
});

test("MAX_TITLE, MAX_TEXT_GLYPHS: the limits of pdf/document.mbt and pdf/content.mbt", () => {
  const limit = (file: string, pattern: RegExp) => Number(readFileSync(new URL(file, import.meta.url), "utf8").match(pattern)![1]);
  assert.equal(limit("../src/print/pdf.ts", /const MAX_TITLE = (\d+);/), limit("../../pdf/document.mbt", /pub const MAX_TITLE : Int32 = (\d+)/));
  assert.equal(limit("../src/print/pdf.ts", /const MAX_TEXT_GLYPHS = (\d+);/), limit("../../pdf/content.mbt", /pub const MAX_TEXT_GLYPHS : Int32 = (\d+)/));
});

test("the print worker's mirrors: MAX_IMAGE_SIDE of pdf/document.mbt and the image kinds pdf_worker/pdf.mbt reads", () => {
  const worker = readFileSync(new URL("../../pdf_worker/js/worker.mjs", import.meta.url), "utf8");
  const side = readFileSync(new URL("../../pdf/document.mbt", import.meta.url), "utf8").match(/pub const MAX_IMAGE_SIDE : Int32 = 1 << (\d+)/)![1];
  assert.match(worker, new RegExp(`const MAX_IMAGE_SIDE = 1 << ${side};`));
  const kinds = readFileSync(new URL("../../pdf_worker/pdf.mbt", import.meta.url), "utf8").match(/match n\.int\(0L, 2L\) \{\s*0L => (\w+)\s*1L => (\w+)\s*_ => (\w+)/)!;
  assert.deepEqual(kinds.slice(1), ["Rgb", "Gray", "Jpeg"]);
  assert.match(worker, /const \[RGB, GRAY, JPEG\] = \[0, 1, 2\];/);
});

test("drawPage: with a font, strings it can draw are glyphs on a baseline and the others images", async () => {
  // Half the size a character; a line 1.3 sizes high with the font's 0.8 above and 0.2 below the baseline in its middle.
  const t = tools();
  t.font = {
    ascent: 0.8,
    descent: -0.2,
    color: [0.1, 0.2, 0.3, 1],
    run: async (text) => (text.includes("駅") ? null : { glyphs: Int32Array.from(text, (c) => c.charCodeAt(0)), width: text.length / 2 }),
  };
  const page: PageSpec = { paper: "A4", title: { text: "Tokyo", size: 20 }, attribution: { text: "東京駅" }, legend: { items: [{ label: "A long label of a legend's row", color: "red" }] } };
  const ops = await draw(page, { border: 0 }, t);
  const l = pageLayout(page);
  const size = (20 * 25.4) / 72;
  const title = ops.find((op) => op[0] === "text")!;
  close(title.slice(1, 4) as number[], [size, 10, l.title!.y + l.title!.height / 2 + 0.3 * size]);
  assert.deepEqual(title.slice(4), [0.1, 0.2, 0.3, 1, 5, 84, 111, 107, 121, 111]);
  assert.deepEqual(t.texts.map((x) => x[0]), ["東京駅"]);
  // The legend's label is shrunk to the room beside its swatch.
  const label = ops.filter((op) => op[0] === "text")[1];
  const room = l.legend!.width - 2 * GAP - 6 - 2;
  close([label[1] as number], [room / 15]);
  assert.equal(label[8], 30);
});

test("drawPage: the map's image in its frame and a line around it", async () => {
  assert.deepEqual(await draw({ paper: "A4" }), [["image", 0, 10, 10, 190, 277], ["rect", 10, 10, 190, 277], ["stroke", 0, 0, 0, 1, 0.25, 0, 0]]);
  assert.deepEqual(await draw({ paper: "A4", margin: 0 }, { border: 0 }), [["image", 0, 0, 0, 210, 297]]);
});

test("drawPage: a title at the left of its strip, an attribution at the right of its own", async () => {
  const t = tools();
  const page: PageSpec = { paper: "A4", title: { text: "Tokyo" }, attribution: { text: "(c) GSI", size: 10 } };
  const ops = await draw(page, { border: 0 }, t);
  const l = pageLayout(page);
  const point = 25.4 / 72;
  assert.deepEqual(t.texts, [["Tokyo", 18 * point, 190], ["(c) GSI", 10 * point, 190]]);
  close(ops[1].slice(1) as number[], [1, 10, l.title!.y + (l.title!.height - 18 * point) / 2, 10, 18 * point]);
  close(ops[2].slice(1) as number[], [2, 200 - 14, l.attribution!.y + (l.attribution!.height - 10 * point) / 2, 14, 10 * point]);
  assert.equal(ops.length, 3);
  const none = tools();
  assert.equal((await draw({ paper: "A4", title: {}, attribution: { text: "" } }, { border: 0 }, none)).length, 1);
  assert.deepEqual(none.texts, []);
});

test("drawPage: a scale bar of four segments under its label, on paper of its own", async () => {
  const t = tools();
  const bar = { meters: 1000, width: 40, label: "1 km" };
  const ops = await draw({ paper: "A4", scaleBar: {} }, { border: 0, bar }, t);
  const y = 297 - 10 - 3 - 8;
  assert.deepEqual(t.texts, [["1 km", 2.6, 40]]);
  assert.deepEqual(ops.slice(1, 4), [["rect", 13, y, 42, 8], ["fill", 1, 1, 1, 0.8, 0], ["image", 1, 14, y + 1, 8, 2.6]]);
  const segments = ops.slice(4, 12);
  const top = y + 8 - 1 - 1.6;
  assert.deepEqual(segments.filter((o) => o[0] === "rect"), [0, 1, 2, 3].map((i) => ["rect", 14 + i * 10, top, 10, 1.6]));
  assert.deepEqual(segments.filter((o) => o[0] === "fill").map((o) => o[1]), [0, 1, 0, 1]);
  assert.deepEqual(ops.slice(12), [["rect", 14, top, 40, 1.6], ["stroke", 0, 0, 0, 1, 0.2, 0, 0]]);
  const right = await draw({ paper: "A4", scaleBar: { corner: "bottom-right" } }, { border: 0, bar });
  assert.deepEqual(right[1], ["rect", 210 - 13 - 42, y, 42, 8]);
  assert.equal((await draw({ paper: "A4", scaleBar: {} }, { border: 0 })).length, 1);
});

test("drawPage: the north arrow turns against the map's bearing", async () => {
  const t = tools();
  const up = await draw({ paper: "A4", northArrow: {} }, { border: 0 }, t);
  const [cx, cy, s] = [210 - 13 - 6, 13 + 6, 12];
  assert.deepEqual(up.map((o) => o[0]), ["image", "move", "line", "line", "line", "close", "fill", "move", "line", "line", "line", "close", "stroke", "move", "line", "line", "close", "fill", "image"]);
  close(up[1].slice(1) as number[], [cx, cy - 0.26 * s]);
  close(up[2].slice(1) as number[], [cx + 0.2 * s, cy + 0.32 * s]);
  close(up[3].slice(1) as number[], [cx, cy + 0.2 * s]);
  close(up[4].slice(1) as number[], [cx - 0.2 * s, cy + 0.32 * s]);
  assert.deepEqual([up[6], up[12], up[17]], [["fill", 1, 1, 1, 1, 0], ["stroke", 0, 0, 0, 1, 0.2, 0, 0], ["fill", 0, 0, 0, 1, 0]]);
  assert.deepEqual(t.texts, [["N", 0.2 * s, 0.24 * s]]);
  close(up[18].slice(1) as number[], [1, cx - 1, cy - 0.39 * s - 0.1 * s, 2, 0.2 * s]);
  // With east up, north is to the left.
  const east = await draw({ paper: "A4", northArrow: {} }, { border: 0, bearing: 90 });
  close(east[1].slice(1) as number[], [cx - 0.26 * s, cy]);
  close(east[18].slice(2, 4) as number[], [cx - 0.39 * s - 1, cy - 0.1 * s]);
});

test("drawPage: a legend's rows are a swatch and a label; rows past the box are left out", async () => {
  const t = tools();
  const items = [
    { label: "Park", color: "red", outline: "black" },
    { label: "Road", shape: "line" as const, color: "blue" },
    { label: "", shape: "circle" as const, color: "red" },
  ];
  const ops = await draw({ paper: "A4", legend: { items } }, { border: 0 }, t);
  const [x, y] = [210 - 10 - 3 - 50, 297 - 10 - 3 - 21];
  assert.deepEqual(ops.slice(1, 5), [["rect", x, y, 50, 21], ["fill", 1, 1, 1, 0.85, 0], ["rect", x, y, 50, 21], ["stroke", 0, 0, 0, 1, 0.2, 0, 0]]);
  assert.deepEqual(ops.slice(5, 10), [["rect", x + 3, y + 3 + 1, 6, 3], ["fill", 1, 0, 0, 1, 0], ["rect", x + 3, y + 3 + 1, 6, 3], ["stroke", 0, 0, 0, 1, 0.2, 0, 0], ["image", 1, x + 11, y + 3 + 2.5 - 1.375, 8, 2.75]]);
  assert.deepEqual(ops.slice(10, 14), [["move", x + 3, y + 10.5], ["line", x + 9, y + 10.5], ["stroke", 0, 0, 1, 0.5, 0.6, 0, 0], ["image", 2, x + 11, y + 10.5 - 1.375, 8, 2.75]]);
  assert.deepEqual(ops.slice(14).map((o) => o[0]), ["move", "curve", "curve", "curve", "curve", "close", "fill"]);
  close(ops[14].slice(1) as number[], [x + 6 + 1.5, y + 15.5]);
  close(ops[16].slice(5) as number[], [x + 6 - 1.5, y + 15.5]);
  assert.deepEqual(t.texts, [["Park", 2.75, 36], ["Road", 2.75, 36]]);
  const short = await draw({ paper: "A4", legend: { items, rows: 1 } }, { border: 0 });
  assert.equal(short.filter((o) => o[0] === "image").length, 2);
  assert.equal(short.length, 10);
});

test("drawPage: a map in parts is clipped to its frame, with the layers' paths between its pieces", async () => {
  const page: PageSpec = { paper: "A5", margin: 10, title: null, attribution: null };
  const layout = pageLayout(page);
  const f = layout.frame;
  const pieces = await drawPage({ page, layout, bar: null, bearing: 0, border: 0, map: [{ color: [1, 1, 1, 1] }, { layers: ["a", "b"] }, { image: 3 }, { layers: ["c"] }] }, tools());
  assert.equal(pieces.length, 5);
  assert.deepEqual(pieces[1], ["a", "b"]);
  assert.deepEqual(pieces[3], ["c"]);
  const frame = [f.x, f.y, f.width, f.height];
  assert.deepEqual(read([pieces[0]]), [["save"], ["rect", ...frame], ["clip", 0], ["rect", ...frame], ["fill", 1, 1, 1, 1, 0]]);
  assert.deepEqual(read([pieces[2]]), [["image", 3, ...frame]]);
  assert.deepEqual(read([pieces[4]]), [["restore"]]);
});
