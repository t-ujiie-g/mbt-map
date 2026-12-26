// The print worker: it compresses a page's images as they come and puts the PDF together around
// the wasm-gc build of `pdf_worker`; messages are in docs/dev/FORMATS.md ("Print worker messages").

import { writeInput } from "../../wasmio/js/host.mjs";
import { MAX_PRINT_PIXELS } from "../../npm/src/print/layout.ts";

/** Most pixels of an image of text. */
const MAX_MASK_PIXELS = 16_000_000;
/** Longest text looked up in the page's font at once, in UTF-16 code units. */
const MAX_TEXT = 10_000;
/** `@pdf.ImageKind` as `document` (pdf_worker/pdf.mbt) reads it. */
const [RGB, GRAY, JPEG] = [0, 1, 2];
/** Widest and tallest image, `MAX_IMAGE_SIDE` of pdf/document.mbt. */
const MAX_IMAGE_SIDE = 1 << 20;

const decoder = new TextDecoder();
let wasm = null;
let ready = null;
/** The page's images so far: `{width, height, kind, blob, mask}`. */
let images = [];
/** The image whose parts are arriving, or null. */
let open = null;

// The bytes an export wrote, or the error it reported (-2: out of memory, else minus a message length).
function output(n) {
  if (n === -2) throw new Error("out of memory");
  const at = wasm.output_addr();
  if (n < 0) throw new Error(decoder.decode(new Uint8Array(wasm.memory.buffer, at, -n)));
  return new Uint8Array(wasm.memory.buffer.slice(at, at + n));
}

function check(ok) {
  if (!ok) throw new Error("invalid arguments");
}
const isSize = (v, max) => Number.isInteger(v) && v >= 1 && v <= max;

function deflated(bytes) {
  return new Response(new Blob([bytes]).stream().pipeThrough(new CompressionStream("deflate"))).blob();
}

// Premultiplied RGBA over white, in place: the map's canvas is premultiplied and paper is white.
function onWhite(rgba) {
  for (let i = 0; i < rgba.length; i += 4) {
    const rest = 255 - rgba[i + 3];
    rgba[i] = Math.min(255, rgba[i] + rest);
    rgba[i + 1] = Math.min(255, rgba[i + 1] + rest);
    rgba[i + 2] = Math.min(255, rgba[i + 2] + rest);
    rgba[i + 3] = 255;
  }
}

const strings = (a) => Array.isArray(a) && a.every((s) => typeof s === "string");

// The paths of the layers `ids` names in `vectors` ("Print vectors" of tiles, and the style's layer ids by index), layer by layer.
function paths(ids, { layers, tiles }) {
  check(strings(ids) && strings(layers) && Array.isArray(tiles));
  const out = [];
  for (const id of ids) {
    const index = layers.indexOf(id);
    for (const buffer of index < 0 ? [] : tiles) {
      check(buffer instanceof ArrayBuffer && buffer.byteLength % 8 === 0);
      const t = new Float64Array(buffer);
      for (let i = 0; i < t.length; ) {
        const n = t[i + 1];
        check(Number.isInteger(n) && n >= 0 && i + 2 + n <= t.length);
        if (t[i] === index) out.push(t.subarray(i + 2, i + 2 + n));
        i += 2 + n;
      }
    }
  }
  return out;
}

