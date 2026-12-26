// An overview map without its look: a second map kept on the main map's center
// at a zoom offset, and the ground the main map shows as a ring to draw on it.
import type { Map } from "../index";
import { Store, type Controller } from "./controller.ts";

/** What `viewFootprint` asks of a map. */
export interface FootprintMap {
  getCanvas(): { clientWidth: number; clientHeight: number };
  getCenter(): { lng: number; lat: number };
  project(lnglat: [number, number]): { x: number; y: number };
  unproject(point: [number, number]): { lng: number; lat: number };
  getBounds(): { getWest(): number; getSouth(): number; getEast(): number; getNorth(): number };
}

/** Most points along a side of a footprint. */
export const MAX_FOOTPRINT_SAMPLES = 64;

/**
 * The ground `map` shows, as a closed ring of [lng, lat]: `samples` points along each side of the
 * canvas (default 8, a whole number from 1 to `MAX_FOOTPRINT_SAMPLES`), those seeing no ground inside `getBounds` pulled toward the center until
 * they do. Longitudes are within half a turn of the center's; a globe view holding a pole has no ring.
 */
export function viewFootprint(map: FootprintMap, samples = 8): [number, number][] {
  const canvas = map.getCanvas();
  const [w, h] = [canvas.clientWidth, canvas.clientHeight];
  const center = map.getCenter();
  const c = map.project([center.lng, center.lat]);
  const b = map.getBounds();
  const [west, south, east, north] = [b.getWest() - 1e-9, b.getSouth() - 1e-9, b.getEast() + 1e-9, b.getNorth() + 1e-9];
  const ground = (x: number, y: number): [number, number] | null => {
    const at = map.unproject([x, y]);
    // The globe gives longitudes wrapped: the ring takes each within half a turn of the center.
    const lng = at.lng + 360 * Math.round((center.lng - at.lng) / 360);
    if (!(lng >= west && lng <= east && at.lat >= south && at.lat <= north)) return null;
    const back = map.project([lng, at.lat]);
    return Math.abs(back.x - x) <= 1 && Math.abs(back.y - y) <= 1 ? [lng, at.lat] : null;
  };
  const ring: [number, number][] = [];
  const n = checkSamples(samples);
  const corners = [[0, 0], [w, 0], [w, h], [0, h]];
  for (let side = 0; side < 4; side++) {
    const [x0, y0] = corners[side];
    const [x1, y1] = corners[(side + 1) % 4];
    for (let i = 0; i < n; i++) {
      const [x, y] = [x0 + ((x1 - x0) * i) / n, y0 + ((y1 - y0) * i) / n];
      let at = ground(x, y);
      if (!at) {
        // Bisects from the canvas point (no ground) to the center's point (ground) down to a pixel.
        let [out, inside] = [0, 1];
        at = [center.lng, center.lat];
        while ((inside - out) * Math.hypot(x - c.x, y - c.y) > 1) {
          const t = (out + inside) / 2;
          const found = ground(x + (c.x - x) * t, y + (c.y - y) * t);
          if (found) [inside, at] = [t, found];
          else out = t;
        }
      }
      ring.push(at);
    }
  }
  ring.push(ring[0]);
  return ring;
}

/**
 * `footprint`: the ground the main map shows (`viewFootprint`), to draw on the overview as a
 * polygon; `zoom`: the overview's zoom.
 */
export interface OverviewState {
  footprint: [number, number][];
  zoom: number;
}

/**
 * `zoomOffset`: the overview's zoom from the main map's (default -4); `followBearing`: turn the
 * overview with the main map instead of keeping north up (default false); `samples`: points per
 * side of the footprint (default 8).
 */
export interface OverviewOptions {
  zoomOffset?: number;
  followBearing?: boolean;
  samples?: number;
}

export interface Overview extends Controller<OverviewState> {
  /** Moves the main map's center to `center` (a click or a drag on the overview), eased when `animate`. */
  moveTo(center: { lng: number; lat: number } | [number, number], animate?: boolean): void;
  setZoomOffset(zoomOffset: number): void;
}

class OverviewStore extends Store<OverviewState> implements Overview {
  #map: Map;
  #overview: Map;
  #options: OverviewOptions;
  #offset: number;

  constructor(map: Map, overview: Map, options: OverviewOptions) {
    super({ footprint: [], zoom: 0 });
    this.#map = map;
    this.#overview = overview;
    this.#options = options;
    this.#offset = options.zoomOffset ?? -4;
    this.listen(map, "move", () => this.#follow());
    this.listen(map, "load", () => this.#follow());
    this.#follow();
  }

  #follow(): void {
    const center = this.#map.getCenter();
    const zoom = Math.max(0, this.#map.getZoom() + this.#offset);
    if (!Number.isFinite(center.lng + center.lat + zoom)) return;
    this.#overview.jumpTo({ center, zoom, bearing: this.#options.followBearing ? this.#map.getBearing() : 0, pitch: 0 });
    this.set({ footprint: viewFootprint(this.#map, this.#options.samples), zoom });
  }

  moveTo(center: { lng: number; lat: number } | [number, number], animate = false): void {
    if (animate) this.#map.easeTo({ center });
    else this.#map.jumpTo({ center });
  }

  setZoomOffset(zoomOffset: number): void {
    this.#offset = checkOffset(zoomOffset);
    this.#follow();
  }
}

function checkSamples(samples: number): number {
  if (!(Number.isInteger(samples) && samples >= 1 && samples <= MAX_FOOTPRINT_SAMPLES)) {
    throw new Error(`mbt-map: a footprint's samples must be a whole number from 1 to ${MAX_FOOTPRINT_SAMPLES}: ${samples}`);
  }
  return samples;
}

function checkOffset(zoomOffset: number): number {
  if (!Number.isFinite(zoomOffset)) throw new Error(`mbt-map: an overview's zoom offset must be a number: ${zoomOffset}`);
  return zoomOffset;
}

/** `overview` is a second `Map` the page made (not interactive, `workerCount: 1`); it is moved with `jumpTo`, never read. */
export function createOverview(map: Map, overview: Map, options: OverviewOptions = {}): Overview {
  checkOffset(options.zoomOffset ?? -4);
  checkSamples(options.samples ?? 8);
  return new OverviewStore(map, overview, options);
}
