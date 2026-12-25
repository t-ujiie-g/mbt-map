// `mbt-map/print`: a headless print controller (VISION §6). It lays a page out (paper, margins,
// resolution, scale, where the furniture goes) and draws the map for it at the page's resolution.
import type { Map, MapOptions, StyleSpecification } from "./index";
import { Store, type Controller } from "./ui/controller.ts";
import { BAR_PAD, pageLayout, scaleAtZoom, scaleBar, zoomAtScale, type PageLayout, type PageSpec, type ScaleBar } from "./print/layout.ts";

export { MAX_PRINT_PIXELS, PAPERS, pageLayout, scaleAtZoom, scaleBar, zoomAtScale } from "./print/layout.ts";
export type { Corner, LegendItem, PageLayout, PageSpec, PaperName, Rect, ScaleBar } from "./print/layout.ts";
export type { Controller } from "./ui/controller.ts";

/**
 * `page`: what was asked; `layout`: its boxes in mm and the image's size; `scale`: the map prints
 * at 1 : `scale` at its center, at `zoom`; `fixedScale`: the scale asked for, or null when the
 * page shows the screen's width of ground; `frame`: what prints, as a closed ring of [lng, lat]
 * to draw on the map (exact when the map is not tilted); `bar`: the scale bar, if the page has one;
 * `printing` while `renderMap` or `toPDF` runs, and `progress` (0 to 1) of the map's image.
 */
export interface PrintState {
  page: PageSpec;
  layout: PageLayout;
  scale: number;
  zoom: number;
  fixedScale: number | null;
  frame: [number, number][];
  bar: ScaleBar | null;
  printing: boolean;
  progress: number;
}

/**
 * A page (`PageSpec`), with `scale`: the denominator to print at (default null: the screen's width
 * of ground across the frame); `exclude`: ids of layers left out of the page (a preview of the
 * frame, drawing handles); `mapOptions`: options for the map that draws the page besides those
 * the print sets (`transformRequest`, `fontFamily`, `workerCount`, …).
 */
export interface PrintOptions extends PageSpec {
  scale?: number | null;
  exclude?: string[];
  mapOptions?: Partial<MapOptions>;
}

/** A part of the page's map image: RGBA rows from `y` down, `width` x `height` pixels at `x`, `y`. */
export type PrintPart = (rgba: Uint8ClampedArray<ArrayBuffer>, x: number, y: number, width: number, height: number) => unknown;

/**
 * `image`: how the map is stored, "flate" (the default, every pixel kept) or "jpeg" (smaller,
 * with `quality` from 0 to 1, default 0.9); `font`: a TrueType font file's bytes, embedded for
 * the page's text, which can then be selected and searched (strings it cannot draw stay images);
 * `fontFamily` of the text drawn as images (default "sans-serif", every string without a
 * `font`); `color` of the text, a CSS color (default black); `border`: the line around the
 * map in mm (default 0.25, 0 for none); `title` of the document (default the page's title);
 * `date` it is made (default now, null for none); `maxSize`: the map is drawn in parts of up to
 * this many pixels a side (default 1024); `workerUrl` and `wasmUrl`: where the print worker and
 * its wasm are served, by default next to this module; `vector`: write one-colored backgrounds and
 * the fill and line layers as paths (others, and those with patterns, gradients or blur, are images
 * over them, Flate whatever `image` says), for a map that is flat, not tilted and without terrain.
 */
export interface PdfOptions {
  vector?: boolean;
  image?: "flate" | "jpeg";
  quality?: number;
  font?: ArrayBuffer | ArrayBufferView;
  fontFamily?: string;
  color?: string;
  border?: number;
  title?: string;
  date?: Date | null;
  maxSize?: number;
  workerUrl?: string | URL;
  wasmUrl?: string | URL;
}

export interface Print extends Controller<PrintState> {
  /** Changes the page; throws on a page `pageLayout` refuses and keeps the one it had. */
  setPage(change: Partial<PageSpec>): void;
  /** Prints at 1 : `scale`, or with null at whatever shows the screen's width of ground. */
  setScale(scale: number | null): void;
  /**
   * Draws the page's map at its resolution on a second map made for it (the map's style now,
   * its center, bearing and pitch, the page's zoom) and gives the image to `part` in parts of
   * up to `maxSize` pixels a side, rows from the top. Resolves to the image's size.
   */
  renderMap(part: PrintPart, options?: { maxSize?: number }): Promise<{ width: number; height: number }>;
  /**
   * The page as a PDF: the map drawn as `renderMap` draws it, the texts drawn with the page's
   * fonts and stored as images, the frame, scale bar, north arrow and legend as shapes. The file
   * is written in a worker of its own, started on the first call.
   */
  toPDF(options?: PdfOptions): Promise<Blob>;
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

/** The PDF half of the entry, loaded with the first `toPDF`. */
let pdf: Promise<typeof import("./print/pdf.ts")> | undefined;

/** Stops the print worker; a `toPDF` under way rejects. */
export function terminate(): void {
  void pdf?.then((m) => m.terminate());
}

class PrintStore extends Store<PrintState> implements Print {
  #map: Map;
  #mapOptions: Partial<MapOptions>;
  #exclude: string[];

