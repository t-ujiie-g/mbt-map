// `mbt-map/print`: a headless print controller (VISION §6). It lays a page out (paper, margins,
// resolution, scale, where the furniture goes) and draws the map for it at the page's resolution.
import type { Map, MapOptions } from "./index";
import { Store, type Controller } from "./ui/controller.ts";
import { pageLayout, scaleAtZoom, scaleBar, zoomAtScale, type PageLayout, type PageSpec, type ScaleBar } from "./print/layout.ts";

export { MAX_PRINT_PIXELS, PAPERS, pageLayout, scaleAtZoom, scaleBar, zoomAtScale } from "./print/layout.ts";
export type { Corner, PageLayout, PageSpec, PaperName, Rect, ScaleBar } from "./print/layout.ts";
export type { Controller } from "./ui/controller.ts";

/**
 * `page`: what was asked; `layout`: its boxes in mm and the image's size; `scale`: the map prints
 * at 1 : `scale` at its center, at `zoom`; `fixedScale`: the scale asked for, or null when the
 * page shows the screen's width of ground; `frame`: what prints, as a closed ring of [lng, lat]
 * to draw on the map (exact when the map is not tilted); `bar`: the scale bar, if the page has one;
 * `printing` and `progress` (0 to 1) while `renderMap` runs.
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
 * of ground across the frame) and `mapOptions`: options for the map that draws the page besides
 * those the print sets (`transformRequest`, `fontFamily`, `workerCount`, …).
 */
export interface PrintOptions extends PageSpec {
  scale?: number | null;
  mapOptions?: Partial<MapOptions>;
}

/** A part of the page's map image: RGBA rows from `y` down, `width` x `height` pixels at `x`, `y`. */
export type PrintPart = (rgba: Uint8ClampedArray<ArrayBuffer>, x: number, y: number, width: number, height: number) => unknown;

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
}

class PrintStore extends Store<PrintState> implements Print {
  #map: Map;
  #mapOptions: Partial<MapOptions>;

  constructor(map: Map, options: PrintOptions) {
    const { scale = null, mapOptions = {}, ...page } = options;
    super({ page, layout: pageLayout(page), scale: 0, zoom: 0, fixedScale: checkScale(scale), frame: [], bar: null, printing: false, progress: 0 });
    this.#map = map;
    this.#mapOptions = mapOptions;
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
    const bar = layout.scaleBar ? scaleBar(scale, layout.scaleBar.width) : null;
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

  async renderMap(part: PrintPart, options: { maxSize?: number } = {}): Promise<{ width: number; height: number }> {
    if (this.state.printing) throw new Error("mbt-map: a print is under way");
    const map = this.#map;
    const style = map.getStyle();
    if (!style) throw new Error("mbt-map: the map has no style to print");
    const { layout, zoom } = this.state;
    const box = document.createElement("div");
    box.style.cssText = `position:fixed;left:-100000px;top:0;width:${layout.css.width}px;height:${layout.css.height}px;visibility:hidden;pointer-events:none`;
    document.body.append(box);
    const pitch = map.getPitch();
    const Page = map.constructor as new (options: MapOptions) => Map;
    this.set({ printing: true, progress: 0 });
    let page: Map | undefined;
    try {
      page = new Page({ ...this.#mapOptions, container: box, style, center: map.getCenter(), zoom, bearing: map.getBearing(), pitch, maxPitch: Math.max(60, pitch), interactive: false, attributionControl: false });
      const total = layout.pixels.width * layout.pixels.height;
      let done = 0;
      return await page.toPixels({ pixelRatio: layout.ratio, maxSize: options.maxSize }, async (rgba, x, y, width, height) => {
        await part(rgba, x, y, width, height);
        done += width * height;
        this.set({ progress: Math.min(1, done / total) });
      });
    } finally {
      page?.remove();
      box.remove();
      this.set({ printing: false });
    }
  }
}

function checkScale(scale: number | null): number | null {
  if (scale !== null && !(typeof scale === "number" && scale > 0 && Number.isFinite(scale))) throw new Error(`mbt-map: a print scale must be a positive number or null: ${scale}`);
  return scale;
}

export function createPrint(map: Map, options: PrintOptions): Print {
  return new PrintStore(map, options);
}
