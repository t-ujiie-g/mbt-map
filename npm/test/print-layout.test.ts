import assert from "node:assert/strict";
import test from "node:test";
import { MAX_PRINT_PIXELS, PAPERS, pageLayout, scaleAtZoom, scaleBar, zoomAtScale } from "../src/print/layout.ts";

const close = (a: number, b: number, e = 1e-9) => assert.ok(Math.abs(a - b) <= e, `${a} vs ${b}`);

test("pageLayout: A3 upright at 300 dpi, the map alone", () => {
  const l = pageLayout({ paper: "A3" });
  assert.deepEqual(l.page, { width: 297, height: 420 });
  assert.deepEqual(l.frame, { x: 10, y: 10, width: 277, height: 400 });
  assert.deepEqual([l.title, l.attribution, l.scaleBar, l.northArrow, l.legend], [null, null, null, null, null]);
  assert.deepEqual(l.css, { width: 1047, height: 1512 });
  assert.deepEqual(l.pixels, { width: 3272, height: 4725 });
  assert.deepEqual([l.ratio, l.dpi], [3.125, 300]);
});

test("pageLayout: landscape, no margin, a custom size and resolution", () => {
  assert.deepEqual(pageLayout({ paper: "A3", orientation: "landscape", margin: 0 }).pixels, { width: 4959, height: 3509 });
  const l = pageLayout({ paper: [100, 50.8], margin: 0, dpi: 96 });
  assert.deepEqual([l.css, l.pixels, l.ratio], [{ width: 378, height: 192 }, { width: 378, height: 192 }, 1]);
  assert.deepEqual(Object.keys(PAPERS), ["A2", "A3", "A4", "A5", "letter", "legal", "tabloid"]);
  assert.deepEqual(pageLayout({ paper: "letter", orientation: "landscape" }).page, { width: 279.4, height: 215.9 });
});

test("pageLayout: title and attribution strips take room from the map", () => {
  const l = pageLayout({ paper: "A4", title: {}, attribution: { size: 10 } });
  const titleHeight = 18 * (25.4 / 72) * 1.4;
  const creditHeight = 10 * (25.4 / 72) * 1.4;
  assert.deepEqual(l.title, { x: 10, y: 10, width: 190, height: titleHeight });
  close(l.frame.y, 10 + titleHeight + 3);
  close(l.frame.height, 297 - 20 - titleHeight - creditHeight - 6);
  close(l.attribution!.y, l.frame.y + l.frame.height + 3);
  close(l.attribution!.height, creditHeight);
});

test("pageLayout: the scale bar, north arrow and legend sit in corners of the frame", () => {
  const l = pageLayout({ paper: "A4", scaleBar: {}, northArrow: {}, legend: { rows: 4 } });
  assert.deepEqual(l.scaleBar, { x: 13, y: 297 - 10 - 3 - 8, width: 50, height: 8 });
  assert.deepEqual(l.northArrow, { x: 210 - 10 - 3 - 12, y: 13, width: 12, height: 12 });
  assert.deepEqual(l.legend, { x: 210 - 10 - 3 - 50, y: 297 - 10 - 3 - 26, width: 50, height: 26 });
  const moved = pageLayout({ paper: "A4", scaleBar: { corner: "top-right", maxWidth: 30 }, northArrow: { corner: "bottom-left", size: 20 }, legend: { corner: "top-left", width: 500, rows: 100, rowHeight: 10 } });
  assert.deepEqual(moved.scaleBar, { x: 210 - 13 - 30, y: 13, width: 30, height: 8 });
  assert.deepEqual(moved.northArrow, { x: 13, y: 297 - 13 - 20, width: 20, height: 20 });
  assert.deepEqual(moved.legend, { x: 13, y: 13, width: 184, height: 271 });
});

test("pageLayout: a legend has a row for each item unless told its rows", () => {
  const items = [{ label: "a", color: "red" }, { label: "b", color: "blue" }];
  assert.equal(pageLayout({ paper: "A4", legend: { items } }).legend!.height, 16);
  assert.equal(pageLayout({ paper: "A4", legend: { items, rows: 5 } }).legend!.height, 31);
  assert.equal(pageLayout({ paper: "A4", legend: {} }).legend!.height, 6);
});

test("pageLayout: refuses pages with no map, bad numbers and images too large", () => {
  const bad: object[] = [
    { paper: "A9" },
    { paper: [100] },
    { paper: [0, 100] },
    { paper: [100, Number.NaN] },
    { paper: "A4", orientation: "sideways" },
    { paper: "A4", margin: -1 },
    { paper: "A4", margin: "10" },
    { paper: "A4", margin: 101 },
    { paper: "A4", dpi: 0 },
    { paper: "A4", dpi: 5000 },
    { paper: "A4", title: { size: 0 } },
    { paper: "A4", scaleBar: { corner: "middle" } },
    { paper: "A4", northArrow: { size: -1 } },
    { paper: "A4", legend: { rows: 1.5 } },
    { paper: "A4", legend: { rows: -1 } },
    { paper: "A2", dpi: 600 },
  ];
  for (const spec of bad) assert.throws(() => pageLayout(spec as never), /^Error: mbt-map: /, JSON.stringify(spec));
  const a2 = pageLayout({ paper: "A2", dpi: 300 }).pixels;
  assert.ok(a2.width * a2.height < MAX_PRINT_PIXELS);
});

test("scaleAtZoom and zoomAtScale: inverse of each other, a CSS pixel 1/96 inch", () => {
  close(scaleAtZoom(0, 0), (2 * Math.PI * 6378137) / 512 / (0.0254 / 96), 1e-3);
  close(scaleAtZoom(10, 60) / scaleAtZoom(10, 0), 0.5, 1e-12);
  close(scaleAtZoom(11, 35) / scaleAtZoom(10, 35), 0.5, 1e-12);
  close(zoomAtScale(25000, 35.68), 13.2306, 1e-4);
  close(scaleAtZoom(zoomAtScale(25000, 35.68), 35.68), 25000, 1e-6);
});

test("scaleBar: the longest round distance that fits", () => {
  assert.deepEqual(scaleBar(25000, 50), { meters: 1000, width: 40, label: "1 km" });
  assert.deepEqual(scaleBar(25000, 100), { meters: 2000, width: 80, label: "2 km" });
  assert.deepEqual(scaleBar(10000, 50), { meters: 500, width: 50, label: "500 m" });
  assert.deepEqual(scaleBar(1000, 49), { meters: 20, width: 20, label: "20 m" });
  assert.deepEqual(scaleBar(4_000_000, 50), { meters: 200000, width: 50, label: "200 km" });
});
