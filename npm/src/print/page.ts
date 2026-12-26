// A page's furniture as a display list for the print worker (docs/dev/FORMATS.md "Print display
// list"): the map's image, its frame, title, attribution, scale bar, north arrow and legend.
import { ATTRIBUTION_SIZE, BAR_PAD, GAP, LEGEND_ROW_HEIGHT, MM_PER_POINT, SCALE_BAR_CORNER, TITLE_SIZE, type PageLayout, type PageSpec, type Rect, type ScaleBar } from "./layout.ts";

/** The display list's operation codes, `OP_*` of pdf/content.mbt. */
export const OP = { move: 1, line: 2, curve: 3, close: 4, rect: 5, fill: 6, stroke: 7, image: 8, save: 9, restore: 10, clip: 11, text: 12, transform: 13, dash: 14, miter: 15 } as const;

/** Red, green, blue and opacity, each 0 to 1. */
export type Color = [number, number, number, number];

/** Text drawn as an image: its place among the page's images and its size on paper in mm. */
export interface TextImage {
  image: number;
  width: number;
  height: number;
}

/**
 * The page's font. `ascent` and `descent` (negative) are fractions of its size, `color` its ink.
 * `run` gives a string's glyphs and its width as a fraction of the size, or null for a string the
 * font cannot draw.
 */
export interface PageFont {
  ascent: number;
  descent: number;
  color: Color;
  run(text: string): Promise<{ glyphs: ArrayLike<number>; width: number } | null>;
}

/**
 * What a page is drawn with: `text` draws a string `size` mm high (shrunk to fit `maxWidth` mm)
 * and gives its image, for the strings `font` (if any) cannot draw; `color` reads a CSS color.
 */
export interface PageTools {
  text(text: string, size: number, maxWidth: number): Promise<TextImage>;
  color(css: string): Color;
  font?: PageFont;
}

/** A line of text's height over its size, with the text in the middle. */
export const LINE_HEIGHT = 1.3;

/** A part of the map, bottom up: an image filling the frame (its place among the images), a color over it, or the print worker's paths of these layers. */
export type MapPart = { image: number } | { color: Color } | { layers: string[] };

/** A display list in pieces: numbers, and the layers whose paths the print worker puts there. */
export type DisplayList = (Float64Array<ArrayBuffer> | string[])[];

/** `map`: the map image's place among the images, or its parts; `bearing` of the map in degrees; `border`: the frame's line in mm, 0 for none. */
export interface PageContent {
  page: PageSpec;
  layout: PageLayout;
  bar: ScaleBar | null;
  bearing: number;
  map: number | MapPart[];
  border: number;
}

const BLACK: Color = [0, 0, 0, 1];
const WHITE: Color = [1, 1, 1, 1];
const HAIRLINE = 0.2;
const BAR_HEIGHT = 1.6;
const BAR_TEXT = 2.6;
/** A legend's swatch: its width, and the gap to its label, in mm. */
const SWATCH = 6;
const SWATCH_GAP = 2;
/** A circle's quarter as a cubic curve: the control points' distance over the radius. */
const KAPPA = 0.5522847498;

class List {
  ops: number[] = [];

  rect(r: Rect): this {
    this.ops.push(OP.rect, r.x, r.y, r.width, r.height);
    return this;
  }

  polygon(points: [number, number][]): this {
    points.forEach(([x, y], i) => this.ops.push(i ? OP.line : OP.move, x, y));
    this.ops.push(OP.close);
    return this;
  }

  circle(x: number, y: number, r: number): this {
    const k = r * KAPPA;
    this.ops.push(OP.move, x + r, y);
    this.ops.push(OP.curve, x + r, y + k, x + k, y + r, x, y + r);
    this.ops.push(OP.curve, x - k, y + r, x - r, y + k, x - r, y);
    this.ops.push(OP.curve, x - r, y - k, x - k, y - r, x, y - r);
    this.ops.push(OP.curve, x + k, y - r, x + r, y - k, x + r, y, OP.close);
    return this;
  }

  fill(c: Color): void {
    this.ops.push(OP.fill, ...c, 0);
  }

  stroke(c: Color, width: number): void {
    this.ops.push(OP.stroke, ...c, width, 0, 0);
  }

  /** Paints `path` filled with `fill` and outlined with `line`, either left out when undefined. */
  shape(path: () => unknown, fill: Color | undefined, line: Color | undefined, width = HAIRLINE): void {
    if (fill) (path(), this.fill(fill));
    if (line) (path(), this.stroke(line, width));
  }

  image(index: number, x: number, y: number, width: number, height: number): void {
    this.ops.push(OP.image, index, x, y, width, height);
  }
}

