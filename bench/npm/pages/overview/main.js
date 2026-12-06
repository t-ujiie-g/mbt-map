// A map with an overview map over its corner (not interactive, one worker) that draws the main map's
// footprint in red and moves the main map where it is clicked, and bookmarks, for the pack test's overview check.
import { Map } from "mbt-map";
import { createBookmarks, createOverview } from "mbt-map/ui";

const flat = (color) => ({ version: 8, sources: {}, layers: [{ id: "bg", type: "background", paint: { "background-color": color } }] });
const map = new Map({ container: "map", style: flat("#ffffff"), center: [139.7671, 35.6812], zoom: 10, maxPitch: 85, attributionControl: false });
const small = new Map({ container: "overview", style: flat("#0000ff"), interactive: false, workerCount: 1, attributionControl: false });
for (const m of [map, small]) m.on("error", (e) => console.error(e.error));
await Promise.all([map.once("load"), small.once("load")]);

const polygon = (ring) => ({ type: "Feature", properties: {}, geometry: { type: "Polygon", coordinates: [ring] } });
const overview = createOverview(map, small);
small.addSource("footprint", { type: "geojson", data: polygon(overview.state.footprint) });
small.addLayer({ id: "footprint", type: "fill", source: "footprint", paint: { "fill-color": "#ff0000" } });
overview.subscribe((s) => small.getSource("footprint").setData(polygon(s.footprint)));
small.on("click", (e) => overview.moveTo(e.lngLat));

window.__map = map;
window.__small = small;
window.__overview = overview;
window.__bookmarks = createBookmarks(map);
await small.once("idle");
window.__loaded = performance.now();
