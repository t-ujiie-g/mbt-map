// `toPDF` of `mbt-map/print`, loaded with its first call: it sends the map's image and the page's
// texts to the print worker and has it write the file (docs/dev/FORMATS.md "Print worker messages").
import type { StyleSpecification } from "../index";
import type { PdfOptions, PrintPart } from "../print.ts";
import { MM_PER_INCH, type PageLayout, type PageSpec, type ScaleBar } from "./layout.ts";
import { drawPage, LINE_HEIGHT, type Color, type MapPart, type PageFont, type TextImage } from "./page.ts";
import { flatOnly, planMap, type PlanLayer } from "./plan.ts";
import { wasmUrl } from "../urls.ts";
import { WorkerClient } from "../worker-client.ts";

const client = new WorkerClient("print");
/** Most UTF-16 code units of a document's title (`MAX_TITLE` of pdf/document.mbt). */
const MAX_TITLE = 1000;
/** Most glyphs of one text (`MAX_TEXT_GLYPHS` of pdf/content.mbt). */
const MAX_TEXT_GLYPHS = 4096;
/** Text is drawn at the page's resolution, within these. */
const [MIN_TEXT_DPI, MAX_TEXT_DPI] = [300, 600];

export function terminate(): void {
  client.terminate();
}

/** A CSS color's red, green, blue and opacity, each 0 to 1, as a 2D canvas reads it (see-through colors to a level or two). */
function cssColor(ctx: CanvasRenderingContext2D, css: string): Color {
  ctx.canvas.width = ctx.canvas.height = 1;
  ctx.fillStyle = "#000";
  ctx.fillStyle = css;
  ctx.fillRect(0, 0, 1, 1);
  const [r, g, b, a] = ctx.getImageData(0, 0, 1, 1).data;
  return [r / 255, g / 255, b / 255, a / 255];
}

/**
 * What a print draws with: the style printed, the map's pitch, `render` (the map, or only the
 * `layers` named, in parts) and `vectors` (the print display lists of the fill and line `layers`
 * named, placed on the page by `place`, from CSS px of the frame to mm).
 */
export interface PrintPages {
  style: StyleSpecification;
  pitch: number;
  render(part: PrintPart, maxSize?: number, layers?: string[]): Promise<{ width: number; height: number }>;
  vectors(layers: string[], place: number[], grow: number): Promise<{ layers: string[]; tiles: ArrayBuffer[] }>;
}