/** The display list of `content`'s page, in mm from its top-left corner. */
export async function drawPage(content: PageContent, tools: PageTools): Promise<DisplayList> {
  const { page, layout, bar } = content;
  const list = new List();
  const pieces: DisplayList = [];
  const f = layout.frame;
  if (typeof content.map === "number") {
    list.image(content.map, f.x, f.y, f.width, f.height);
  } else {
    list.ops.push(OP.save);
    list.rect(f).ops.push(OP.clip, 0);
    for (const part of content.map) {
      if ("image" in part) list.image(part.image, f.x, f.y, f.width, f.height);
      else if ("color" in part) list.rect(f).fill(part.color);
      else (pieces.push(new Float64Array(list.ops.splice(0)), part.layers));
    }
    list.ops.push(OP.restore);
  }
  if (content.border > 0) (list.rect(f), list.stroke(BLACK, content.border));

  // A string `size` mm high, shrunk to fit `maxWidth`: its size on paper and `at`, which draws it from a top-left corner.
  const label = async (string: string, size: number, maxWidth: number) => {
    const font = tools.font;
    const run = await font?.run(string);
    if (font && run) {
      const s = Math.min(size, maxWidth / run.width);
      const height = s * LINE_HEIGHT;
      const drop = height / 2 + (s * (font.ascent + font.descent)) / 2;
      return { width: run.width * s, height, at: (x: number, y: number) => void list.ops.push(OP.text, s, x, y + drop, ...font.color, run.glyphs.length, ...Array.from(run.glyphs)) };
    }
    const t = await tools.text(string, size, maxWidth);
    return { width: t.width, height: t.height, at: (x: number, y: number) => list.image(t.image, x, y, t.width, t.height) };
  };

  // A strip's text, at its left or right end and centered in its height.
  const strip = async (box: Rect | null, spec: { text?: string; size?: number } | null | undefined, size: number, right: boolean) => {
    if (!box || !spec?.text) return;
    const t = await label(spec.text, (spec.size ?? size) * MM_PER_POINT, box.width);
    t.at(right ? box.x + box.width - t.width : box.x, box.y + (box.height - t.height) / 2);
  };
  await strip(layout.title, page.title, TITLE_SIZE, false);
  await strip(layout.attribution, page.attribution, ATTRIBUTION_SIZE, true);

  if (layout.scaleBar && bar) {
    const b = layout.scaleBar;
    const width = bar.width + 2 * BAR_PAD;
    const x = (page.scaleBar?.corner ?? SCALE_BAR_CORNER).endsWith("right") ? b.x + b.width - width : b.x;
    list.rect({ x, y: b.y, width, height: b.height }).fill([1, 1, 1, 0.8]);
    (await label(bar.label, BAR_TEXT, bar.width)).at(x + BAR_PAD, b.y + BAR_PAD);
    const y = b.y + b.height - BAR_PAD - BAR_HEIGHT;
    for (let i = 0; i < 4; i++) list.rect({ x: x + BAR_PAD + (i * bar.width) / 4, y, width: bar.width / 4, height: BAR_HEIGHT }).fill(i % 2 ? WHITE : BLACK);
    list.rect({ x: x + BAR_PAD, y, width: bar.width, height: BAR_HEIGHT }).stroke(BLACK, HAIRLINE);
  }

  if (layout.northArrow) {
    const n = layout.northArrow;
    const s = n.width;
    // North on the page: up, turned against the map's bearing; `v` is to its right.
    const turn = (content.bearing * Math.PI) / 180;
    const [ux, uy] = [-Math.sin(turn), -Math.cos(turn)];
    const at = (along: number, across: number): [number, number] => [n.x + s / 2 + (ux * along - uy * across) * s, n.y + n.height / 2 + (uy * along + ux * across) * s];
    const [tip, notch, left, right] = [at(0.26, 0), at(-0.2, 0), at(-0.32, -0.2), at(-0.32, 0.2)];
    list.shape(() => list.polygon([tip, right, notch, left]), WHITE, BLACK);
    list.polygon([tip, notch, left]).fill(BLACK);
    const letter = await label("N", 0.2 * s, 0.24 * s);
    const [cx, cy] = at(0.39, 0);
    letter.at(cx - letter.width / 2, cy - letter.height / 2);
  }

  if (layout.legend && page.legend) {
    const g = layout.legend;
    const rowHeight = page.legend.rowHeight ?? LEGEND_ROW_HEIGHT;
    list.shape(() => list.rect(g), [1, 1, 1, 0.85], BLACK);
    const items = page.legend.items ?? [];
    for (let i = 0; i < items.length && GAP + (i + 1) * rowHeight <= g.height - GAP + 1e-9; i++) {
      const item = items[i];
      const [x, y] = [g.x + GAP, g.y + GAP + i * rowHeight];
      const mid = y + rowHeight / 2;
      const color = tools.color(item.color);
      const outline = item.outline === undefined ? undefined : tools.color(item.outline);
      if (item.shape === "line") {
        list.ops.push(OP.move, x, mid, OP.line, x + SWATCH, mid);
        list.stroke(color, 0.6);
      } else if (item.shape === "circle") {
        list.shape(() => list.circle(x + SWATCH / 2, mid, rowHeight * 0.3), color, outline);
      } else {
        list.shape(() => list.rect({ x, y: mid - rowHeight * 0.3, width: SWATCH, height: rowHeight * 0.6 }), color, outline);
      }
      const room = g.width - 2 * GAP - SWATCH - SWATCH_GAP;
      if (item.label && room > 0) {
        const t = await label(item.label, rowHeight * 0.55, room);
        t.at(x + SWATCH + SWATCH_GAP, mid - t.height / 2);
      }
    }
  }
  pieces.push(new Float64Array(list.ops));
  return pieces;
}
