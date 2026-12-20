// The page of bench/print/golden.mjs: a map, `__pdf` (a page's PDF through `createPrint`, its text in the font at `fontUrl` if any), `__pixels` (the same
// page's map through `renderMap`, over white), `__worker` (bench/print/pattern.mjs through the print worker
// alone, as an image on white or an overlay) and `__globe` (a globe on screen and its pixels).
import { Map } from "/npm/dist/index.js";
import { createPrint } from "/npm/dist/print.js";
import { overWhite, pattern } from "./pattern.mjs";

const style = JSON.parse((await (await fetch("/bench/pages/basic/style.json")).text()).replaceAll('"/bench/', `"${location.origin}/bench/`));
const map = new Map({ container: "map", style, center: [139.7671, 35.6812], zoom: 14.5, bearing: 20 });

const base64 = (bytes) => {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
  return btoa(s);
};

// A map of its own (800 x 600, off the page) for `__pdf` and `__pixels`, given `style` and a camera.
const other = (style, view) => {
  const box = document.createElement("div");
  box.style.cssText = "position:fixed;left:-2000px;top:0;width:800px;height:600px";
  document.body.append(box);
  const m = new Map({ container: box, style, ...view, interactive: false, attributionControl: false });
  return new Promise((resolve) => m.once("idle", () => resolve(m)));
};
const done = (m) => m !== map && (m.getContainer().remove(), m.remove());

window.__pdf = async (pageOptions, { fontUrl, ...pdfOptions }, own) => {
  if (fontUrl) pdfOptions.font = await (await fetch(fontUrl)).arrayBuffer();
  const on = own ? await other(own.style, own.view) : map;
  const print = createPrint(on, pageOptions);
  try {
    return await made(print, pdfOptions);
  } finally {
    done(on);
  }
};

async function made(print, pdfOptions) {
  const started = performance.now();
  const blob = await print.toPDF(pdfOptions);
  const ms = performance.now() - started;
  const { layout, scale, bar, printing } = print.state;
  print.destroy();
  return { pdf: base64(new Uint8Array(await blob.arrayBuffer())), type: blob.type, ms, layout, scale, bar, printing };
}

window.__pixels = async (pageOptions, own) => {
  const on = own ? await other(own.style, own.view) : map;
  const print = createPrint(on, pageOptions);
  const { width, height } = print.state.layout.pixels;
  const rgba = new Uint8Array(width * height * 4);
  await print.renderMap((part, x, y, w, h) => {
    for (let row = 0; row < h; row++) rgba.set(part.subarray(row * w * 4, (row + 1) * w * 4), ((y + row) * width + x) * 4);
  }, { maxSize: 1024 });
  print.destroy();
  done(on);
  return base64(overWhite(rgba));
};

window.__worker = async (width, height, side, format) => {
  const worker = new Worker("/npm/dist/print-worker.js", { type: "module" });
  let next = 0;
  const call = (op, args = {}, transfer = []) => new Promise((resolve, reject) => {
    const id = next++;
    const on = (e) => {
      if (e.data?.id !== id) return;
      worker.removeEventListener("message", on);
      if (e.data.error) reject(new Error(e.data.error));
      else resolve(e.data.value);
    };
    worker.addEventListener("message", on);
    worker.postMessage({ type: "call", id, op, ...args }, transfer);
  });
  worker.postMessage({ type: "init", wasm: new URL("/npm/dist/print.wasm", location.href).href });
  const refused = [];
  const refuse = (op, args) => call(op, args).then(() => refused.push(`${op} accepted`), (e) => refused.push(e.message));
  await call("begin");
  await refuse("part", { rgba: new ArrayBuffer(4), x: 0, y: 0, width: 1, height: 1 });
  await refuse("image", { width: 0, height: 1, format: "flate" });
  await refuse("image", { width: 100_000, height: 100_000, format: "flate" });
  await refuse("image", { width: 1, height: 1, format: "png" });
  await refuse("finish", { width: 100, height: 100, ops: new Float64Array([99]).buffer });
  await refuse("image", { width: 1, height: 1, format: "jpeg", overlay: true });
  const rgba = pattern(width, height, format === "jpeg");
  const overlay = format === "overlay";
  const image = await call("image", { width, height, format: overlay ? "flate" : format, overlay, quality: 0.95 });
  await refuse("part", { rgba: new ArrayBuffer(16), x: 1, y: 0, width: 2, height: 2 });
  await refuse("part", { rgba: new ArrayBuffer(15), x: 0, y: 0, width: 2, height: 2 });
  await refuse("end", {});
  for (let y = 0; y < height; y += side) {
    for (let x = 0; x < width; x += side) {
      const [w, h] = [Math.min(side, width - x), Math.min(side, height - y)];
      const part = new Uint8Array(w * h * 4);
      for (let row = 0; row < h; row++) part.set(rgba.subarray(((y + row) * width + x) * 4, ((y + row) * width + x + w) * 4), row * w * 4);
      await call("part", { rgba: part.buffer, x, y, width: w, height: h }, [part.buffer]);
    }
  }
  const length = await call("end");
  await refuse("mask", { width: 2, height: 2, alpha: new ArrayBuffer(3), color: [0, 0, 0] });
  const mask = await call("mask", { width: 2, height: 1, alpha: new Uint8Array([255, 64]).buffer, color: [10, 20, 30] });
  // A page of a point a pixel, the image over all of it and the two-pixel image in its top-left corner.
  const [pw, ph] = [(width * 25.4) / 72, (height * 25.4) / 72];
  const ops = new Float64Array([8, image, 0, 0, pw, ph, 8, mask, 0, 0, (2 * 25.4) / 72, 25.4 / 72]);
  const blob = await call("finish", { width: pw, height: ph, ops: ops.buffer, title: "模様 pattern", date: "D:20261206000000Z" });
  worker.terminate();
  return { pdf: base64(new Uint8Array(await blob.arrayBuffer())), length, refused };
};

// A globe's pixels as the engine gives them, and its canvas as the browser blends it over white.
window.__globe = async (origin) => {
  const box = document.createElement("div");
  box.style.cssText = "position:fixed;left:-1000px;top:0;width:256px;height:256px";
  document.body.append(box);
  const m = new Map({
    container: box,
    center: [139.7671, 35.6812],
    zoom: 0.5,
    interactive: false,
    attributionControl: false,
    style: {
      version: 8,
      projection: { type: "globe" },
      sky: { "atmosphere-blend": 0.8 },
      sources: { world: { type: "raster", tiles: [`${origin}/bench/fixtures/gsi-std-world/{z}/{x}/{y}.png`], tileSize: 256, maxzoom: 3 } },
      layers: [{ id: "world", type: "raster", source: "world" }],
    },
  });
  let pixels;
  await m.toPixels({ pixelRatio: 1 }, (rgba) => (pixels = new Uint8Array(rgba)));
  // The canvas as the browser blends it, read in the task that drew it.
  const ctx = Object.assign(document.createElement("canvas"), { width: 256, height: 256 }).getContext("2d");
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, 256, 256);
  m.triggerRepaint();
  await m.once("render");
  ctx.drawImage(m.getCanvas(), 0, 0, 256, 256);
  const shown = ctx.getImageData(0, 0, 256, 256).data;
  m.remove();
  box.remove();
  return { pixels: base64(pixels), shown: base64(new Uint8Array(shown.buffer)), ratio: devicePixelRatio };
};

await map.once("load");
window.__ready = true;
