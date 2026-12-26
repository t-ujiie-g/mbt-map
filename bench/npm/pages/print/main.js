// A map and a print controller for the pack test's print check. `__image(options)` draws the page's map
// through `renderMap` into a canvas, part by part, and `__screen(ratio)` the screen's map through `toBlob`;
// `__differ` counts the pixels where two such canvases are more than `levels` apart in a channel; `__pdf` (with `tiny`, the text in bench/print/tiny-font.mjs).
import { Map } from "mbt-map";
import { createPrint } from "mbt-map/print";
import { tinyFont } from "../../../print/tiny-font.mjs";

const map = new Map({ container: "map", style: "/bench/pages/basic/style.json", center: [139.7671, 35.6812], zoom: 14.5, bearing: 20 });
map.on("error", (e) => console.error(e.error));
// A page whose map is the screen's 800 x 600 CSS pixels, at twice the screen's resolution.
const print = createPrint(map, { paper: [(800 / 96) * 25.4, (600 / 96) * 25.4], margin: 0, dpi: 192 });

window.__map = map;
window.__print = print;
window.__image = async (options) => {
  const { width, height } = print.state.layout.pixels;
  const canvas = Object.assign(document.createElement("canvas"), { width, height });
  const ctx = canvas.getContext("2d");
  const parts = [];
  const progress = [];
  const size = await print.renderMap((rgba, x, y, w, h) => {
    parts.push([x, y, w, h]);
    progress.push(print.state.printing);
    ctx.putImageData(new ImageData(rgba, w, h), x, y);
  }, options);
  return { canvas, size, parts, progress };
};
window.__screen = async (ratio) => {
  const bitmap = await createImageBitmap(await map.toBlob({ pixelRatio: ratio }));
  const canvas = Object.assign(document.createElement("canvas"), { width: bitmap.width, height: bitmap.height });
  canvas.getContext("2d").drawImage(bitmap, 0, 0);
  return canvas;
};
window.__differ = (a, b, levels) => {
  if (a.width !== b.width || a.height !== b.height) return -1;
  const [p, q] = [a, b].map((c) => c.getContext("2d").getImageData(0, 0, c.width, c.height).data);
  let n = 0;
  for (let i = 0; i < p.length; i += 4) if (Math.abs(p[i] - q[i]) > levels || Math.abs(p[i + 1] - q[i + 1]) > levels || Math.abs(p[i + 2] - q[i + 2]) > levels) n++;
  return n;
};
// The page's PDF as the facts the check reads off it: its size, how it starts and ends, and its dictionaries' text.
window.__pdf = async ({ tiny, exclude, ...options }) => {
  const blob = await (exclude ? createPrint(map, { ...print.state.page, exclude }) : print).toPDF(tiny ? { ...options, font: tinyFont() } : options);
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let text = "";
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
  return {
    type: blob.type,
    size: blob.size,
    head: text.slice(0, 8),
    tail: text.slice(-6),
    objects: text.match(/\d+ 0 obj\n/g).length,
    images: text.match(/\/Width \d+ \/Height \d+ \/ColorSpace \/Device(RGB|Gray) \/BitsPerComponent 8 \/Filter \/(Flate|DCT)Decode/g),
    box: text.match(/\/MediaBox \[([^\]]*)\]/)[1].trim(),
    fonts: text.match(/\/BaseFont \/[A-Z]{6}\+[A-Za-z0-9-]+/g),
    widths: text.match(/\/W \[0 \[([^\]]*)\]\]/)?.[1].trim(),
    characters: text.match(/<[0-9A-F]{4}> <[0-9A-F]{4,8}>(?=\n(?!endcodespacerange))/g)?.map((m) => String.fromCharCode(parseInt(m.slice(8, 12), 16))).join(""),
    title: /\/Title <FEFF/.test(text),
    titleHex: text.match(/\/Title <([0-9A-F]+)>/)?.[1],
    dated: /\/CreationDate/.test(text),
  };
};
map.once("load").then(() => {
  window.__loaded = performance.now();
});