/** The PDF of a page, its map drawn by `pages`. */
export async function writePdf(content: { page: PageSpec; layout: PageLayout; bar: ScaleBar | null; bearing: number }, options: PdfOptions, pages: PrintPages): Promise<Blob> {
  const { page, layout } = content;
  const why = options.vector ? flatOnly(pages.style, pages.pitch) : "";
  if (why) throw new Error(`mbt-map: a vector page needs a flat map: ${why}`);
  const { image = "flate", quality = 0.9, fontFamily = "sans-serif", border = 0.25, date = new Date() } = options;
  client.start(options.workerUrl, new URL("./print-worker.js", import.meta.url), (base) => ({
    wasm: wasmUrl(options.wasmUrl ?? new URL("./print.wasm", import.meta.url), base),
  }));
  await client.call("begin", {});
  let face: { unitsPerEm: number; ascent: number; descent: number } | null = null;
  if (options.font) {
    // A copy goes to the worker: the caller keeps its bytes.
    const f = options.font;
    const bytes = (ArrayBuffer.isView(f) ? new Uint8Array(f.buffer, f.byteOffset, f.byteLength) : new Uint8Array(f)).slice().buffer;
    face = await client.call("font", { font: bytes }, [bytes]);
  }
  const canvas = document.createElement("canvas");
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) throw new Error("mbt-map: no 2D canvas for the page's text");
  // The map's image of `layers` (all without), an overlay over what is under it.
  const drawn = async (layers?: string[]) => {
    const at = await client.call<number>("image", { ...layout.pixels, format: layers ? "flate" : image, quality, overlay: !!layers });
    await pages.render((rgba, x, y, width, height) => client.call("part", { rgba: rgba.buffer, x, y, width, height }, [rgba.buffer]), options.maxSize ?? 1024, layers);
    await client.call("end", {});
    return at;
  };
  let map: number | MapPart[];
  let vectors: { layers: string[]; tiles: ArrayBuffer[] } | undefined;
  if (options.vector) {
    const runs = planMap(pages.style.layers as PlanLayer[]);
    const paths = runs.flatMap((r) => (r.raster ? [] : r.layers.filter((l) => l.type !== "background").map((l) => l.id)));
    if (paths.length) {
      const f = layout.frame;
      // A CSS px of the frame on paper, and half a device pixel in CSS px (opaque layers reach that far past their tiles).
      vectors = await pages.vectors(paths, [f.width / layout.css.width, 0, 0, f.height / layout.css.height, f.x, f.y], 0.5 / layout.ratio);
    }
    map = [];
    for (const run of runs) {
      if (run.raster) {
        map.push({ image: await drawn(run.layers.map((l) => l.id)) });
        continue;
      }
      for (const l of run.layers) {
        const last = map.at(-1);
        if (l.type === "background") {
          const paint = l.paint ?? {};
          const [r, g, b, a] = cssColor(ctx, (paint["background-color"] as string | undefined) ?? "#000");
          map.push({ color: [r, g, b, a * ((paint["background-opacity"] as number | undefined) ?? 1)] });
        } else if (last && "layers" in last) last.layers.push(l.id);
        else map.push({ layers: [l.id] });
      }
    }
  } else {
    map = await drawn();
  }
  const inked = cssColor(ctx, options.color ?? "#000");
  const ink = inked.slice(0, 3).map((c) => Math.round(c * 255));
  const perMm = Math.min(MAX_TEXT_DPI, Math.max(MIN_TEXT_DPI, layout.dpi)) / MM_PER_INCH;
  // A string `size` mm high as an image of its opacity, shrunk to fit `maxWidth` mm.
  const text = async (string: string, size: number, maxWidth: number): Promise<TextImage> => {
    let px = Math.max(1, size * perMm);
    const font = () => `${px}px ${fontFamily}`;
    await document.fonts.load(font(), string).catch(() => {});
    ctx.font = font();
    const wide = ctx.measureText(string).width;
    if (wide > maxWidth * perMm) px *= (maxWidth * perMm) / wide;
    ctx.font = font();
    canvas.width = Math.max(1, Math.min(Math.ceil(maxWidth * perMm), Math.ceil(ctx.measureText(string).width)));
    canvas.height = Math.max(1, Math.ceil(px * LINE_HEIGHT));
    ctx.font = font();
    ctx.textBaseline = "middle";
    ctx.fillStyle = "#000";
    ctx.fillText(string, 0, canvas.height / 2);
    const rgba = ctx.getImageData(0, 0, canvas.width, canvas.height).data;
    const alpha = new Uint8Array(rgba.length / 4);
    for (let i = 0; i < alpha.length; i++) alpha[i] = rgba[i * 4 + 3];
    const at = await client.call<number>("mask", { width: canvas.width, height: canvas.height, alpha: alpha.buffer, color: ink }, [alpha.buffer]);
    return { image: at, width: canvas.width / perMm, height: canvas.height / perMm };
  };
  const em = face?.unitsPerEm ?? 1;
  const font: PageFont | undefined = face
    ? {
        ascent: face.ascent / em,
        descent: face.descent / em,
        color: [inked[0], inked[1], inked[2], 1],
        // Composed characters first: the font is asked for one glyph a character.
        async run(string) {
          const pairs = new Int32Array(await client.call<ArrayBuffer>("measure", { text: string.normalize("NFC") }));
          const glyphs = pairs.filter((_, i) => i % 2 === 0);
          if (!glyphs.length || glyphs.length > MAX_TEXT_GLYPHS || glyphs.includes(0)) return null;
          const width = pairs.reduce((sum, v, i) => sum + (i % 2 ? v : 0), 0) / em;
          return width > 0 ? { glyphs, width } : null;
        },
      }
    : undefined;
  const pieces = (await drawPage({ ...content, map, border }, { text, color: (css) => cssColor(ctx, css), font })).map((p) => (p instanceof Float64Array ? p.buffer : p));
  return client.call<Blob>(
    "finish",
    {
      width: layout.page.width,
      height: layout.page.height,
      ops: pieces,
      vectors,
      title: (options.title ?? page.title?.text ?? "").slice(0, MAX_TITLE),
      date: date ? `D:${date.toISOString().replace(/[-:T]|\..*/g, "")}Z` : "",
    },
    [...pieces.filter((p) => p instanceof ArrayBuffer), ...(vectors?.tiles ?? [])],
  );
}
