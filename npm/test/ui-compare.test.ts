import assert from "node:assert/strict";
import test from "node:test";
import { syncMaps } from "../src/ui/sync.ts";
import { createSwipe, swipeClip, swipePosition } from "../src/ui/swipe.ts";

function fakeMap() {
  const listeners = new Set<() => void>();
  const camera = { center: { lng: 0, lat: 0 }, zoom: 0, bearing: 0, pitch: 0 };
  const map = {
    camera,
    jumps: 0,
    on: (_: string, f: () => void) => void listeners.add(f),
    off: (_: string, f: () => void) => void listeners.delete(f),
    getCenter: () => camera.center,
    getZoom: () => camera.zoom,
    getBearing: () => camera.bearing,
    getPitch: () => camera.pitch,
    jumpTo(to: Partial<typeof camera>) {
      map.jumps++;
      Object.assign(camera, to);
      [...listeners].forEach((f) => f());
    },
    listeners,
  };
  return map;
}

test("syncMaps: a move of any map reaches the others once, and none after stopping", () => {
  const maps = [fakeMap(), fakeMap(), fakeMap()];
  const stop = syncMaps(maps as never);
  maps[1].jumpTo({ center: { lng: 139, lat: 35 }, zoom: 12, bearing: 30, pitch: 40 });
  assert.deepEqual(maps[0].camera, { center: { lng: 139, lat: 35 }, zoom: 12, bearing: 30, pitch: 40 });
  assert.deepEqual(maps[2].camera, maps[0].camera);
  assert.deepEqual(maps.map((m) => m.jumps), [1, 1, 1]);
  maps[2].jumpTo({ zoom: 5 });
  assert.deepEqual(maps.map((m) => m.camera.zoom), [5, 5, 5]);
  assert.deepEqual(maps.map((m) => m.listeners.size), [1, 1, 1]);
  stop();
  assert.deepEqual(maps.map((m) => m.listeners.size), [0, 0, 0]);
  maps[0].jumpTo({ zoom: 9 });
  assert.deepEqual(maps.map((m) => m.camera.zoom), [9, 5, 5]);
});

test("swipeClip: each side's inset, vertical and horizontal", () => {
  assert.deepEqual(swipeClip("vertical", 0.25), { before: "inset(0 75% 0 0)", after: "inset(0 0 0 25%)" });
  assert.deepEqual(swipeClip("horizontal", 0.25), { before: "inset(0 0 75% 0)", after: "inset(25% 0 0 0)" });
  assert.deepEqual(swipeClip("vertical", 1 / 3), { before: "inset(0 66.6667% 0 0)", after: "inset(0 0 0 33.3333%)" });
  assert.deepEqual(swipeClip("vertical", 0), { before: "inset(0 100% 0 0)", after: "inset(0 0 0 0%)" });
});

test("swipePosition: along the axis of the box, clamped", () => {
  const box = { left: 100, top: 50, width: 400, height: 200 };
  assert.equal(swipePosition("vertical", 200, 999, box), 0.25);
  assert.equal(swipePosition("horizontal", 999, 200, box), 0.75);
  assert.equal(swipePosition("vertical", 0, 0, box), 0);
  assert.equal(swipePosition("vertical", 900, 0, box), 1);
});

test("createSwipe: the first state, setPosition clamped, what is not a number ignored", () => {
  const c = createSwipe();
  assert.deepEqual(c.state, { position: 0.5, orientation: "vertical", dragging: false, clip: { before: "inset(0 50% 0 0)", after: "inset(0 0 0 50%)" }, valueNow: 50 });
  let calls = 0;
  c.subscribe(() => calls++);
  c.setPosition(0.5);
  c.setPosition(Number.NaN);
  c.setPosition("0.2" as never);
  assert.equal(calls, 0);
  c.setPosition(1.7);
  assert.deepEqual([c.state.position, c.state.valueNow, c.state.clip.after, calls], [1, 100, "inset(0 0 0 100%)", 1]);
  c.setPosition(-3);
  assert.equal(c.state.position, 0);
  c.step(0.3);
  assert.equal(c.state.position, 0.3);
});

