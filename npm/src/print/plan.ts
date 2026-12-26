// How a vector page draws its map: the style's layers in runs written as paths or drawn as images.

/** What the plan reads of a style layer. */
export interface PlanLayer {
  id: string;
  type: string;
  paint?: Record<string, unknown>;
  layout?: Record<string, unknown>;
}

/** A run of layers in style order: drawn as one image (`raster`) or written as paths. */
export interface MapRun {
  raster: boolean;
  layers: PlanLayer[];
}

/** Why a vector page cannot be printed from a map of `style` at `pitch`, or "". */
export function flatOnly(map: object, pitch: number): string {
  const style = map as { terrain?: unknown; projection?: { type?: unknown } };
  if (pitch !== 0) return "the map is tilted";
  if (style.terrain) return "the map has terrain";
  if (style.projection?.type !== undefined && style.projection.type !== "mercator") return "the map is not in mercator";
  return "";
}

/** Most images a page's map is drawn in; the layers past the last are drawn in it too. */
export const MAX_RASTER_RUNS = 3;

/** Whether `layer` can be written as paths: a background of one color, fills and lines without a pattern, a gradient or blur. */
export function asPaths(layer: PlanLayer): boolean {
  const paint = layer.paint ?? {};
  const has = (key: string) => paint[key] !== undefined;
  switch (layer.type) {
    case "background":
      return !has("background-pattern") && (!has("background-color") || typeof paint["background-color"] === "string") && (!has("background-opacity") || typeof paint["background-opacity"] === "number");
    case "fill":
      return !has("fill-pattern");
    case "line":
      return !has("line-pattern") && !has("line-gradient") && (!has("line-blur") || paint["line-blur"] === 0);
    default:
      return false;
  }
}

/** `layers` (hidden ones left out) in runs, at most `maxRaster` of them images. */
export function planMap(layers: PlanLayer[], maxRaster = MAX_RASTER_RUNS): MapRun[] {
  const runs: MapRun[] = [];
  for (const layer of layers) {
    if (layer.layout?.visibility === "none") continue;
    const raster = !asPaths(layer);
    const last = runs.at(-1);
    if (last && (last.raster === raster || runs.filter((r) => r.raster).length >= maxRaster)) {
      last.layers.push(layer);
      last.raster ||= raster;
    } else {
      runs.push({ raster, layers: [layer] });
    }
  }
  return runs;
}
