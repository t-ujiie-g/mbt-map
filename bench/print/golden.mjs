// `mbt-map/print`'s PDFs, made in Chromium and read by qpdf, pdf.js and poppler (COMMANDS.md `print:golden`).
// Writes bench/results/print-golden.json; needs the npm build, the gsi-bvmap and fonts fixtures, qpdf and poppler. `--keep` leaves the PDFs.
import { execFile } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { chromium } from "playwright";
import { getDocument, OPS } from "pdfjs-dist/legacy/build/pdf.mjs";
import * as hb from "harfbuzzjs";
import { decodePng } from "../lib/png.mjs";
import { serve } from "../lib/serve.mjs";
import { ROOT } from "../lib/root.mjs";
import { overWhite, pattern } from "./pattern.mjs";

const run = promisify(execFile);
const dir = await mkdtemp(path.join(tmpdir(), "mbt-map-print-"));
const MM_PER_POINT = 25.4 / 72;
/** Most of a vector page's map that may differ from its image by more than 64 levels (antialiasing of thin lines). */
const VECTOR_DIFFER = 0.001;

/** A tool's version, or null without it. */
const version = (tool, flag) => run(tool, [flag]).then((r) => (r.stdout || r.stderr).split("\n")[0].trim(), () => null);
const tools = { qpdf: await version("qpdf", "--version"), poppler: await version("pdftocairo", "-v") };

/** `qpdf --check`: "ok", or what it said. */
async function qpdf(file) {
  if (!tools.qpdf) return "skipped: no qpdf";
  return run("qpdf", ["--check", file]).then((r) => (/No syntax or stream encoding errors found/.test(r.stdout) && !r.stderr ? "ok" : r.stdout + r.stderr), (e) => `${e.stdout}${e.stderr}`);
}

/** The page pdf.js reads: its size in mm, the images it paints (RGB, opacity dropped) in order, how many paths it draws, and its text. */
async function read(bytes) {
  const task = getDocument({ data: new Uint8Array(bytes), verbosity: 0 });
  const doc = await task.promise;
  const page = await doc.getPage(1);
  const list = await page.getOperatorList();
  const images = [];
  let paths = 0;
  for (let i = 0; i < list.fnArray.length; i++) {
    if (list.fnArray[i] === OPS.constructPath) paths++;
    if (list.fnArray[i] !== OPS.paintImageXObject) continue;
    const image = await new Promise((resolve) => page.objs.get(list.argsArray[i][0], resolve));
    const step = image.data.length / (image.width * image.height);
    const rgb = new Uint8Array(image.width * image.height * 3);
    for (let p = 0; p < image.width * image.height; p++) rgb.set(image.data.subarray(p * step, p * step + 3), p * 3);
    images.push({ width: image.width, height: image.height, rgb, opacity: step === 4 });
  }
  const info = (await doc.getMetadata()).info;
  const [, , w, h] = page.view;
  // Each run of text: where its baseline starts from the page's top-left corner, its width and its size, in mm.
  const texts = (await page.getTextContent()).items.filter((item) => item.str).map((item) => ({ text: item.str, x: item.transform[4] * MM_PER_POINT, y: (h - item.transform[5]) * MM_PER_POINT, width: item.width * MM_PER_POINT, size: item.transform[0] * MM_PER_POINT }));
  const out = { pages: doc.numPages, width: w * MM_PER_POINT, height: h * MM_PER_POINT, images, paths, texts, title: info.Title ?? "", producer: info.Producer ?? "", created: info.CreationDate ?? "" };
  await task.destroy();
  return out;
}

/** poppler's rendering of the page at `dpi` (its cairo backend: Splash filters every image it draws), as RGBA. */
async function rendered(file, dpi) {
  const out = path.join(dir, `${path.basename(file)}-${dpi}`);
  await run("pdftocairo", ["-r", String(dpi), "-png", "-singlefile", file, out]);
  return decodePng(await readFile(`${out}.png`));
}

/** How many pixels of two RGB images differ by more than `levels` in a channel, and the mean difference. */
function compare(a, b, levels = 0) {
  if (a.length !== b.length) return { differ: -1 };
  let differ = 0;
  let sum = 0;
  for (let i = 0; i < a.length; i += 3) {
    const d = Math.max(Math.abs(a[i] - b[i]), Math.abs(a[i + 1] - b[i + 1]), Math.abs(a[i + 2] - b[i + 2]));
    if (d > levels) differ++;
    sum += d;
  }
  return { differ, mean: +(sum / (a.length / 3)).toFixed(3) };
}