test("createSwipe: options and orientation", () => {
  const c = createSwipe({ position: 0.2, orientation: "horizontal" });
  assert.deepEqual([c.state.position, c.state.clip], [0.2, { before: "inset(0 0 80% 0)", after: "inset(20% 0 0 0)" }]);
  c.setOrientation("vertical");
  assert.deepEqual([c.state.orientation, c.state.clip.before], ["vertical", "inset(0 80% 0 0)"]);
  assert.throws(() => c.setOrientation("diagonal" as never), /orientation/);
  assert.throws(() => createSwipe({ orientation: "x" as never }), /orientation/);
  assert.equal(c.state.orientation, "vertical");
  assert.deepEqual(createSwipe({ position: 0 }).state.clip, { before: "inset(0 100% 0 0)", after: "inset(0 0 0 0%)" });
});

test("createSwipe: a position, key step or page step out of range is refused", () => {
  for (const position of [Number.NaN, -0.1, 1.1, "0.5" as never]) assert.throws(() => createSwipe({ position }), /position/);
  for (const keyStep of [0, -0.1, Number.NaN, 2]) assert.throws(() => createSwipe({ keyStep }), /keyStep/);
  for (const pageStep of [0, -0.1, Number.NaN, 2]) assert.throws(() => createSwipe({ pageStep }), /pageStep/);
});

test("createSwipe: keys along the divider's axis, pages, Home and End", () => {
  const c = createSwipe({ keyStep: 0.1, pageStep: 0.25 });
  let prevented = 0;
  const press = (key: string, more: object = {}) => c.key({ key, preventDefault: () => prevented++, ...more });
  assert.equal(press("ArrowRight"), true);
  assert.equal(c.state.position, 0.6);
  assert.equal(press("ArrowLeft"), true);
  assert.equal(press("ArrowLeft"), true);
  assert.equal(+c.state.position.toFixed(6), 0.4);
  assert.equal(press("ArrowUp"), false);
  assert.equal(press("ArrowDown"), false);
  assert.equal(press("a"), false);
  assert.equal(prevented, 3);
  press("PageDown");
  assert.equal(+c.state.position.toFixed(6), 0.65);
  press("PageUp");
  press("PageUp");
  assert.equal(+c.state.position.toFixed(6), 0.15);
  press("End");
  assert.equal(c.state.position, 1);
  press("Home");
  assert.equal(c.state.position, 0);
  c.setOrientation("horizontal");
  assert.equal(press("ArrowRight"), false);
  assert.equal(press("ArrowDown"), true);
  assert.equal(c.state.position, 0.1);
  assert.equal(press("ArrowUp"), true);
  assert.equal(c.state.position, 0);
  assert.equal(c.key({ key: "End" }), true);
});

test("createSwipe: keys of an IME composition are left alone", () => {
  const c = createSwipe();
  assert.equal(c.key({ key: "ArrowRight", isComposing: true }), false);
  assert.equal(c.key({ key: "ArrowRight", keyCode: 229 }), false);
  assert.equal(c.state.position, 0.5);
});

test("createSwipe: dragTo moves the divider only while dragging", () => {
  const c = createSwipe();
  const box = { left: 0, top: 0, width: 200, height: 100 };
  c.dragTo(50, 0, box);
  assert.equal(c.state.position, 0.5);
  c.dragStart();
  assert.equal(c.state.dragging, true);
  c.dragTo(50, 0, box);
  assert.equal(c.state.position, 0.25);
  c.dragTo(-40, 0, box);
  assert.equal(c.state.position, 0);
  c.dragEnd();
  assert.equal(c.state.dragging, false);
  c.dragTo(150, 0, box);
  assert.equal(c.state.position, 0);
});