const OPS = {
  begin() {
    open?.abort();
    open = null;
    images = [];
    wasm.no_font();
  },

  // Takes a TrueType font file as the page's font; its units per em, ascent, descent and capital height.
  font({ font }) {
    check(font instanceof ArrayBuffer && font.byteLength > 0);
    writeInput(wasm, [new Uint8Array(font)], "the font");
    const [unitsPerEm, ascent, descent, capHeight] = new Int32Array(output(wasm.font()).buffer);
    return { unitsPerEm, ascent, descent, capHeight };
  },

  // `text` in the page's font: an Int32Array's buffer of a glyph (0: not to be drawn from the font) and an advance a character.
  measure({ text }) {
    check(typeof text === "string" && text.length <= MAX_TEXT);
    writeInput(wasm, [new Uint8Array(Float64Array.from({ length: text.length }, (_, i) => text.charCodeAt(i)).buffer)], "the text");
    return output(wasm.measure()).buffer;
  },

  // Starts an image whose parts follow; its place among the page's images. An `overlay` keeps
  // its opacity (a soft mask) instead of lying on white.
  image({ width, height, format, quality, overlay = false }) {
    check(!open && isSize(width, MAX_IMAGE_SIDE) && isSize(height, MAX_IMAGE_SIDE) && width * height <= MAX_PRINT_PIXELS);
    check(format === "flate" || format === "jpeg");
    check(quality === undefined || (typeof quality === "number" && quality >= 0 && quality <= 1));
    check(overlay === false || (overlay === true && format === "flate"));
    const state = { width, height, overlay, x: 0, y: 0, rows: 0, band: null, alphas: null };
    if (format === "jpeg") {
      if (typeof OffscreenCanvas === "undefined") throw new Error("JPEG needs OffscreenCanvas in a worker");
      const canvas = new OffscreenCanvas(width, height);
      const ctx = canvas.getContext("2d");
      if (!ctx) throw new Error(`no canvas for a ${width} x ${height} JPEG`);
      open = {
        ...state,
        put: (rgba, x, y, w, h) => ctx.putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer), w, h), x, y),
        row: () => {},
        async close() {
          const blob = await canvas.convertToBlob({ type: "image/jpeg", quality });
          const head = new Uint8Array(await blob.slice(0, 2).arrayBuffer());
          if (blob.type !== "image/jpeg" || head[0] !== 0xff || head[1] !== 0xd8) throw new Error("the browser made no JPEG");
          return { kind: JPEG, blob };
        },
        abort() {},
      };
    } else {
      const compressor = () => {
        const stream = new CompressionStream("deflate");
        const blob = new Response(stream.readable).blob();
        blob.catch(() => {});
        return { writer: stream.writable.getWriter(), blob };
      };
      const color = compressor();
      const opacity = overlay ? compressor() : null;
      const streams = opacity ? [color, opacity] : [color];
      open = {
        ...state,
        put(rgba, x, y, w, h) {
          if (x === 0) {
            this.band = new Uint8Array(width * h * 3);
            if (overlay) this.alphas = new Uint8Array(width * h);
          }
          for (let row = 0; row < h; row++) {
            let at = row * width + x;
            for (let i = row * w * 4, end = i + w * 4; i < end; i += 4, at++) {
              const a = rgba[i + 3];
              // Straight colors under the mask: the canvas's are premultiplied.
              const straight = (c) => (overlay ? (a ? Math.min(255, Math.round((c * 255) / a)) : 0) : c);
              this.band[at * 3] = straight(rgba[i]);
              this.band[at * 3 + 1] = straight(rgba[i + 1]);
              this.band[at * 3 + 2] = straight(rgba[i + 2]);
              if (overlay) this.alphas[at] = a;
            }
          }
        },
        // Resolves once the compressors took the rows, which keeps the page from drawing ahead of them.
        row() {
          return Promise.all([color.writer.write(this.band), opacity?.writer.write(this.alphas)]);
        },
        async close() {
          await Promise.all(streams.map((c) => c.writer.close()));
          return { kind: RGB, blob: await color.blob, mask: opacity && (await opacity.blob) };
        },
        abort() {
          for (const c of streams) c.writer.abort().catch(() => {});
        },
      };
    }
    return images.length;
  },

  // A part of the open image as premultiplied RGBA: rows of parts from the top, left to right in a row.
  async part({ rgba, x, y, width, height }) {
    const im = open;
    check(im && rgba instanceof ArrayBuffer && isSize(width, im.width) && isSize(height, im.height) && rgba.byteLength === width * height * 4);
    check(x === im.x && y === im.y && x + width <= im.width && y + height <= im.height && (x === 0 || height === im.rows));
    const pixels = new Uint8Array(rgba);
    if (!im.overlay) onWhite(pixels);
    if (x === 0) im.rows = height;
    im.put(pixels, x, y, width, height);
    im.x = x + width;
    if (im.x === im.width) {
      im.x = 0;
      im.y += height;
      await im.row();
    }
  },

  // Ends the open image; its stream's length in bytes.
  async end() {
    const im = open;
    check(im && im.x === 0 && im.y === im.height);
    open = null;
    const { kind, blob, mask } = await im.close();
    images.push({ width: im.width, height: im.height, kind, blob, mask: mask ? images.length + 1 : -1 });
    if (mask) images.push({ width: im.width, height: im.height, kind: GRAY, blob: mask, mask: -1 });
    return blob.size;
  },

  // An image of one color whose opacity is `alpha`, a byte per pixel (text drawn by the page); its place.
  async mask({ width, height, alpha, color }) {
    check(!open && isSize(width, MAX_IMAGE_SIDE) && isSize(height, MAX_IMAGE_SIDE) && width * height <= MAX_MASK_PIXELS);
    check(alpha instanceof ArrayBuffer && alpha.byteLength === width * height);
    check(Array.isArray(color) && color.length === 3 && color.every((c) => Number.isInteger(c) && c >= 0 && c <= 255));
    const flat = new Uint8Array(width * height * 3);
    for (let i = 0; i < flat.length; i += 3) flat.set(color, i);
    const [base, opacity] = await Promise.all([deflated(flat), deflated(new Uint8Array(alpha))]);
    images.push({ width, height, kind: RGB, blob: base, mask: images.length + 1 }, { width, height, kind: GRAY, blob: opacity, mask: -1 });
    return images.length - 2;
  },

  // The PDF of a `width` x `height` mm page drawn by `ops` (a display list, or its pieces: numbers,
  // and the ids of layers whose paths in `vectors` go there) over the images so far.
  async finish({ width, height, ops, vectors = { layers: [], tiles: [] }, title = "", date = "" }) {
    check(!open && typeof width === "number" && typeof height === "number" && typeof title === "string" && typeof date === "string");
    const pieces = (Array.isArray(ops) ? ops : [ops]).map((p) => (p instanceof ArrayBuffer && p.byteLength % 8 === 0 ? [new Float64Array(p)] : paths(p, vectors)));
    const chunks = pieces.flat();
    const list = new Float64Array(chunks.reduce((n, p) => n + p.length, 1));
    list[0] = height;
    let at = 1;
    for (const p of chunks) (list.set(p, at), (at += p.length));
    writeInput(wasm, [new Uint8Array(list.buffer)], "the page");
    const content = await deflated(output(wasm.content(images.length)));
    const file = output(wasm.font_file());
    const font = file.length ? await deflated(file) : null;
    const codes = (s) => [s.length, ...Array.from({ length: s.length }, (_, i) => s.charCodeAt(i))];
    const numbers = [width, height, content.size, 1, images.length, ...images.flatMap((im) => [im.width, im.height, im.kind, im.blob.size, im.mask]), ...codes(title), ...codes(date), font ? font.size : -1];
    writeInput(wasm, [new Uint8Array(new Float64Array(numbers).buffer)], "the document");
    const out = output(wasm.document());
    const head = new DataView(out.buffer);
    const streams = [content, ...images.map((im) => im.blob), ...(font ? [font] : [])];
    check(head.getUint32(0, true) === streams.length);
    const frame = out.subarray(4 + 4 * streams.length);
    const parts = [];
    let from = 0;
    streams.forEach((stream, i) => {
      const at = head.getUint32(4 + 4 * i, true);
      parts.push(frame.subarray(from, at), stream);
      from = at;
    });
    parts.push(frame.subarray(from));
    images = [];
    return new Blob(parts, { type: "application/pdf" });
  },
};

// Calls are answered in the order they came: a part waits for the one before it.
let queue = Promise.resolve();

onmessage = (e) => {
  const msg = e.data;
  if (msg?.type === "init" && !ready && typeof msg.wasm === "string") {
    ready = WebAssembly.instantiateStreaming(fetch(msg.wasm), {}).then(({ instance }) => {
      wasm = instance.exports;
    });
  } else if (msg?.type === "call" && ready && Number.isInteger(msg.id) && Object.hasOwn(OPS, msg.op)) {
    queue = queue.then(async () => {
      try {
        await ready;
        postMessage({ type: "result", id: msg.id, value: await OPS[msg.op](msg) });
      } catch (err) {
        postMessage({ type: "result", id: msg.id, error: String(err?.message ?? err) });
      }
    });
  } else if (msg?.type === "call" && Number.isInteger(msg.id)) {
    postMessage({ type: "result", id: msg.id, error: "unknown call" });
  }
};
