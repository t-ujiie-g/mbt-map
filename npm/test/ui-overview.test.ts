import assert from "node:assert/strict";
import test from "node:test";
import { MAX_FOOTPRINT_SAMPLES, createOverview, viewFootprint } from "../src/ui/overview.ts";
import { MAX_BOOKMARK_NAME, createBookmarks, parseBookmarks } from "../src/ui/bookmarks.ts";

/** A 100 x 100 map where pixel (x, y) is ground (x, -y) below pixel row `horizon`, and above it a point that projects elsewhere. */
function flatMap(horizon = 0) {
  const listeners = new Map<string, Set<() => void>>();
  const camera = { center: { lng: 50, lat: -50 }, zoom: 10, bearing: 20, pitch: 0 };
  const map = {
    camera,
    jumps: [] as object[],
    eases: [] as object[],
    flights: [] as object[],
    on: (t: string, f: () => void) => void (listeners.get(t) ?? listeners.set(t, new Set()).get(t)!).add(f),
    off: (t: string, f: () => void) => void listeners.get(t)?.delete(f),
    fire: (t: string) => [...(listeners.get(t) ?? [])].forEach((f) => f()),
    getCanvas: () => ({ clientWidth: 100, clientHeight: 100 }),
    bounds: [-1e9, -1e9, 1e9, 1e9],
    getBounds: () => ({ getWest: () => map.bounds[0], getSouth: () => map.bounds[1], getEast: () => map.bounds[2], getNorth: () => map.bounds[3] }),
    getCenter: () => camera.center,
    getZoom: () => camera.zoom,
    getBearing: () => camera.bearing,
    getPitch: () => camera.pitch,
    project: ([lng, lat]: [number, number]) => ({ x: lng, y: -lat }),
    unproject: ([x, y]: [number, number]) => (y >= horizon ? { lng: x, lat: -y } : { lng: x + 1000, lat: -y }),
    jumpTo(to: Record<string, unknown>) {
      map.jumps.push(to);
      map.apply(to);
    },
    easeTo: (to: object) => void map.eases.push(to),
    flyTo: (to: object) => void map.flights.push(to),
    apply(to: Record<string, unknown>) {
      const c = to.center as [number, number] | { lng: number; lat: number } | undefined;
      if (c) camera.center = Array.isArray(c) ? { lng: c[0], lat: c[1] } : c;
      for (const k of ["zoom", "bearing", "pitch"] as const) if (typeof to[k] === "number") camera[k] = to[k] as number;
      map.fire("move");
      map.fire("moveend");
    },
  };
  return map;
}

test("viewFootprint: the canvas's edge when all of it is ground, closed", () => {
  assert.deepEqual(viewFootprint(flatMap(), 2), [[0, -0], [50, -0], [100, -0], [100, -50], [100, -100], [50, -100], [0, -100], [0, -50], [0, -0]]);
  assert.equal(viewFootprint(flatMap()).length, 33);
  assert.equal(viewFootprint(flatMap(), 1).length, 5);
});

test("viewFootprint: points above the horizon come down to it, toward the center", () => {
  const ring = viewFootprint(flatMap(20), 2);
  assert.equal(ring.length, 9);
  const [corner, top, , right] = ring;
  assert.ok(corner[1] <= -20 && corner[1] > -21.01, `corner ${corner}`);
  assert.ok(Math.abs(corner[0] + corner[1]) < 1e-9, `on the diagonal: ${corner}`);
  assert.ok(top[0] === 50 && top[1] <= -20 && top[1] > -21.01, `top ${top}`);
  assert.deepEqual(right, [100, -50]);
  for (const [, lat] of ring) assert.ok(lat <= -20);
});

test("viewFootprint: ground outside the map's bounds is left out", () => {
  const map = flatMap();
  map.bounds = [0, -100, 100, -30];
  const ring = viewFootprint(map, 2);
  for (const [, lat] of ring) assert.ok(lat <= -30 && lat >= -100, `${lat}`);
  assert.ok(ring[1][1] > -31.01, `top ${ring[1]}`);
  assert.deepEqual(ring[4], [100, -100]);
});

test("viewFootprint: wrapped longitudes are unwrapped around the center", () => {
  const map = flatMap();
  map.camera.center = { lng: 170, lat: -50 };
  const wrap = (lng: number) => ((((lng + 180) % 360) + 360) % 360) - 180;
  map.project = ([lng, lat]) => ({ x: ((((lng - 120 + 180) % 360) + 360) % 360) - 180, y: -lat });
  map.unproject = ([x, y]) => ({ lng: wrap(x + 120), lat: -y });
  assert.deepEqual(viewFootprint(map, 1), [[120, -0], [220, -0], [220, -100], [120, -100], [120, -0]]);
  map.camera.center = { lng: -190, lat: -50 };
  assert.deepEqual(viewFootprint(map, 1), [[-240, -0], [-140, -0], [-140, -100], [-240, -100], [-240, -0]]);
});

