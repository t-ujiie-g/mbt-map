// A swipe between two stacked maps without its look: where the divider is, the
// clip of each side, and the divider's keys and dragging.
import { Store, type Controller } from "./controller.ts";

/** `"vertical"`: a vertical divider, the first map left of it; `"horizontal"`: the first map above it. */
export type SwipeOrientation = "vertical" | "horizontal";

/**
 * `position`: the divider, from 0 (the start edge) to 1; `clip.before` / `clip.after`: CSS
 * `clip-path` values for the first map's container and the second's; `valueNow`: the position as
 * a whole percentage, for `aria-valuenow` of a `role="separator"`.
 */
export interface SwipeState {
  position: number;
  orientation: SwipeOrientation;
  dragging: boolean;
  clip: { before: string; after: string };
  valueNow: number;
}

/** `position` (default 0.5); `orientation` (default `"vertical"`); `keyStep`: an arrow key's move (default 0.02); `pageStep`: Page Up and Page Down's (default 0.1). */
export interface SwipeOptions {
  position?: number;
  orientation?: SwipeOrientation;
  keyStep?: number;
  pageStep?: number;
}

/** A box on the page, as `getBoundingClientRect` gives it. */
export interface SwipeBox {
  left: number;
  top: number;
  width: number;
  height: number;
}

/** A key event, as far as the divider reads it. */
export interface SwipeKey {
  key: string;
  isComposing?: boolean;
  keyCode?: number;
  preventDefault?(): void;
}

export interface Swipe extends Controller<SwipeState> {
  /** Clamped to 0–1; anything but a number is ignored. */
  setPosition(position: number): void;
  setOrientation(orientation: SwipeOrientation): void;
  /** Moves the divider by `delta` (of 0–1). */
  step(delta: number): void;
  /**
   * The divider's keys: the arrows along its axis, Page Up and Page Down, Home and End. True when
   * the key was one of them (its default is then prevented); keys of an IME composition are left.
   */
  key(event: SwipeKey): boolean;
  dragStart(): void;
  /** While dragging, puts the divider under the pointer at client `x`, `y`, `box` being the maps' box. */
  dragTo(x: number, y: number, box: SwipeBox): void;
  dragEnd(): void;
}

/** Where client `x`, `y` lies across `box` along the swipe's axis, from 0 to 1. */
export function swipePosition(orientation: SwipeOrientation, x: number, y: number, box: SwipeBox): number {
  const p = orientation === "vertical" ? (x - box.left) / box.width : (y - box.top) / box.height;
  return Math.min(Math.max(p, 0), 1);
}

/** The `clip-path` of each side with the divider at `position`. */
export function swipeClip(orientation: SwipeOrientation, position: number): { before: string; after: string } {
  const at = +(position * 100).toFixed(4);
  const rest = +(100 - at).toFixed(4);
  return orientation === "vertical"
    ? { before: `inset(0 ${rest}% 0 0)`, after: `inset(0 0 0 ${at}%)` }
    : { before: `inset(0 0 ${rest}% 0)`, after: `inset(${at}% 0 0 0)` };
}

function checkOrientation(orientation: SwipeOrientation): SwipeOrientation {
  if (orientation !== "vertical" && orientation !== "horizontal") throw new Error(`mbt-map: unknown swipe orientation: ${orientation}`);
  return orientation;
}

function checkStep(step: number, what: string): number {
  if (!(typeof step === "number" && step > 0 && step <= 1)) throw new Error(`mbt-map: a swipe's ${what} must be a number over 0, at most 1: ${step}`);
  return step;
}

class SwipeStore extends Store<SwipeState> implements Swipe {
  #keyStep: number;
  #pageStep: number;

  constructor(options: SwipeOptions) {
    const orientation = checkOrientation(options.orientation ?? "vertical");
    const position = options.position ?? 0.5;
    if (!(typeof position === "number" && position >= 0 && position <= 1)) throw new Error(`mbt-map: a swipe's position must be a number from 0 to 1: ${position}`);
    super({ position, orientation, dragging: false, clip: swipeClip(orientation, position), valueNow: Math.round(position * 100) });
    this.#keyStep = checkStep(options.keyStep ?? 0.02, "keyStep");
    this.#pageStep = checkStep(options.pageStep ?? 0.1, "pageStep");
  }

  #place(position: number, orientation: SwipeOrientation): void {
    if (typeof position !== "number" || Number.isNaN(position)) return;
    const p = Math.min(Math.max(position, 0), 1);
    if (p === this.state.position && orientation === this.state.orientation) return;
    this.set({ position: p, orientation, clip: swipeClip(orientation, p), valueNow: Math.round(p * 100) });
  }

  setPosition(position: number): void {
    this.#place(position, this.state.orientation);
  }

  setOrientation(orientation: SwipeOrientation): void {
    this.#place(this.state.position, checkOrientation(orientation));
  }

  step(delta: number): void {
    this.#place(this.state.position + delta, this.state.orientation);
  }

  key(event: SwipeKey): boolean {
    if (event.isComposing || event.keyCode === 229) return false;
    const [back, forth] = this.state.orientation === "vertical" ? ["ArrowLeft", "ArrowRight"] : ["ArrowUp", "ArrowDown"];
    const { position } = this.state;
    const keys: Record<string, number> = {
      [back]: position - this.#keyStep,
      [forth]: position + this.#keyStep,
      PageUp: position - this.#pageStep,
      PageDown: position + this.#pageStep,
      Home: 0,
      End: 1,
    };
    const to = Object.hasOwn(keys, event.key) ? keys[event.key] : undefined;
    if (to === undefined) return false;
    event.preventDefault?.();
    this.setPosition(to);
    return true;
  }

  dragStart(): void {
    this.set({ dragging: true });
  }

  dragTo(x: number, y: number, box: SwipeBox): void {
    if (this.state.dragging) this.setPosition(swipePosition(this.state.orientation, x, y, box));
  }

  dragEnd(): void {
    this.set({ dragging: false });
  }
}

export function createSwipe(options: SwipeOptions = {}): Swipe {
  return new SwipeStore(options);
}
