// The arithmetic of a printed page: paper sizes, where the map frame and the
// furniture go, the image's size at a resolution, and scales. Import-free.

/** Paper sizes in millimeters, upright. */
export const PAPERS = {
  A2: [420, 594],
  A3: [297, 420],
  A4: [210, 297],
  A5: [148, 210],
  letter: [215.9, 279.4],
  legal: [215.9, 355.6],
  tabloid: [279.4, 431.8],
} as const;

export type PaperName = keyof typeof PAPERS;
export type Corner = "top-left" | "top-right" | "bottom-left" | "bottom-right";

/** A box on the page in millimeters, from the page's top-left corner. */
export interface Rect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** A row of a legend: a `shape` (default "fill") in `color` with an `outline`, both CSS colors, and its `label`. */
export interface LegendItem {
  label: string;
  shape?: "fill" | "line" | "circle";
  color: string;
  outline?: string;
}

/**
 * `paper`: a name or [width, height] in mm, upright; `margin` in mm (default 10); `dpi` (default
 * 300); `title`: a strip above the map for `text` of `size` points (default 18); `attribution`:
 * one below it (default 7); `scaleBar`, `northArrow`, `legend`: boxes in a `corner` of the map
 * frame, the bar's up to `maxWidth` mm (default 50), the arrow's `size` mm (default 12), the
 * legend's `width` mm (default 50) with a row of `rowHeight` mm (default 5) for each of `items`
 * (or `rows` rows).
 */
export interface PageSpec {
  paper: PaperName | [number, number];
  orientation?: "portrait" | "landscape";
  margin?: number;
  dpi?: number;
  title?: { text?: string; size?: number } | null;
  attribution?: { text?: string; size?: number } | null;
  scaleBar?: { corner?: Corner; maxWidth?: number } | null;
  northArrow?: { corner?: Corner; size?: number } | null;
  legend?: { corner?: Corner; width?: number; rows?: number; rowHeight?: number; items?: LegendItem[] } | null;
}

/**
 * `page`: its size in mm; `frame`: the map's box; the furniture's boxes, null when left out;
 * `css`: the map's size in CSS pixels (96 to the inch) and `pixels` its image's at `dpi`, `ratio`
 * image pixels per CSS pixel.
 */
export interface PageLayout {
  page: { width: number; height: number };
  dpi: number;
  frame: Rect;
  title: Rect | null;
  attribution: Rect | null;
  scaleBar: Rect | null;
  northArrow: Rect | null;
  legend: Rect | null;
  css: { width: number; height: number };
  pixels: { width: number; height: number };
  ratio: number;
}

/** No image is larger: 80 million pixels are 320 MB of RGBA (A1 at 300 dpi is 70 million). */
export const MAX_PRINT_PIXELS = 80_000_000;

export const MM_PER_INCH = 25.4;
const CSS_DPI = 96;
/** The gap between the map and a strip of text, between the frame's edge and a box in its corner, and inside a legend's box, in mm. */
export const GAP = 3;
export const MM_PER_POINT = MM_PER_INCH / 72;
const SCALE_BAR_HEIGHT = 8;
/** A strip of text is this many times its text's size high. */
const STRIP_HEIGHT = 1.4;
/** The defaults of the page's texts, in points, and of a legend's row, in mm. */
export const [TITLE_SIZE, ATTRIBUTION_SIZE, LEGEND_ROW_HEIGHT] = [18, 7, 5];
/** Where a scale bar goes unless its spec says. */
export const SCALE_BAR_CORNER: Corner = "bottom-left";
/** The space around a scale bar in its box, in mm. */
export const BAR_PAD = 1;

function fail(what: string): never {
  throw new Error(`mbt-map: ${what}`);
}

function positive(value: number, what: string, max: number): number {
  if (!(typeof value === "number" && value > 0 && value <= max)) fail(`${what} must be a number over 0, at most ${max}: ${value}`);
  return value;
}

function inCorner(frame: Rect, corner: Corner, width: number, height: number): Rect {
  const w = Math.min(width, frame.width - 2 * GAP);
  const h = Math.min(height, frame.height - 2 * GAP);
  return {
    x: corner.endsWith("left") ? frame.x + GAP : frame.x + frame.width - GAP - w,
    y: corner.startsWith("top") ? frame.y + GAP : frame.y + frame.height - GAP - h,
    width: w,
    height: h,
  };
}

function corner(value: Corner | undefined, fallback: Corner): Corner {
  const c = value ?? fallback;
  if (!["top-left", "top-right", "bottom-left", "bottom-right"].includes(c)) fail(`unknown corner: ${c}`);
  return c;
}