test("viewFootprint: a map that has not started gives its center", () => {
  const map = flatMap();
  map.project = () => ({ x: Number.NaN, y: Number.NaN });
  map.unproject = () => ({ lng: Number.NaN, lat: Number.NaN });
  assert.deepEqual(viewFootprint(map, 1), [[50, -50], [50, -50], [50, -50], [50, -50], [50, -50]]);
});

test("createOverview: the overview follows the center at the zoom offset, north up", () => {
  const [map, overview] = [flatMap(), flatMap()];
  const c = createOverview(map as never, overview as never);
  assert.deepEqual(overview.jumps, [{ center: { lng: 50, lat: -50 }, zoom: 6, bearing: 0, pitch: 0 }]);
  assert.deepEqual([c.state.zoom, c.state.footprint.length], [6, 33]);
  let calls = 0;
  c.subscribe(() => calls++);
  map.apply({ center: [10, -10], zoom: 2 });
  assert.deepEqual(overview.jumps[1], { center: { lng: 10, lat: -10 }, zoom: 0, bearing: 0, pitch: 0 });
  assert.equal(calls, 1);
  c.setZoomOffset(1);
  assert.equal(c.state.zoom, 3);
  assert.throws(() => c.setZoomOffset(Number.NaN), /zoom offset/);
  c.destroy();
  map.apply({ zoom: 9 });
  assert.equal(overview.jumps.length, 3);
});

test("createOverview: followBearing, samples, and a bad offset refused", () => {
  const [map, overview] = [flatMap(), flatMap()];
  const c = createOverview(map as never, overview as never, { zoomOffset: -2, followBearing: true, samples: 1 });
  assert.deepEqual(overview.jumps[0], { center: { lng: 50, lat: -50 }, zoom: 8, bearing: 20, pitch: 0 });
  assert.equal(c.state.footprint.length, 5);
  assert.throws(() => createOverview(map as never, overview as never, { zoomOffset: "1" as never }), /zoom offset/);
  for (const samples of [0, 1.5, Number.NaN, Number.POSITIVE_INFINITY, MAX_FOOTPRINT_SAMPLES + 1]) {
    assert.throws(() => createOverview(map as never, overview as never, { samples }), /samples/);
    assert.throws(() => viewFootprint(map, samples), /samples/);
  }
  assert.equal(viewFootprint(map, MAX_FOOTPRINT_SAMPLES).length, 4 * MAX_FOOTPRINT_SAMPLES + 1);
});

test("createOverview: moveTo moves the main map, eased when asked", () => {
  const [map, overview] = [flatMap(), flatMap()];
  const c = createOverview(map as never, overview as never);
  c.moveTo([7, -7]);
  assert.deepEqual(map.jumps, [{ center: [7, -7] }]);
  assert.deepEqual(overview.jumps[1], { center: { lng: 7, lat: -7 }, zoom: 6, bearing: 0, pitch: 0 });
  c.moveTo({ lng: 8, lat: -8 }, true);
  assert.deepEqual(map.eases, [{ center: { lng: 8, lat: -8 } }]);
});

const tokyo = { name: "Tokyo", center: [139.7671, 35.6812], zoom: 12, bearing: 0, pitch: 0 };

test("parseBookmarks: a list or its JSON text, copied key by key", () => {
  const given = [{ ...tokyo, extra: 1, id: "x" }];
  const out = parseBookmarks(given);
  assert.deepEqual(out, [tokyo]);
  assert.notEqual(out[0].center, given[0].center);
  assert.deepEqual(parseBookmarks(JSON.stringify([tokyo])), [tokyo]);
  assert.deepEqual(parseBookmarks([]), []);
  const polluted = parseBookmarks('[{"__proto__": {"hacked": true}, "name": "a", "center": [0, 0], "zoom": 1, "bearing": 0, "pitch": 0}]');
  assert.deepEqual(Object.keys(polluted[0]), ["name", "center", "zoom", "bearing", "pitch"]);
  assert.equal(({} as Record<string, unknown>).hacked, undefined);
});

