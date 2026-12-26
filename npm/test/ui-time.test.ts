import assert from "node:assert/strict";
import test from "node:test";
import { MAX_TIME_STOPS, lastTimeIndex, timeExtent, timeFilter, timeStops } from "../src/ui/time.ts";
import { applyTimeFilter, createTimeSlider } from "../src/ui/time-slider.ts";

test("timeStops: count gives equal steps with both ends", () => {
  assert.deepEqual(timeStops({ extent: [2000, 2020], count: 4 }), [2000, 2005, 2010, 2015, 2020]);
  assert.deepEqual(timeStops({ extent: [0, 1], count: 1 }), [0, 1]);
});

test("timeStops: interval steps from the start and ends on the extent's end", () => {
  assert.deepEqual(timeStops({ extent: [0, 10], interval: 5 }), [0, 5, 10]);
  assert.deepEqual(timeStops({ extent: [0, 10], interval: 4 }), [0, 4, 8, 10]);
  assert.deepEqual(timeStops({ extent: [0, 10], interval: 25 }), [0, 10]);
});

test("timeStops: values sorted, repeated ones once", () => {
  assert.deepEqual(timeStops({ values: [3, 1, 2, 3, 1] }), [1, 2, 3]);
});

test("timeStops: refuses what is not two or more finite times", () => {
  const bad: unknown[] = [
    { values: [1] },
    { values: [1, 1] },
    { values: [1, Number.NaN] },
    { values: [1, "2"] },
    { values: "12" },
    { extent: [0, 10], count: 0 },
    { extent: [0, 10], count: 2.5 },
    { extent: [0, 10], count: MAX_TIME_STOPS },
    { values: Array.from({ length: MAX_TIME_STOPS + 1 }, (_, i) => i % 2) },
    { extent: [0, 10], interval: 0 },
    { extent: [0, 10], interval: -1 },
    { extent: [0, 10], interval: Number.NaN },
    { extent: [0, 10], interval: 1e-9 },
    { extent: [10, 0], count: 2 },
    { extent: [0, 0], count: 2 },
    { extent: [0, Infinity], count: 2 },
    { extent: [0], count: 2 },
    { extent: "0,10", count: 2 },
  ];
  for (const stops of bad) assert.throws(() => timeStops(stops as never), /^Error: mbt-map: /, JSON.stringify(stops));
  assert.equal(timeStops({ extent: [0, 10], count: MAX_TIME_STOPS - 1 }).length, MAX_TIME_STOPS);
});

test("timeExtent and lastTimeIndex: each mode's extent at a stop", () => {
  const stops = [10, 20, 30, 40];
  assert.deepEqual(timeExtent(stops, "instant", 2, 1), [30, 30]);
  assert.deepEqual(timeExtent(stops, "window", 1, 2), [20, 40]);
  assert.deepEqual(timeExtent(stops, "cumulative-from-start", 2, 1), [10, 30]);
  assert.deepEqual(timeExtent(stops, "cumulative-from-end", 2, 1), [30, 40]);
  assert.equal(lastTimeIndex(stops, "instant", 2), 3);
  assert.equal(lastTimeIndex(stops, "window", 2), 1);
  assert.equal(lastTimeIndex(stops, "cumulative-from-start", 2), 3);
});

test("timeFilter: a time inside the extent, or a span meeting it", () => {
  assert.deepEqual(timeFilter([5, 9], "t"), ["all", ["<=", ["get", "t"], 9], [">=", ["get", "t"], 5]]);
  assert.deepEqual(timeFilter([5, 9], "from", "to"), ["all", ["<=", ["get", "from"], 9], [">=", ["get", "to"], 5]]);
});

test("createTimeSlider: the first state, and steps that stop at the ends", () => {
  const c = createTimeSlider({ stops: { values: [1, 2, 3] } });
  assert.deepEqual(c.state, {
    stops: [1, 2, 3],
    mode: "instant",
    index: 0,
    lastIndex: 2,
    extent: [1, 1],
    playing: false,
    rate: 1000,
    loop: false,
    canNext: true,
    canPrevious: false,
  });
  const seen: number[] = [];
  c.subscribe((s) => seen.push(s.index));
  c.previous();
  c.next();
  c.next();
  c.next();
  assert.deepEqual(seen, [1, 2]);
  assert.deepEqual([c.state.canNext, c.state.canPrevious, c.state.extent], [false, true, [3, 3]]);
});

