// mbt-map/ui's syncMaps vs @mapbox/mapbox-gl-sync-move 0.4.0 in Node, on mocked maps whose `jumpTo` fires `move` at
// once: every call each makes, in order, for random moves on 2 to 5 maps and after stopping (COMMANDS.md).
// Writes bench/results/sync-golden.json; must stay 0 differ.
import { writeFile } from "node:fs/promises";
import path from "node:path";
import reference from "@mapbox/mapbox-gl-sync-move";
import { syncMaps } from "../../npm/src/ui/sync.ts";
import { ROOT } from "../lib/root.mjs";

/** A map that records what is asked of it in `log` and tells its `move` listeners of each `jumpTo`. */
function mockMap(name, log) {
  const listeners = [];
  const camera = { center: { lng: 0, lat: 0 }, zoom: 0, bearing: 0, pitch: 0 };
  const fire = () => [...listeners].forEach((f) => f());
  return {
    on(type, f) {
      log.push(`${name}.on(${type})`);
      listeners.push(f);
    },
    off(type, f) {
      log.push(`${name}.off(${type})`);
      const i = listeners.indexOf(f);
      if (i >= 0) listeners.splice(i, 1);
    },
    getCenter: () => (log.push(`${name}.getCenter`), camera.center),
    getZoom: () => (log.push(`${name}.getZoom`), camera.zoom),
    getBearing: () => (log.push(`${name}.getBearing`), camera.bearing),
    getPitch: () => (log.push(`${name}.getPitch`), camera.pitch),
    jumpTo(to) {
      log.push(`${name}.jumpTo(${JSON.stringify(to)})`);
      Object.assign(camera, to);
      fire();
    },
    user(to) {
      log.push(`${name}.user`);
      Object.assign(camera, to);
      fire();
    },
    listeners: () => listeners.length,
    camera: () => JSON.stringify(camera),
  };
}

let seed = 7;
const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;

/** The log of `sync` over `count` maps through `moves` user moves, a stop, and one more move. */
function run(sync, count, moves) {
  const log = [];
  const maps = Array.from({ length: count }, (_, i) => mockMap(`m${i}`, log));
  const stop = sync(maps);
  for (const [i, to] of moves) maps[i].user(to);
  log.push(`cameras ${maps.map((m) => m.camera()).join(" ")}`);
  stop();
  log.push(`listeners ${maps.map((m) => m.listeners()).join(" ")}`);
  maps[0].user({ zoom: 3 });
  log.push(`cameras ${maps.map((m) => m.camera()).join(" ")}`);
  return log;
}

const results = {};
let differ = 0;
for (const count of [2, 3, 5]) {
  const moves = Array.from({ length: 200 }, () => [
    Math.floor(random() * count),
    { center: { lng: random() * 360 - 180, lat: random() * 170 - 85 }, zoom: random() * 20, bearing: random() * 360 - 180, pitch: random() * 60 },
  ]);
  const mine = run(syncMaps, count, moves);
  const theirs = run(reference, count, moves);
  const first = mine.findIndex((line, i) => line !== theirs[i]);
  const same = mine.length === theirs.length && first < 0;
  if (!same) differ++;
  results[`${count} maps`] = { calls: theirs.length, ok: same, ...(same ? {} : { at: first, mine: mine[first], theirs: theirs[first] }) };
}
await writeFile(path.join(ROOT, "bench/results/sync-golden.json"), JSON.stringify({ env: { reference: "@mapbox/mapbox-gl-sync-move 0.4.0", node: process.version }, differ, results }, null, 2) + "\n");
console.log(JSON.stringify(results));
console.log(`sync:golden ${differ} differ`);
if (differ) process.exit(1);
