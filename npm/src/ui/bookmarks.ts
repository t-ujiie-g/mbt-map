// Bookmarks without their look: named cameras to go back to, as a list the page
// keeps (`toJSON`) and gives back (`load`, checked: it may come from anywhere).
import type { Map } from "../index";
import { Store, type Controller } from "./controller.ts";

/** A named camera, as `toJSON` writes it and `load` reads it. */
export interface BookmarkData {
  name: string;
  center: [number, number];
  zoom: number;
  bearing: number;
  pitch: number;
}

/** A bookmark in the list: `id` is the controller's, new on each `load`. */
export interface Bookmark extends BookmarkData {
  id: string;
}

/** `active`: the bookmark whose camera the map is on, or null. */
export interface BookmarksState {
  bookmarks: Bookmark[];
  active: string | null;
}

/**
 * `bookmarks`: the first list, checked as `load` checks it; `limit`: the most bookmarks held
 * (default 1000); `animate`: how `goTo` moves, `"fly"` (default), `"ease"` or `"jump"`.
 */
export interface BookmarksOptions {
  bookmarks?: unknown;
  limit?: number;
  animate?: "fly" | "ease" | "jump";
}

export interface Bookmarks extends Controller<BookmarksState> {
  /** Bookmarks the map's camera now as `name` (default "Bookmark N") and returns the id. */
  add(name?: string): string;
  remove(id: string): void;
  rename(id: string, name: string): void;
  /** Moves the bookmark to place `index` of the list. */
  move(id: string, index: number): void;
  /** Gives the bookmark the map's camera now. */
  update(id: string): void;
  goTo(id: string): void;
  toJSON(): BookmarkData[];
  /** Replaces the list with `json` (`parseBookmarks`); throws on a bad one and keeps the list. */
  load(json: unknown): void;
}

/** No name is longer. */
export const MAX_BOOKMARK_NAME = 200;

function fail(what: string): never {
  throw new Error(`mbt-map: ${what}`);
}

function checkName(name: unknown, where: string): string {
  if (typeof name !== "string" || name.length > MAX_BOOKMARK_NAME) fail(`${where}: a name must be a string of at most ${MAX_BOOKMARK_NAME} characters`);
  return name;
}

/**
 * The bookmarks in `json` (a list as `toJSON` gives, or its JSON text), each copied key by key.
 * Throws on anything else: over `limit` entries, a name that is not a short string, a center,
 * zoom, bearing or pitch that is not a finite number, a latitude beyond ±90.
 */
export function parseBookmarks(json: unknown, limit = 1000): BookmarkData[] {
  const list: unknown = typeof json === "string" ? JSON.parse(json) : json;
  if (!Array.isArray(list)) fail("bookmarks must be an array");
  if (list.length > limit) fail(`at most ${limit} bookmarks`);
  return list.map((b: unknown, i) => {
    const where = `bookmark ${i}`;
    if (typeof b !== "object" || b === null || Array.isArray(b)) fail(`${where}: not an object`);
    const { name, center, zoom, bearing, pitch } = b as Record<string, unknown>;
    if (!Array.isArray(center) || center.length !== 2) fail(`${where}: center must be [lng, lat]`);
    const numbers = [center[0], center[1], zoom, bearing, pitch];
    if (!numbers.every((v) => typeof v === "number" && Number.isFinite(v))) fail(`${where}: center, zoom, bearing and pitch must be finite numbers`);
    const [lng, lat, z, turn, tilt] = numbers as number[];
    if (Math.abs(lat) > 90) fail(`${where}: latitude ${lat} is beyond 90`);
    return { name: checkName(name, where), center: [lng, lat] as [number, number], zoom: z, bearing: turn, pitch: tilt };
  });
}

class BookmarksStore extends Store<BookmarksState> implements Bookmarks {
  #map: Map;
  #limit: number;
  #animate: "fly" | "ease" | "jump";
  #count = 0;

  constructor(map: Map, options: BookmarksOptions) {
    super({ bookmarks: [], active: null });
    this.#map = map;
    const limit = options.limit ?? 1000;
    if (!(Number.isInteger(limit) && limit >= 1)) fail(`a bookmark limit must be a whole number from 1: ${limit}`);
    const animate = options.animate ?? "fly";
    if (!["fly", "ease", "jump"].includes(animate)) fail(`unknown bookmark animation: ${animate}`);
    this.#limit = limit;
    this.#animate = animate;
    if (options.bookmarks !== undefined) this.load(options.bookmarks);
    this.listen(map, "moveend", () => this.#put(this.state.bookmarks));
  }

  #camera(): Omit<BookmarkData, "name"> {
    const c = this.#map.getCenter();
    return { center: [c.lng, c.lat], zoom: this.#map.getZoom(), bearing: this.#map.getBearing(), pitch: this.#map.getPitch() };
  }

  /** Sets the list, and as `active` the first bookmark the camera is on (to a millionth of a degree or zoom level). */
  #put(bookmarks: Bookmark[]): void {
    const now = this.#camera();
    const at = (b: Bookmark): boolean =>
      [b.center[0] - now.center[0], b.center[1] - now.center[1], b.zoom - now.zoom, b.bearing - now.bearing, b.pitch - now.pitch].every((d) => Math.abs(d) < 1e-6);
    this.set({ bookmarks, active: bookmarks.find(at)?.id ?? null });
  }

  #edit(id: string, f: (b: Bookmark) => Bookmark): void {
    if (this.state.bookmarks.some((b) => b.id === id)) this.#put(this.state.bookmarks.map((b) => (b.id === id ? f(b) : b)));
  }

  add(name?: string): string {
    if (this.state.bookmarks.length >= this.#limit) fail(`at most ${this.#limit} bookmarks`);
    const id = `b${++this.#count}`;
    this.#put([...this.state.bookmarks, { id, name: checkName(name ?? `Bookmark ${this.#count}`, "bookmark"), ...this.#camera() }]);
    return id;
  }

  remove(id: string): void {
    this.#put(this.state.bookmarks.filter((b) => b.id !== id));
  }

  rename(id: string, name: string): void {
    const checked = checkName(name, "bookmark");
    this.#edit(id, (b) => ({ ...b, name: checked }));
  }

  move(id: string, index: number): void {
    const from = this.state.bookmarks.findIndex((b) => b.id === id);
    if (from < 0 || !Number.isInteger(index)) return;
    const list = this.state.bookmarks.filter((b) => b.id !== id);
    list.splice(Math.min(Math.max(index, 0), list.length), 0, this.state.bookmarks[from]);
    this.#put(list);
  }

  update(id: string): void {
    this.#edit(id, (b) => ({ ...b, ...this.#camera() }));
  }

  goTo(id: string): void {
    const b = this.state.bookmarks.find((x) => x.id === id);
    if (!b) return;
    const camera = { center: b.center, zoom: b.zoom, bearing: b.bearing, pitch: b.pitch };
    if (this.#animate === "fly") this.#map.flyTo(camera);
    else if (this.#animate === "ease") this.#map.easeTo(camera);
    else this.#map.jumpTo(camera);
  }

  toJSON(): BookmarkData[] {
    return this.state.bookmarks.map(({ name, center, zoom, bearing, pitch }) => ({ name, center: [center[0], center[1]], zoom, bearing, pitch }));
  }

  load(json: unknown): void {
    this.#put(parseBookmarks(json, this.#limit).map((b) => ({ id: `b${++this.#count}`, ...b })));
  }
}

export function createBookmarks(map: Map, options: BookmarksOptions = {}): Bookmarks {
  return new BookmarksStore(map, options);
}