test("createTimeSlider: setIndex rounds and clamps; the extent object stays while its times do", () => {
  const c = createTimeSlider({ stops: { values: [1, 2, 3, 4] }, mode: "cumulative-from-end", index: 9 });
  assert.equal(c.state.index, 3);
  const extent = c.state.extent;
  c.setIndex(3.4);
  assert.equal(c.state.extent, extent);
  c.setIndex(-2);
  assert.deepEqual([c.state.index, c.state.extent], [0, [1, 4]]);
  c.setIndex(Number.NaN);
  assert.equal(c.state.index, 0);
  c.setIndex(1.5);
  assert.equal(c.state.index, 2);
});

test("createTimeSlider: a window ends on a stop, and a mode change keeps the stop it can", () => {
  const c = createTimeSlider({ stops: { values: [1, 2, 3, 4] }, mode: "window", window: 2, index: 3 });
  assert.deepEqual([c.state.index, c.state.lastIndex, c.state.extent, c.state.canNext], [1, 1, [2, 4], false]);
  c.setMode("instant");
  assert.deepEqual([c.state.mode, c.state.index, c.state.lastIndex, c.state.extent, c.state.canNext], ["instant", 1, 3, [2, 2], true]);
  c.setIndex(3);
  c.setMode("window");
  assert.deepEqual([c.state.index, c.state.extent], [1, [2, 4]]);
});

test("createTimeSlider: loop wraps both ways", () => {
  const c = createTimeSlider({ stops: { values: [1, 2, 3] }, loop: true });
  assert.deepEqual([c.state.canNext, c.state.canPrevious], [true, true]);
  c.previous();
  assert.equal(c.state.index, 2);
  c.next();
  assert.equal(c.state.index, 0);
  c.setLoop(false);
  assert.deepEqual([c.state.loop, c.state.canPrevious], [false, false]);
});

test("createTimeSlider: refuses bad options", () => {
  const stops = { values: [1, 2, 3] };
  assert.throws(() => createTimeSlider({ stops, window: 3 }), /window/);
  assert.throws(() => createTimeSlider({ stops, window: 0 }), /window/);
  assert.throws(() => createTimeSlider({ stops, window: 1.5 }), /window/);
  assert.throws(() => createTimeSlider({ stops, mode: "range" as never }), /mode/);
  assert.throws(() => createTimeSlider({ stops, rate: 0 }), /rate/);
  const c = createTimeSlider({ stops });
  assert.throws(() => c.setRate(Infinity), /rate/);
  assert.throws(() => c.setMode("range" as never), /mode/);
  assert.deepEqual([c.state.rate, c.state.mode], [1000, "instant"]);
});

test("createTimeSlider: play steps at the rate and pauses on the last stop", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const c = createTimeSlider({ stops: { values: [1, 2, 3] }, rate: 200 });
  c.play();
  assert.equal(c.state.playing, true);
  t.mock.timers.tick(199);
  assert.equal(c.state.index, 0);
  t.mock.timers.tick(1);
  assert.equal(c.state.index, 1);
  await null;
  await null;
  t.mock.timers.tick(200);
  await null;
  await null;
  assert.deepEqual([c.state.index, c.state.playing], [2, false]);
  c.play();
  assert.deepEqual([c.state.index, c.state.playing], [0, true]);
  c.toggle();
  t.mock.timers.tick(1000);
  assert.deepEqual([c.state.index, c.state.playing], [0, false]);
});

test("createTimeSlider: loop plays on from the first stop; destroy stops it", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const c = createTimeSlider({ stops: { values: [1, 2] }, rate: 10, loop: true });
  c.play();
  const seen: number[] = [];
  for (let i = 0; i < 3; i++) {
    t.mock.timers.tick(10);
    seen.push(c.state.index);
    await null;
    await null;
  }
  assert.deepEqual(seen, [1, 0, 1]);
  c.destroy();
  t.mock.timers.tick(100);
  assert.deepEqual([c.state.index, c.state.playing], [1, false]);
});