/** The layout of `spec`'s page; throws on a size, margin or resolution that leaves no map or asks for too large an image. */
export function pageLayout(spec: PageSpec): PageLayout {
  const size = typeof spec.paper === "string" ? PAPERS[spec.paper] : spec.paper;
  if (!Array.isArray(size) || size.length !== 2) fail(`unknown paper: ${JSON.stringify(spec.paper)}`);
  const [short, long] = [positive(size[0], "a paper's width in mm", 5000), positive(size[1], "a paper's height in mm", 5000)];
  const orientation = spec.orientation ?? "portrait";
  if (orientation !== "portrait" && orientation !== "landscape") fail(`unknown orientation: ${orientation}`);
  const upright = orientation === "portrait";
  const page = { width: upright ? short : long, height: upright ? long : short };
  const margin = spec.margin ?? 10;
  if (!(typeof margin === "number" && margin >= 0)) fail(`a margin must be a number of mm, 0 or more: ${margin}`);
  const dpi = positive(spec.dpi ?? 300, "dpi", 2400);

  const strip = (text: { size?: number } | null | undefined, size: number): number => (text ? positive(text.size ?? size, "a text size in points", 200) * MM_PER_POINT * STRIP_HEIGHT : 0);
  const titleHeight = strip(spec.title, TITLE_SIZE);
  const creditHeight = strip(spec.attribution, ATTRIBUTION_SIZE);
  const top = margin + (titleHeight ? titleHeight + GAP : 0);
  const bottom = margin + (creditHeight ? creditHeight + GAP : 0);
  const frame = { x: margin, y: top, width: page.width - 2 * margin, height: page.height - top - bottom };
  if (!(frame.width >= 10 && frame.height >= 10)) fail(`the margins leave no room for the map on a ${page.width} x ${page.height} mm page`);

  const css = { width: Math.round((frame.width / MM_PER_INCH) * CSS_DPI), height: Math.round((frame.height / MM_PER_INCH) * CSS_DPI) };
  const ratio = dpi / CSS_DPI;
  const pixels = { width: Math.round(css.width * ratio), height: Math.round(css.height * ratio) };
  if (pixels.width * pixels.height > MAX_PRINT_PIXELS) fail(`a ${pixels.width} x ${pixels.height} image is over ${MAX_PRINT_PIXELS} pixels: lower the dpi or take smaller paper`);

  const bar = spec.scaleBar;
  const arrow = spec.northArrow;
  const legend = spec.legend;
  const arrowSize = arrow ? positive(arrow.size ?? 12, "a north arrow's size in mm", 500) : 0;
  const rows = legend ? (legend.rows ?? legend.items?.length ?? 0) : 0;
  if (!(Number.isInteger(rows) && rows >= 0)) fail(`a legend's rows must be a whole number: ${rows}`);
  return {
    page,
    dpi,
    frame,
    title: titleHeight ? { x: margin, y: margin, width: frame.width, height: titleHeight } : null,
    attribution: creditHeight ? { x: margin, y: frame.y + frame.height + GAP, width: frame.width, height: creditHeight } : null,
    scaleBar: bar ? inCorner(frame, corner(bar.corner, SCALE_BAR_CORNER), positive(bar.maxWidth ?? 50, "a scale bar's width in mm", 5000), SCALE_BAR_HEIGHT) : null,
    northArrow: arrow ? inCorner(frame, corner(arrow.corner, "top-right"), arrowSize, arrowSize) : null,
    legend: legend
      ? inCorner(frame, corner(legend.corner, "bottom-right"), positive(legend.width ?? 50, "a legend's width in mm", 5000), rows * positive(legend.rowHeight ?? LEGEND_ROW_HEIGHT, "a legend's row height in mm", 500) + 2 * GAP)
      : null,
    css,
    pixels,
    ratio,
  };
}

/** The equator's length in m: 2π times `MERCATOR_RADIUS` of tiles/geo.ts (this file stays import-free). */
const EARTH_CIRCUMFERENCE = 2 * Math.PI * 6378137;
/** A tile's width in CSS px at its zoom. */
const TILE_SIZE = 512;
const METERS_PER_CSS_PIXEL = MM_PER_INCH / 1000 / CSS_DPI;

/** The scale's denominator on paper (1 : n) of a mercator map at `zoom` and latitude `lat`, a CSS pixel being 1/96 inch. */
export function scaleAtZoom(zoom: number, lat: number): number {
  return (EARTH_CIRCUMFERENCE * Math.cos((lat * Math.PI) / 180)) / (TILE_SIZE * 2 ** zoom) / METERS_PER_CSS_PIXEL;
}

/** The zoom at which a mercator map at latitude `lat` prints at 1 : `scale`. */
export function zoomAtScale(scale: number, lat: number): number {
  return Math.log2((EARTH_CIRCUMFERENCE * Math.cos((lat * Math.PI) / 180)) / (TILE_SIZE * scale * METERS_PER_CSS_PIXEL));
}

/** `meters`: a round distance (1, 2 or 5 times a power of ten); `width`: its length on paper in mm; `label` in m or km. */
export interface ScaleBar {
  meters: number;
  width: number;
  label: string;
}

/** The longest round distance that fits `maxWidth` mm of paper at 1 : `scale`. */
export function scaleBar(scale: number, maxWidth: number): ScaleBar {
  const most = (maxWidth / 1000) * scale;
  const power = 10 ** Math.floor(Math.log10(most));
  const meters = power * (most / power >= 5 ? 5 : most / power >= 2 ? 2 : 1);
  return { meters, width: (meters / scale) * 1000, label: meters >= 1000 ? `${meters / 1000} km` : `${meters} m` };
}