const rgbOf = (png) => {
  const rgb = new Uint8Array(png.width * png.height * 3);
  for (let p = 0; p < png.width * png.height; p++) rgb.set(png.rgba.subarray(p * 4, p * 4 + 3), p * 3);
  return rgb;
};
/** The color poppler drew at (`x`, `y`) mm of a page rendered at `dpi`. */
const at = (png, dpi, x, y) => [...png.rgba.subarray((Math.floor((y / 25.4) * dpi) * png.width + Math.floor((x / 25.4) * dpi)) * 4).subarray(0, 3)];
const near = (a, b, e) => Math.abs(a - b) <= e;
/** Premultiplied RGBA's straight colors, as RGB (0 where clear). */
const straight = (rgba) => {
  const rgb = new Uint8Array((rgba.length / 4) * 3);
  for (let p = 0; p < rgba.length / 4; p++) {
    const a = rgba[p * 4 + 3];
    for (let c = 0; c < 3; c++) rgb[p * 3 + c] = a ? Math.min(255, Math.round((rgba[p * 4 + c] * 255) / a)) : 0;
  }
  return rgb;
};

const { server, origin } = await serve();
const browser = await chromium.launch({ args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
const page = await browser.newPage({ viewport: { width: 900, height: 700 } });
page.on("pageerror", (e) => console.log("pageerror", e.message));
page.on("console", (m) => m.type() === "error" && console.log("console", m.text()));
await page.goto(`${origin}/bench/print/index.html`);
await page.waitForFunction(() => window.__ready, null, { timeout: 120_000 });

const results = {};
let failed = 0;
const record = (name, ok, result) => {
  results[name] = { ok, ...result };
  if (!ok) failed++;
  console.log(ok ? "ok  " : "FAIL", name, JSON.stringify(result));
};

// The worker blends the engine's pixels over white as premultiplied ones (the canvas is): a globe with clear
// space around it, against its canvas as the browser blends it over white.
const seen = await page.evaluate((o) => window.__globe(o), origin);
const globe = Buffer.from(seen.pixels, "base64");
const shown = rgbOf({ width: 256, height: 256, rgba: Buffer.from(seen.shown, "base64") });
let clear = 0;
for (let i = 3; i < globe.length; i += 4) if (globe[i] === 0) clear++;
const blend = compare(overWhite(globe), shown, 2);
record("over white", clear > 10_000 && blend.differ < 50, { clear, ...blend });

// The worker alone: 701 x 503 pixels in parts of 256 (a last column and row narrower than the rest).
const [W, H] = [701, 503];
for (const format of ["flate", "jpeg", "overlay"]) {
  const premultiplied = pattern(W, H, format === "jpeg");
  const source = overWhite(premultiplied);
  const made = await page.evaluate(([w, h, f]) => window.__worker(w, h, 256, f), [W, H, format]);
  const bytes = Buffer.from(made.pdf, "base64");
  const file = path.join(dir, `worker-${format}.pdf`);
  await writeFile(file, bytes);
  const structure = await qpdf(file);
  const pdf = await read(bytes);
  const [image, text] = pdf.images;
  // An overlay holds straight colors under its opacity; drawn on the white page it matches the image on white to a level.
  const overlay = format === "overlay";
  // Clear pixels have no color to compare.
  if (overlay) for (let p = 0; p < W * H; p++) if (!premultiplied[p * 4 + 3]) image.rgb.fill(0, p * 3, p * 3 + 3);
  const pixels = compare(image.rgb, overlay ? straight(premultiplied) : source);
  const drawn = compare(rgbOf(await rendered(file, 72)).subarray(3 * 3), source.subarray(3 * 3), overlay ? 1 : 0);
  const exact = format !== "jpeg";
  const ok =
    structure === "ok" && pdf.pages === 1 && near(pdf.width, (W * 25.4) / 72, 1e-3) && near(pdf.height, (H * 25.4) / 72, 1e-3) && pdf.images.length === 2 &&
    image.width === W && image.height === H && image.opacity === overlay && (exact ? pixels.differ === 0 && drawn.differ === 0 : pixels.mean < 4 && drawn.mean < 4) &&
    text.width === 2 && text.height === 1 && text.opacity && [...text.rgb].join() === "10,20,30,10,20,30" &&
    pdf.title === "模様 pattern" && pdf.producer === "mbt-map" && pdf.created === "D:20261206000000Z" &&
    made.refused.length === 10 && made.refused.every((m) => m === "invalid arguments" || /^operation 0/.test(m));
  record(`worker ${format}`, ok, { bytes: bytes.length, stream: made.length, structure, embedded: pixels, poppler: drawn, refused: [...new Set(made.refused)] });
}

// Pages through `toPDF`. A4 with all its furniture, then A3 at 300 dpi stored both ways.
const legend = { items: [{ label: "公園 Park", color: "#2e7d32", outline: "#000" }, { label: "Road", shape: "line", color: "#d32f2f" }, { label: "Station", shape: "circle", color: "rgb(25, 118, 210)" }] };
const full = { paper: "A4", dpi: 150, scale: 10000, title: { text: "東京駅 Tokyo Station" }, attribution: { text: "地理院タイル (GSI Japan)" }, scaleBar: {}, northArrow: {}, legend };
// With a font: the strings it has every character of are text, the others stay images.
const FONTS = { Lato: "Lato-Regular.ttf", "M PLUS 1p": "MPLUS1p-Regular.ttf" };
const strings = ["東京駅 Tokyo Station", "地理院タイル (GSI Japan)", "200 m", "N", "公園 Park", "Road", "Station"];
const cases = {
  "A4 150 dpi, furniture": { spec: full, options: { date: new Date(Date.UTC(2026, 11, 6, 9, 30, 0)) } },
  "A4 150 dpi, text in Lato": { spec: full, options: { fontUrl: `/bench/fixtures/fonts/${FONTS.Lato}`, color: "#102030" }, font: "Lato", text: ["200 m", "N", "Road", "Station"] },
  "A4 150 dpi, text in M PLUS 1p": { spec: full, options: { fontUrl: `/bench/fixtures/fonts/${FONTS["M PLUS 1p"]}` }, font: "M PLUS 1p", text: strings },
  "A3 300 dpi": { spec: { paper: "A3", dpi: 300, scaleBar: {} }, options: {} },
  "A3 300 dpi, JPEG": { spec: { paper: "A3", dpi: 300, scaleBar: {} }, options: { image: "jpeg" } },
};
for (const [name, { spec, options, font, text }] of Object.entries(cases)) {
  const made = await page.evaluate(([s, o]) => window.__pdf(s, { ...o, date: o.date === undefined ? undefined : new Date(o.date) }), [spec, { ...options, date: options.date?.toISOString() }]);
  const bytes = Buffer.from(made.pdf, "base64");
  const file = path.join(dir, `${name.replaceAll(/[^A-Za-z0-9]+/g, "-")}.pdf`);
  await writeFile(file, bytes);
  const structure = await qpdf(file);
  const pdf = await read(bytes);
  const { layout } = made;
  const map = pdf.images[0];
  // The same page's map drawn again by `renderMap`: two drawings differ in a few antialiased pixels.
  const again = Buffer.from(await page.evaluate((s) => window.__pixels(s), spec), "base64");
  const jpeg = options.image === "jpeg";
  const pixels = compare(map.rgb, again, jpeg ? 255 : 0);
  let ok = made.type === "application/pdf" && made.printing === false && structure === "ok" && pdf.pages === 1 && near(pdf.width, layout.page.width, 1e-3) && near(pdf.height, layout.page.height, 1e-3) &&
    map.width === layout.pixels.width && map.height === layout.pixels.height && (jpeg ? pixels.mean < 4 : pixels.differ / (again.length / 3) < 1e-3);
  const result = { bytes: bytes.length, ms: Math.round(made.ms), structure, page: [+pdf.width.toFixed(2), +pdf.height.toFixed(2)], map: [map.width, map.height], images: pdf.images.length, paths: pdf.paths, againstRenderMap: pixels };
  if (font) {
    // pdf.js and poppler read the strings back; each is as wide as HarfBuzz's advances make it, and poppler's ink is on its line.
    const bytesOfFont = await readFile(path.join(ROOT, "bench/fixtures/fonts", FONTS[font]));
    const face = new hb.Face(new hb.Blob(bytesOfFont.buffer.slice(bytesOfFont.byteOffset, bytesOfFont.byteOffset + bytesOfFont.byteLength)));
    const measured = new hb.Font(face);
    const advance = (string) => Array.from(string, (c) => measured.glyphHAdvance(measured.nominalGlyph(c.codePointAt(0)))).reduce((a, b) => a + b, 0) / face.upem;
    const dpi = 300;
    const png = await rendered(file, dpi);
    const dark = (x, y) => png.rgba[(Math.round((y / 25.4) * dpi) * png.width + Math.round((x / 25.4) * dpi)) * 4] < 128;
    const inked = (t) => {
      let n = 0;
      for (let x = t.x; x < t.x + t.width; x += 0.05) for (let y = t.y - t.size * 0.75; y < t.y; y += 0.05) if (dark(x, y)) n++;
      return n;
    };
    const widths = pdf.texts.map((t) => Math.abs(t.width - advance(t.text) * t.size));
    const extracted = (await run("pdftotext", [file, "-"])).stdout;
    const listed = (await run("pdffonts", [file])).stdout.split("\n")[2] ?? "";
    const g = layout.legend;
    const road = pdf.texts.find((t) => t.text === "Road");
    ok = ok && [...pdf.texts.map((t) => t.text)].sort().join("|") === [...text].sort().join("|") && pdf.images.length === 1 + strings.length - text.length &&
      Math.max(...widths) < 0.01 && pdf.texts.every((t) => inked(t) > 20) && text.every((string) => extracted.includes(string)) &&
      /^[A-Z]{6}\+\S+\s+CID TrueType\s+Identity-H\s+yes\s+yes\s+yes/.test(listed) &&
      // The legend's second row: after the swatch, the baseline below the row's middle.
      near(road.x, g.x + 3 + 6 + 2, 1e-3) && road.y > g.y + 3 + 5 + 2.5 && road.y < g.y + 3 + 10;
    Object.assign(result, { texts: pdf.texts.map((t) => [t.text, +t.x.toFixed(2), +t.y.toFixed(2), +t.width.toFixed(2), +t.size.toFixed(2)]), widthError: Math.max(...widths), font: listed.replace(/\s+/g, " ").trim() });
  } else if (spec === full) {
    // What poppler draws where the layout puts things: the frame's line, the legend's swatches, the bar's first segment.
    const dpi = 300;
    const png = await rendered(file, dpi);
    const g = layout.legend;
    const f = layout.frame;
    const b = layout.scaleBar;
    const row = (i) => g.y + 3 + i * 5 + 2.5;
    const seen = {
      border: at(png, dpi, f.x + f.width / 2, f.y),
      park: at(png, dpi, g.x + 3 + 3, row(0)),
      road: at(png, dpi, g.x + 3 + 3, row(1)),
      station: at(png, dpi, g.x + 3 + 3, row(2)),
      legendPaper: at(png, dpi, g.x + 1, g.y + 1),
      barFirst: at(png, dpi, b.x + 1 + made.bar.width / 8, b.y + b.height - 1 - 0.8),
      barSecond: at(png, dpi, b.x + 1 + (made.bar.width * 3) / 8, b.y + b.height - 1 - 0.8),
      margin: at(png, dpi, 2, 2),
    };
    const want = { border: [0, 0, 0], park: [46, 125, 50], road: [211, 47, 47], station: [25, 118, 210], barFirst: [0, 0, 0], barSecond: [255, 255, 255], margin: [255, 255, 255] };
    const placed = Object.entries(want).every(([k, c]) => seen[k].every((v, i) => near(v, c[i], 2)));
    // Three legend labels, a title, an attribution, the bar's label and the arrow's N, each an image and its opacity.
    ok = ok && placed && pdf.images.length === 8 && pdf.images.slice(1).every((im) => im.opacity) && pdf.paths >= 12 && pdf.title === full.title.text && pdf.created === "D:20261206093000Z" &&
      made.scale === 10000 && made.bar.meters === 200 && seen.legendPaper.every((v) => v > 200);
    Object.assign(result, { seen, title: pdf.title, created: pdf.created });
  }
  record(name, ok, result);
}

// Vector pages: backgrounds, fills and lines as paths, the other layers an overlay image.
const crop = (png, rect, dpi, w, h) => {
  const [x0, y0] = [Math.round((rect.x / 25.4) * dpi), Math.round((rect.y / 25.4) * dpi)];
  const rgb = new Uint8Array(w * h * 3);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) rgb.set(png.rgba.subarray(((y0 + y) * png.width + x0 + x) * 4, ((y0 + y) * png.width + x0 + x) * 4 + 3), (y * w + x) * 3);
  return rgb;
};
{
  const spec = { paper: "A4", dpi: 150, scale: 10000 };
  const made = await page.evaluate((s) => window.__pdf(s, { vector: true, border: 0 }), spec);
  const bytes = Buffer.from(made.pdf, "base64");
  const file = path.join(dir, "vector.pdf");
  await writeFile(file, bytes);
  const structure = await qpdf(file);
  const pdf = await read(bytes);
  const { layout } = made;
  const { width, height } = layout.pixels;
  // Against the same page's map drawn as an image: lines antialiased apart, the labels the same.
  const again = Buffer.from(await page.evaluate((s) => window.__pixels(s), spec), "base64");
  const drawn = crop(await rendered(file, spec.dpi), layout.frame, spec.dpi, width, height);
  const pixels = compare(drawn, again, 64);
  const share = pixels.differ / (width * height);
  const ok = structure === "ok" && pdf.images.length === 1 && pdf.images[0].opacity && pdf.paths > 1000 && share < VECTOR_DIFFER;
  record("A4 150 dpi, vector", ok, { bytes: bytes.length, ms: Math.round(made.ms), structure, images: pdf.images.length, paths: pdf.paths, againstRenderMap: { ...pixels, share: +share.toFixed(5) } });
}
// A3 at 300 dpi as paths: size and time are a measurement.
{
  const made = await page.evaluate((s) => window.__pdf(s, { vector: true }), { paper: "A3", dpi: 300, scaleBar: {} });
  const bytes = Buffer.from(made.pdf, "base64");
  const file = path.join(dir, "vector-A3.pdf");
  await writeFile(file, bytes);
  const structure = await qpdf(file);
  const pdf = await read(bytes);
  record("A3 300 dpi, vector", structure === "ok" && pdf.paths > 1000, { bytes: bytes.length, ms: Math.round(made.ms), structure, images: pdf.images.length, paths: pdf.paths });
}
// Seams: one polygon over every tile of a black background, turned and at a zoom whose tile edges fall inside pixels.
{
  const land = { type: "Feature", properties: {}, geometry: { type: "Polygon", coordinates: [[[-170, -80], [170, -80], [170, 80], [-170, 80], [-170, -80]]] } };
  const style = (color) => ({ version: 8, sources: { land: { type: "geojson", data: land } }, layers: [{ id: "sea", type: "background", paint: { "background-color": "#000" } }, { id: "land", type: "fill", source: "land", paint: { "fill-color": color } }] });
  const view = { center: [139.7671, 35.6812], zoom: 14.37, bearing: 17 };
  const spec = { paper: "A5", dpi: 150, title: null, attribution: null };
  // A see-through layer's tiles meet exactly (grown, they would overlap twice as dark): viewers that antialias each path leave faint lines there.
  for (const [name, color, want, most] of [["opaque", "#fff", 255, 0], ["see-through", "rgba(255, 255, 255, 0.5)", 128, 20]]) {
    const made = await page.evaluate(([s, own]) => window.__pdf(s, { vector: true, border: 0 }, own), [spec, { style: style(color), view }]);
    const bytes = Buffer.from(made.pdf, "base64");
    const file = path.join(dir, `seams-${name}.pdf`);
    await writeFile(file, bytes);
    const f = made.layout.frame;
    // Inside the frame by a millimeter, every pixel the land's color.
    const inner = { x: f.x + 1, y: f.y + 1 };
    const [w, h] = [Math.floor(((f.width - 2) / 25.4) * spec.dpi), Math.floor(((f.height - 2) / 25.4) * spec.dpi)];
    const rgb = crop(await rendered(file, spec.dpi), inner, spec.dpi, w, h);
    let [off, worst] = [0, 0];
    for (let i = 0; i < rgb.length; i += 3) {
      const d = Math.abs(rgb[i] - want);
      if (d > 2) off++;
      worst = Math.max(worst, d);
    }
    const pdf = await read(bytes);
    record(`vector seams, ${name}`, (await qpdf(file)) === "ok" && pdf.paths > 4 && (most ? worst <= most : off === 0), { paths: pdf.paths, off, worst, pixels: w * h });
  }
  const refused = await page.evaluate(([s, own]) => window.__pdf(s, { vector: true }, own).then(() => "made", (e) => e.message), [spec, { style: style("#fff"), view: { ...view, pitch: 30 } }]);
  record("vector refuses a tilted map", refused === "mbt-map: a vector page needs a flat map: the map is tilted", { refused });
}

await browser.close();
server.close();
if (process.argv.includes("--keep")) console.log(`the PDFs are in ${dir}`);
else await rm(dir, { recursive: true });
const env = { browser: `chromium ${browser.version()}`, node: process.version, pdfjs: "6.5.438", ...tools };
await writeFile(path.join(ROOT, "bench/results/print-golden.json"), JSON.stringify({ env, failed, results }, null, 2) + "\n");
console.log(`print:golden ${failed} failed`);
if (failed) process.exit(1);