test("createTimeSlider: the next step waits for settle, and a pause while settling ends the run", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  let release = (): void => {};
  let settles = 0;
  const settle = (): Promise<void> => {
    settles++;
    return new Promise((resolve) => (release = resolve));
  };
  const c = createTimeSlider({ stops: { values: [1, 2, 3, 4] }, rate: 10, settle });
  c.play();
  t.mock.timers.tick(10);
  t.mock.timers.tick(100);
  assert.deepEqual([c.state.index, settles], [1, 1]);
  release();
  await new Promise((resolve) => setImmediate(resolve));
  t.mock.timers.tick(10);
  assert.deepEqual([c.state.index, settles], [2, 2]);
  c.pause();
  c.play();
  release();
  await new Promise((resolve) => setImmediate(resolve));
  t.mock.timers.tick(10);
  assert.deepEqual([c.state.index, settles], [3, 3]);
});

test("createTimeSlider: a settle that rejects does not stop playing", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const c = createTimeSlider({ stops: { values: [1, 2, 3] }, rate: 10, settle: () => Promise.reject(new Error("no")) });
  c.play();
  t.mock.timers.tick(10);
  await new Promise((resolve) => setImmediate(resolve));
  t.mock.timers.tick(10);
  assert.equal(c.state.index, 2);
});

function fakeMap(filters: Record<string, unknown>) {
  const calls: [string, unknown][] = [];
  return {
    calls,
    filters,
    getFilter: (id: string) => filters[id],
    getLayer: (id: string) => (id in filters ? { id } : undefined),
    setFilter(id: string, filter?: unknown) {
      calls.push([id, filter]);
      filters[id] = filter;
    },
  };
}

test("applyTimeFilter: the extent joined to each layer's own filter, and given back", () => {
  const map = fakeMap({ a: undefined, b: ["==", ["get", "kind"], "x"] });
  const c = createTimeSlider({ stops: { values: [1, 2, 3] } });
  const remove = applyTimeFilter(map as never, ["a", "b"], c, { start: "t" });
  assert.deepEqual(map.filters.a, timeFilter([1, 1], "t"));
  assert.deepEqual(map.filters.b, ["all", ["==", ["get", "kind"], "x"], timeFilter([1, 1], "t")]);
  c.next();
  assert.deepEqual(map.filters.b, ["all", ["==", ["get", "kind"], "x"], timeFilter([2, 2], "t")]);
  assert.equal(map.calls.length, 4);
  c.setRate(5);
  c.setIndex(1);
  assert.equal(map.calls.length, 4);
  remove();
  assert.deepEqual(map.filters, { a: undefined, b: ["==", ["get", "kind"], "x"] });
  c.next();
  assert.equal(map.calls.length, 6);
});

test("applyTimeFilter: spans by start and end; a layer removed meanwhile is left alone", () => {
  const map = fakeMap({ a: undefined });
  const c = createTimeSlider({ stops: { values: [1, 2, 3] }, mode: "window" });
  const remove = applyTimeFilter(map as never, ["a"], c, { start: "from", end: "to" });
  assert.deepEqual(map.filters.a, timeFilter([1, 2], "from", "to"));
  delete map.filters.a;
  remove();
  assert.equal(map.calls.length, 1);
});

test("applyTimeFilter: a map that sets several filters at once gets one edit a step", () => {
  const map = { ...fakeMap({ a: undefined, b: ["==", ["get", "kind"], "x"] }), edits: [] as [string, unknown][][] };
  const batched = Object.assign(map, {
    setFilters(filters: [string, unknown][]) {
      map.edits.push(filters);
      for (const [id, filter] of filters) map.filters[id] = filter;
    },
  });
  const c = createTimeSlider({ stops: { values: [1, 2, 3] } });
  const remove = applyTimeFilter(batched as never, ["a", "b"], c, { start: "t" });
  c.next();
  assert.equal(map.edits.length, 2);
  assert.deepEqual(map.edits[1], [["a", timeFilter([2, 2], "t")], ["b", ["all", ["==", ["get", "kind"], "x"], timeFilter([2, 2], "t")]]]);
  delete map.filters.b;
  remove();
  assert.deepEqual(map.edits[2], [["a", undefined]]);
  assert.equal(map.calls.length, 0);
});
