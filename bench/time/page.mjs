// One engine (`?engine=mbtmap|maplibre`) and one scene (`?scene=`) for bench/time/run.mjs:
// `window.__step(k)` gives the scene's layer the time filter of extent [0, k] and resolves at `idle`.
import { timeFilter } from "/npm/dist/ui.js";

const params = new URLSearchParams(location.search);
const engine = params.get("engine");
const scene = params.get("scene");

/** `n` points around Tokyo Station with a time `t` of 0 to 99, the same ones for a given `n`. */
function points(n) {
  let seed = 1;
  const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
  const features = [];
  for (let i = 0; i < n; i++) {
    features.push({ type: "Feature", properties: { t: i % 100 }, geometry: { type: "Point", coordinates: [139.7671 + (random() - 0.5) * 0.08, 35.6812 + (random() - 0.5) * 0.05] } });
  }
  return { type: "FeatureCollection", features };
}

let style;
let layer;
let field;
if (scene === "tiles") {
  style = JSON.parse((await (await fetch("/bench/pages/basic/style.json")).text()).replaceAll('"/bench/', `"${location.origin}/bench/`));
  style.layers = style.layers.filter((l) => l.type !== "symbol");
  layer = "road";
  field = "rdCtg";
} else {
  style = {
    version: 8,
    sources: { points: { type: "geojson", data: points(Number(scene.replace("points-", ""))) } },
    layers: [
      { id: "bg", type: "background", paint: { "background-color": "#ffffff" } },
      { id: "points", type: "circle", source: "points", paint: { "circle-radius": 3, "circle-color": "#e4572e" } },
    ],
  };
  layer = "points";
  field = "t";
}

const options = { container: "map", style, center: [139.7671, 35.6812], zoom: 14 };
const { Map } = engine === "maplibre" ? await import("/bench/node_modules/maplibre-gl/dist/maplibre-gl.mjs") : await import("/npm/dist/index.js");
const map = new Map(engine === "maplibre" ? { ...options, fadeDuration: 0 } : options);
const idle = () => new Promise((resolve) => map.once("idle", resolve));
await idle();

window.__step = async (k) => {
  const t0 = performance.now();
  map.setFilter(layer, timeFilter([0, k], field));
  await idle();
  return performance.now() - t0;
};
window.__drawn = async () => (await map.queryRenderedFeatures({ layers: [layer] })).length;
window.__ready = true;
