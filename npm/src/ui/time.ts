// The arithmetic of a time slider: its stops, the extent a mode shows at a stop
// and the filter that keeps the features of an extent. Import-free.

/**
 * How much of time is shown at stop `i`: `instant` that stop alone, `window` from it to `window`
 * stops later, `cumulative-from-start` everything up to it, `cumulative-from-end` everything from it.
 */
export type TimeMode = "instant" | "window" | "cumulative-from-start" | "cumulative-from-end";

/**
 * Where a slider stops: `count` equal steps across `extent`, a stop every `interval` from the
 * extent's start (and one at its end), or `values` as they are.
 */
export type TimeStops = { extent: [number, number]; count: number } | { extent: [number, number]; interval: number } | { values: number[] };

/** No slider has more stops: an `interval` far smaller than its extent is a mistake, not a request. */
export const MAX_TIME_STOPS = 100_000;

function fail(what: string): never {
  throw new Error(`mbt-map: ${what}`);
}

function extentOf(extent: unknown): [number, number] {
  if (!Array.isArray(extent) || extent.length !== 2 || !extent.every(Number.isFinite) || extent[0] >= extent[1]) {
    fail(`a time extent must be [start, end] with start < end: ${JSON.stringify(extent)}`);
  }
  return [extent[0], extent[1]];
}

/** The stops of `stops`, ascending and distinct; throws on anything else than two or more finite times. */
export function timeStops(stops: TimeStops): number[] {
  let out: number[];
  if ("values" in stops) {
    if (!Array.isArray(stops.values) || !stops.values.every(Number.isFinite)) fail("time stops must be finite numbers");
    if (stops.values.length > MAX_TIME_STOPS) fail(`a time slider takes at most ${MAX_TIME_STOPS} stops`);
    out = [...new Set(stops.values)].sort((a, b) => a - b);
  } else {
    const [start, end] = extentOf(stops.extent);
    const steps = "count" in stops ? stops.count : (end - start) / stops.interval;
    if (!(steps > 0) || ("count" in stops && !Number.isInteger(steps))) fail("a time slider needs a positive count or interval");
    if (!(steps < MAX_TIME_STOPS)) fail(`a time slider takes at most ${MAX_TIME_STOPS} stops`);
    const whole = Math.ceil(steps);
    out = Array.from({ length: whole }, (_, i) => start + ((end - start) * i) / steps);
    out.push(end);
  }
  if (out.length < 2) fail("a time slider needs two stops or more");
  if (out.length > MAX_TIME_STOPS) fail(`a time slider takes at most ${MAX_TIME_STOPS} stops`);
  return out;
}

/** The last stop `mode` can stand on: a window must end on a stop. */
export function lastTimeIndex(stops: number[], mode: TimeMode, window: number): number {
  return stops.length - 1 - (mode === "window" ? window : 0);
}

/** The times `mode` shows at stop `index`, both ends included. */
export function timeExtent(stops: number[], mode: TimeMode, index: number, window: number): [number, number] {
  const at = stops[index];
  if (mode === "window") return [at, stops[index + window]];
  if (mode === "cumulative-from-start") return [stops[0], at];
  if (mode === "cumulative-from-end") return [at, stops[stops.length - 1]];
  return [at, at];
}

/**
 * The filter expression keeping features whose time lies in `extent` (ends included): the number
 * in property `start`, or with `end` the span from `start` to `end` wherever it meets the extent.
 */
export function timeFilter(extent: [number, number], start: string, end: string = start): unknown[] {
  return ["all", ["<=", ["get", start], extent[1]], [">=", ["get", end], extent[0]]];
}
