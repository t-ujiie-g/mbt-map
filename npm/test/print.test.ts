import assert from "node:assert/strict";
import test from "node:test";
import { createPrint } from "../src/print.ts";

/** An 800 x 600 map at zoom 10 over (0, 0) where a CSS pixel is 0.001° each way. */
function fakeMap() {
  const listeners = new Map<string, Set<() => void>>();
  const map = {
    zoom: 10,
    center: { lng: 0, lat: 0 },
    on: (t: string, f: () => void) => void (listeners.get(t) ?? listeners.set(t, new Set()).get(t)!).add(f),
    off: (t: string, f: () => void) => void listeners.get(t)?.delete(f),
    fire: (t: string) => [...(listeners.get(t) ?? [])].forEach((f) => f()),
    getCanvas: () => ({ clientWidth: 800, clientHeight: 600 }),
    getCenter: () => map.center,
    getZoom: () => map.zoom,
    project: (p: { lng: number; lat: number }) => ({ x: 400 + (p.lng - map.center.lng) * 1000, y: 300 - (p.lat - map.center.lat) * 1000 }),
    unproject: ([x, y]: [number, number]) => ({ lng: map.center.lng + (x - 400) / 1000, lat: map.center.lat - (y - 300) / 1000 }),
  };
  return map;
}

const close = (a: number, b: number, e = 1e-9) => assert.ok(Math.abs(a - b) <= e, `${a} vs ${b}`);
const SCREEN = [(800 / 96) * 25.4, (600 / 96) * 25.4] as [number, number];

test("createPrint: without a scale the frame is the screen's width of ground", () => {
  const c = createPrint(fakeMap() as never, { paper: SCREEN, margin: 0 });
  const s = c.state;
  assert.deepEqual([s.layout.css, s.zoom, s.fixedScale, s.bar, s.printing, s.progress], [{ width: 800, height: 600 }, 10, null, null, false, 0]);
  close(s.scale, (2 * Math.PI * 6378137) / (512 * 1024) / (0.0254 / 96), 1e-6);
  const expected = [[-0.4, 0.3], [0.4, 0.3], [0.4, -0.3], [-0.4, -0.3], [-0.4, 0.3]];
  s.frame.forEach((p, i) => (close(p[0], expected[i][0]), close(p[1], expected[i][1])));
  const wide = createPrint(fakeMap() as never, { paper: [SCREEN[0] * 2, SCREEN[1]], margin: 0 }).state;
  assert.equal(wide.zoom, 11);
  close(wide.frame[1][0], 0.4);
  close(wide.frame[1][1], 0.15);
});

test("createPrint: a fixed scale sets the zoom; the frame and the bar follow the map", () => {
  const map = fakeMap();
  const c = createPrint(map as never, { paper: "A4", scale: 50000, scaleBar: {} });
  close(c.state.zoom, Math.log2((2 * Math.PI * 6378137) / (512 * 50000 * (0.0254 / 96))));
  assert.deepEqual([c.state.scale, c.state.fixedScale, c.state.bar], [50000, 50000, { meters: 2000, width: 40, label: "2 km" }]);
  const { frame, bar, zoom } = c.state;
  let calls = 0;
  c.subscribe(() => calls++);
  map.fire("move");
  assert.equal(calls, 0);
  map.center = { lng: 0, lat: 60 };
  map.fire("move");
  assert.equal(calls, 1);
  close(c.state.zoom, zoom - 1, 1e-9);
  assert.notEqual(c.state.frame, frame);
  assert.equal(c.state.bar, bar);
  c.setScale(null);
  assert.deepEqual([c.state.fixedScale, c.state.zoom], [null, 10 + Math.log2(c.state.layout.css.width / 800)]);
  c.setScale(25000);
  assert.deepEqual(c.state.bar, { meters: 1000, width: 40, label: "1 km" });
  // The bar's box holds a millimeter of paper each side of it.
  c.setPage({ scaleBar: { maxWidth: 41.9 } });
  assert.equal(c.state.bar!.meters, 500);
  c.setPage({ scaleBar: { maxWidth: 42 } });
  assert.equal(c.state.bar!.meters, 1000);
  c.destroy();
  map.center = { lng: 5, lat: 5 };
  map.fire("move");
  assert.ok(c.state.frame[0][1] > 50, "the frame stays where it was");
});

test("createPrint: setPage lays the page out again; a refused page or scale keeps the state", () => {
  const c = createPrint(fakeMap() as never, { paper: "A4" });
  c.setPage({ orientation: "landscape", dpi: 150, title: {} });
  assert.deepEqual([c.state.page, c.state.layout.page, c.state.layout.dpi], [{ paper: "A4", orientation: "landscape", dpi: 150, title: {} }, { width: 297, height: 210 }, 150]);
  assert.ok(c.state.layout.title);
  const before = c.state;
  assert.throws(() => c.setPage({ dpi: 0 }), /dpi/);
  assert.throws(() => c.setPage({ paper: "A2", dpi: 1200 }), /pixels/);
  for (const scale of [0, -1, Number.NaN, Infinity, "25000"]) assert.throws(() => c.setScale(scale as never), /scale/, String(scale));
  assert.equal(c.state, before);
  assert.throws(() => createPrint(fakeMap() as never, { paper: "A4", scale: 0 }), /scale/);
  assert.throws(() => createPrint(fakeMap() as never, { paper: "B9" as never }), /paper/);
});