test("parseBookmarks: refuses what is not a list of named cameras", () => {
  const bad: unknown[] = [
    null,
    {},
    "{}",
    [null],
    [[]],
    ["x"],
    [{ ...tokyo, name: 1 }],
    [{ ...tokyo, name: "x".repeat(MAX_BOOKMARK_NAME + 1) }],
    [{ ...tokyo, name: undefined }],
    [{ ...tokyo, center: [1] }],
    [{ ...tokyo, center: [1, 2, 3] }],
    [{ ...tokyo, center: { lng: 1, lat: 2 } }],
    [{ ...tokyo, center: ["1", 2] }],
    [{ ...tokyo, center: [0, 90.5] }],
    [{ ...tokyo, center: [Infinity, 0] }],
    [{ ...tokyo, zoom: Number.NaN }],
    [{ ...tokyo, zoom: "12" }],
    [{ ...tokyo, bearing: null }],
    [{ ...tokyo, pitch: undefined }],
  ];
  for (const json of bad) assert.throws(() => parseBookmarks(json), /^Error: mbt-map: /, JSON.stringify(json));
  assert.throws(() => parseBookmarks("["), SyntaxError);
  assert.throws(() => parseBookmarks([tokyo, tokyo], 1), /at most 1/);
  assert.equal(parseBookmarks([{ ...tokyo, name: "x".repeat(MAX_BOOKMARK_NAME) }]).length, 1);
});

test("createBookmarks: add, rename, update, move, remove", () => {
  const map = flatMap();
  const c = createBookmarks(map as never);
  const a = c.add();
  assert.deepEqual(c.state, { bookmarks: [{ id: a, name: "Bookmark 1", center: [50, -50], zoom: 10, bearing: 20, pitch: 0 }], active: a });
  map.apply({ center: [1, -2], zoom: 3 });
  assert.equal(c.state.active, null);
  const b = c.add("Second");
  const third = c.add("Third");
  assert.deepEqual([c.state.active, c.state.bookmarks.map((x) => x.name)], [b, ["Bookmark 1", "Second", "Third"]]);
  c.rename(a, "First");
  c.rename("nope", "x");
  assert.throws(() => c.rename(a, 5 as never), /name/);
  assert.equal(c.state.bookmarks[0].name, "First");
  c.update(a);
  assert.deepEqual([c.state.bookmarks[0].center, c.state.active], [[1, -2], a]);
  c.move(a, 2);
  assert.deepEqual(c.state.bookmarks.map((x) => x.name), ["Second", "Third", "First"]);
  c.move(a, -5);
  c.move(third, 99);
  c.move(b, 1.5);
  c.move("nope", 0);
  assert.deepEqual(c.state.bookmarks.map((x) => x.name), ["First", "Second", "Third"]);
  c.remove(b);
  c.remove("nope");
  assert.deepEqual(c.state.bookmarks.map((x) => x.id), [a, third]);
});

test("createBookmarks: goTo by the chosen move; active follows the camera", () => {
  const map = flatMap();
  const c = createBookmarks(map as never, { bookmarks: [tokyo], animate: "jump" });
  const [{ id }] = c.state.bookmarks;
  assert.equal(c.state.active, null);
  c.goTo(id);
  c.goTo("nope");
  assert.deepEqual(map.jumps, [{ center: [139.7671, 35.6812], zoom: 12, bearing: 0, pitch: 0 }]);
  assert.equal(c.state.active, id);
  map.apply({ zoom: 12.5 });
  assert.equal(c.state.active, null);
  createBookmarks(map as never, { bookmarks: [tokyo] }).goTo("b1");
  createBookmarks(map as never, { bookmarks: [tokyo], animate: "ease" }).goTo("b1");
  assert.deepEqual([map.flights.length, map.eases.length], [1, 1]);
  c.destroy();
  map.apply({ center: [139.7671, 35.6812], zoom: 12 });
  assert.equal(c.state.active, null);
});

test("createBookmarks: toJSON and load round-trip; a bad list keeps the old one; the limit holds", () => {
  const map = flatMap();
  const c = createBookmarks(map as never, { limit: 2 });
  c.add("Here");
  const json = JSON.stringify(c);
  assert.deepEqual(JSON.parse(json), [{ name: "Here", center: [50, -50], zoom: 10, bearing: 20, pitch: 0 }]);
  c.load([tokyo, { ...tokyo, name: "Again" }]);
  assert.deepEqual(c.toJSON(), [tokyo, { ...tokyo, name: "Again" }]);
  assert.deepEqual(c.state.bookmarks.map((b) => b.id), ["b2", "b3"]);
  assert.throws(() => c.load([{ ...tokyo, zoom: "x" }]), /bookmark 0/);
  assert.throws(() => c.load([tokyo, tokyo, tokyo]), /at most 2/);
  assert.throws(() => c.add(), /at most 2/);
  assert.equal(c.state.bookmarks.length, 2);
  c.load(json);
  assert.deepEqual(c.toJSON(), JSON.parse(json));
  assert.throws(() => createBookmarks(map as never, { bookmarks: "nope" }), SyntaxError);
  for (const limit of [0, 1.5, Number.NaN, Number.POSITIVE_INFINITY]) assert.throws(() => createBookmarks(map as never, { limit }), /bookmark limit/);
  assert.throws(() => createBookmarks(map as never, { animate: "warp" as never }), /animation/);
});
