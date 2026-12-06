import { Map } from "mbt-map";
import { createOverview } from "mbt-map/ui";

const pale = {
  version: 8,
  sources: {
    pale: {
      type: "raster",
      tiles: ["https://cyberjapandata.gsi.go.jp/xyz/pale/{z}/{x}/{y}.png"],
      tileSize: 256,
      minzoom: 2,
      maxzoom: 18,
      attribution: "国土地理院",
    },
  },
  layers: [{ id: "pale", type: "raster", source: "pale" }],
};

const map = new Map({ container: "map", style: pale, center: [139.7671, 35.6812], zoom: 13, bearing: -20, pitch: 50 });
// The overview is a map of its own: not interactive, and one worker is enough for it.
const small = new Map({ container: "overview", style: pale, interactive: false, workerCount: 1, attributionControl: false });
await Promise.all([map.once("load"), small.once("load")]);

const overview = createOverview(map, small, { zoomOffset: -4 });
const polygon = (ring) => ({ type: "Feature", properties: {}, geometry: { type: "Polygon", coordinates: [ring] } });
small.addSource("footprint", { type: "geojson", data: polygon(overview.state.footprint) });
small.addLayer({ id: "footprint", type: "fill", source: "footprint", paint: { "fill-color": "#e4572e", "fill-opacity": 0.25 } });
small.addLayer({ id: "footprint-edge", type: "line", source: "footprint", paint: { "line-color": "#e4572e", "line-width": 2 } });
overview.subscribe((s) => small.getSource("footprint").setData(polygon(s.footprint)));

// A click eases the main map there; a drag carries it along.
let dragging = false;
small.on("mousedown", () => (dragging = true));
small.on("mousemove", (e) => dragging && overview.moveTo(e.lngLat));
small.on("click", (e) => overview.moveTo(e.lngLat, true));
window.addEventListener("mouseup", () => (dragging = false));