  constructor(map: Map, options: PrintOptions) {
    const { scale = null, exclude = [], mapOptions = {}, ...page } = options;
    super({ page, layout: pageLayout(page), scale: 0, zoom: 0, fixedScale: checkScale(scale), frame: [], bar: null, printing: false, progress: 0 });
    this.#map = map;
    this.#mapOptions = mapOptions;
    this.#exclude = exclude;
    this.listen(map, "move", () => this.#update());
    this.listen(map, "load", () => this.#update());
    this.#update();
  }

  #update(page = this.state.page, layout = this.state.layout, fixedScale = this.state.fixedScale): void {
    const map = this.#map;
    const center = map.getCenter();
    const canvas = map.getCanvas();
    const zoom = fixedScale === null ? map.getZoom() + Math.log2(layout.css.width / canvas.clientWidth) : zoomAtScale(fixedScale, center.lat);
    const scale = fixedScale ?? scaleAtZoom(zoom, center.lat);
    // The frame on screen: the page's map shrunk by the two zooms' ratio around the center's pixel.
    const k = 2 ** (map.getZoom() - zoom) / 2;
    const c = map.project(center);
    const [w, h] = [layout.css.width * k, layout.css.height * k];
    const frame = [[-w, -h], [w, -h], [w, h], [-w, h], [-w, -h]].map(([x, y]): [number, number] => {
      const at = map.unproject([c.x + x, c.y + y]);
      return [at.lng, at.lat];
    });
    const same = this.state.frame.length === frame.length && frame.every((p, i) => p[0] === this.state.frame[i][0] && p[1] === this.state.frame[i][1]);
    const bar = layout.scaleBar ? scaleBar(scale, layout.scaleBar.width - 2 * BAR_PAD) : null;
    const sameBar = bar?.meters === this.state.bar?.meters && bar?.width === this.state.bar?.width;
    this.set({ page, layout, fixedScale, zoom, scale, frame: same ? this.state.frame : frame, bar: sameBar ? this.state.bar : bar });
  }

  setPage(change: Partial<PageSpec>): void {
    const page = { ...this.state.page, ...change };
    this.#update(page, pageLayout(page));
  }

  setScale(scale: number | null): void {
    this.#update(this.state.page, this.state.layout, checkScale(scale));
  }

  /** Runs `job`, which draws the map as it is now through what it is given, as the one print under way. */
  async #alone<T>(job: (pages: PrintPages) => Promise<T>): Promise<T> {
    if (this.state.printing) throw new Error("mbt-map: a print is under way");
    const map = this.#map;
    const style = map.getStyle();
    if (!style) throw new Error("mbt-map: the map has no style to print");
    style.layers = style.layers.filter((layer) => !this.#exclude.includes((layer as { id: string }).id));
    const { layout, zoom } = this.state;
    const view = { center: map.getCenter(), zoom, bearing: map.getBearing(), pitch: map.getPitch() };
    // The style with only the layers named.
    const only = (ids?: string[]) => (ids ? { ...style, layers: style.layers.filter((l) => ids.includes((l as { id: string }).id)) } : style);
    this.set({ printing: true, progress: 0 });
    try {
      return await job({
        style,
        pitch: view.pitch,
        render: (part, maxSize, layers) =>
          this.#onPage({ ...view, style: only(layers) }, layout, (page) => {
            const total = layout.pixels.width * layout.pixels.height;
            let done = 0;
            return page.toPixels({ pixelRatio: layout.ratio, maxSize }, async (rgba, x, y, width, height) => {
              await part(rgba, x, y, width, height);
              done += width * height;
              this.set({ progress: Math.min(1, done / total) });
            });
          }),
        vectors: (layers, place, grow) => this.#onPage({ ...view, style: only(layers) }, layout, (page) => page.printTiles(layers, place, grow)),
      });
    } finally {
      this.set({ printing: false });
    }
  }

  /** Runs `job` on a second map of `view` the size of `layout`'s frame, removed after. */
  async #onPage<T>(view: Pick<MapOptions, "style" | "center" | "zoom" | "bearing"> & { pitch: number }, layout: PageLayout, job: (page: Map) => Promise<T>): Promise<T> {
    const box = document.createElement("div");
    box.style.cssText = `position:fixed;left:-100000px;top:0;width:${layout.css.width}px;height:${layout.css.height}px;visibility:hidden;pointer-events:none`;
    document.body.append(box);
    const Page = this.#map.constructor as new (options: MapOptions) => Map;
    let page: Map | undefined;
    try {
      page = new Page({ ...this.#mapOptions, ...view, container: box, maxPitch: Math.max(60, view.pitch), interactive: false, attributionControl: false });
      return await job(page);
    } finally {
      page?.remove();
      box.remove();
    }
  }

  renderMap(part: PrintPart, options: { maxSize?: number } = {}): Promise<{ width: number; height: number }> {
    return this.#alone((pages) => pages.render(part, options.maxSize));
  }

  toPDF(options: PdfOptions = {}): Promise<Blob> {
    return this.#alone(async (pages) => {
      const { page, layout, bar } = this.state;
      const bearing = this.#map.getBearing();
      const { writePdf } = await (pdf ??= import("./print/pdf.ts"));
      return writePdf({ page, layout, bar, bearing }, options, pages);
    });
  }
}

function checkScale(scale: number | null): number | null {
  if (scale !== null && !(typeof scale === "number" && scale > 0 && Number.isFinite(scale))) throw new Error(`mbt-map: a print scale must be a positive number or null: ${scale}`);
  return scale;
}

export function createPrint(map: Map, options: PrintOptions): Print {
  return new PrintStore(map, options);
}
