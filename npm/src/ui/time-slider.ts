// A time slider without its look: the stop it stands on, the extent of time that
// shows, and playing through the stops. `applyTimeFilter` gives the extent to layers.
import type { Map } from "../index";
import { Store, type Controller } from "./controller.ts";
import { lastTimeIndex, timeExtent, timeFilter, timeStops, type TimeMode, type TimeStops } from "./time.ts";

/**
 * `index`: the stop the slider stands on, from 0 to `lastIndex`; `extent`: the times that show
 * there, both ends included; `rate`: milliseconds a stop shows while `playing`.
 */
export interface TimeSliderState {
  stops: number[];
  mode: TimeMode;
  index: number;
  lastIndex: number;
  extent: [number, number];
  playing: boolean;
  rate: number;
  loop: boolean;
  canNext: boolean;
  canPrevious: boolean;
}

/**
 * `stops`: where the slider stops (times are numbers in the unit of the data); `mode` (default
 * `"instant"`); `window`: the stops a `"window"` spans (default 1); `index` (default 0); `rate`
 * (default 1000); `loop`: play again from the first stop after the last (default false);
 * `settle()`: awaited after each step of playing before the next is timed, e.g.
 * `() => map.once("idle")` to let the map draw every step.
 */
export interface TimeSliderOptions {
  stops: TimeStops;
  mode?: TimeMode;
  window?: number;
  index?: number;
  rate?: number;
  loop?: boolean;
  settle?: () => unknown;
}

export interface TimeSlider extends Controller<TimeSliderState> {
  setIndex(index: number): void;
  next(): void;
  previous(): void;
  /** Plays on from the current stop, or from the first when standing on the last. */
  play(): void;
  pause(): void;
  toggle(): void;
  setMode(mode: TimeMode): void;
  setRate(rate: number): void;
  setLoop(loop: boolean): void;
}

const MODES: TimeMode[] = ["instant", "window", "cumulative-from-start", "cumulative-from-end"];

function checkMode(mode: TimeMode): TimeMode {
  if (!MODES.includes(mode)) throw new Error(`mbt-map: unknown time slider mode: ${mode}`);
  return mode;
}

function checkRate(rate: number): number {
  if (!(rate > 0 && Number.isFinite(rate))) throw new Error(`mbt-map: a time slider's rate must be a positive number: ${rate}`);
  return rate;
}

class TimeSliderStore extends Store<TimeSliderState> implements TimeSlider {
  #window: number;
  #settle: (() => unknown) | undefined;
  #timer: ReturnType<typeof setTimeout> | undefined;
  /** Counts play and pause, so a step that was settling when one came is dropped. */
  #run = 0;

  constructor(options: TimeSliderOptions) {
    const stops = timeStops(options.stops);
    const window = options.window ?? 1;
    if (!Number.isInteger(window) || window < 1 || window > stops.length - 1) {
      throw new Error(`mbt-map: a time slider's window must be a whole number of stops from 1 to ${stops.length - 1}: ${window}`);
    }
    const mode = checkMode(options.mode ?? "instant");
    super({
      stops,
      mode,
      index: 0,
      lastIndex: 0,
      extent: [stops[0], stops[0]],
      playing: false,
      rate: checkRate(options.rate ?? 1000),
      loop: options.loop ?? false,
      canNext: false,
      canPrevious: false,
    });
    this.#window = window;
    this.#settle = options.settle;
    this.#place(mode, options.index ?? 0);
    this.onDestroy(() => this.pause());
  }

  #place(mode: TimeMode, index: number, loop = this.state.loop): void {
    const { stops } = this.state;
    const lastIndex = lastTimeIndex(stops, mode, this.#window);
    const i = Math.min(Math.max(Math.round(index) || 0, 0), lastIndex);
    const extent = timeExtent(stops, mode, i, this.#window);
    const same = this.state.extent[0] === extent[0] && this.state.extent[1] === extent[1];
    this.set({ mode, loop, index: i, lastIndex, extent: same ? this.state.extent : extent, canNext: loop || i < lastIndex, canPrevious: loop || i > 0 });
  }

  setIndex(index: number): void {
    this.#place(this.state.mode, index);
  }

  next(): void {
    const { index, lastIndex, loop } = this.state;
    this.setIndex(index < lastIndex ? index + 1 : loop ? 0 : index);
  }

  previous(): void {
    const { index, lastIndex, loop } = this.state;
    this.setIndex(index > 0 ? index - 1 : loop ? lastIndex : index);
  }

  play(): void {
    if (this.state.playing) return;
    if (this.state.index === this.state.lastIndex) this.setIndex(0);
    this.set({ playing: true });
    this.#schedule(++this.#run);
  }

  pause(): void {
    this.#run++;
    clearTimeout(this.#timer);
    this.set({ playing: false });
  }

  toggle(): void {
    if (this.state.playing) this.pause();
    else this.play();
  }

  #schedule(run: number): void {
    this.#timer = setTimeout(async () => {
      this.next();
      try {
        await this.#settle?.();
      } catch {
        // A step that failed to settle still lets the next one come.
      }
      if (run !== this.#run) return;
      if (this.state.canNext) this.#schedule(run);
      else this.pause();
    }, this.state.rate);
  }

  setMode(mode: TimeMode): void {
    this.#place(checkMode(mode), this.state.index);
  }

  setRate(rate: number): void {
    this.set({ rate: checkRate(rate) });
  }

  setLoop(loop: boolean): void {
    this.#place(this.state.mode, this.state.index, loop);
  }
}

export function createTimeSlider(options: TimeSliderOptions): TimeSlider {
  return new TimeSliderStore(options);
}

/** `start`: the property holding a feature's time; `end`: the one holding the end of its span, if it has one. */
export interface TimeFields {
  start: string;
  end?: string;
}

/** Sets the filters of several layers: at once where the map can (mbt-map's), else one by one (MapLibre's). */
function setFilters(map: Map, filters: [string, unknown][]): void {
  if (typeof map.setFilters === "function") map.setFilters(filters);
  else for (const [id, filter] of filters) map.setFilter(id, filter);
}

/**
 * Keeps `layers` of `map` filtered to `slider`'s extent, each layer's own filter (an expression)
 * still applying, from now until the returned function is called, which gives the filters back.
 */
export function applyTimeFilter(map: Map, layers: string[], slider: TimeSlider, fields: TimeFields): () => void {
  const own = layers.map((id) => map.getFilter(id));
  const apply = (extent: [number, number]): void => {
    const time = timeFilter(extent, fields.start, fields.end);
    setFilters(map, layers.map((id, i): [string, unknown] => [id, own[i] == null ? time : ["all", own[i], time]]));
  };
  let shown = slider.state.extent;
  apply(shown);
  const off = slider.subscribe((s) => {
    if (s.extent !== shown) apply((shown = s.extent));
  });
  return () => {
    off();
    setFilters(map, layers.flatMap((id, i): [string, unknown][] => (map.getLayer(id) ? [[id, own[i] ?? undefined]] : [])));
  };
}
