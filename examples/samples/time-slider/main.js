import { Map } from "mbt-map";
import { applyTimeFilter, createTimeSlider } from "mbt-map/ui";

const stations = [
  ["Shinagawa", 1872, 139.7387, 35.6285],
  ["Ueno", 1883, 139.7774, 35.7141],
  ["Shinjuku", 1885, 139.7005, 35.6905],
  ["Shibuya", 1885, 139.7016, 35.658],
  ["Akihabara", 1890, 139.7731, 35.6984],
  ["Ikebukuro", 1903, 139.7109, 35.7295],
  ["Shimbashi", 1909, 139.7583, 35.6663],
  ["Tokyo", 1914, 139.7671, 35.6812],
  ["Kanda", 1919, 139.7709, 35.6918],
  ["Okachimachi", 1925, 139.7747, 35.7075],
  ["Nishi-Nippori", 1971, 139.7668, 35.732],
  ["Takanawa Gateway", 2020, 139.7407, 35.6355],
];

const data = {
  type: "FeatureCollection",
  features: stations.map(([name, opened, lng, lat]) => ({
    type: "Feature",
    properties: { name, opened },
    geometry: { type: "Point", coordinates: [lng, lat] },
  })),
};

const map = new Map({
  container: "map",
  style: {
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
      stations: { type: "geojson", data },
    },
    layers: [
      { id: "pale", type: "raster", source: "pale" },
      {
        id: "stations",
        type: "circle",
        source: "stations",
        paint: { "circle-radius": 8, "circle-color": "#e4572e", "circle-stroke-color": "#fff", "circle-stroke-width": 2 },
      },
    ],
  },
  center: [139.74, 35.68],
  zoom: 11.5,
});
await map.once("load");

const $ = (id) => document.getElementById(id);

// A stop every ten years; after each step of playing the map draws before the next is timed.
const slider = createTimeSlider({
  stops: { extent: [1870, 2020], interval: 10 },
  mode: "cumulative-from-start",
  window: 3,
  rate: 600,
  settle: () => map.once("idle"),
});
applyTimeFilter(map, ["stations"], slider, { start: "opened" });

async function render(s) {
  $("slider").max = s.lastIndex;
  $("slider").value = s.index;
  $("slider").setAttribute("aria-valuetext", s.extent.join("–"));
  $("previous").disabled = !s.canPrevious;
  $("next").disabled = !s.canNext;
  $("play").textContent = s.playing ? "Pause" : "Play";
  $("play").setAttribute("aria-pressed", s.playing);
  await map.once("idle");
  if (s !== slider.state) return;
  const names = (await map.queryRenderedFeatures({ layers: ["stations"] })).map((f) => f.properties.name);
  const years = s.extent[0] === s.extent[1] ? s.extent[0] : s.extent.join("–");
  $("shown").textContent = `${years}: ${names.length} of ${stations.length}\n${names.sort().join(", ")}`;
}
render(slider.state);
slider.subscribe(render);

$("slider").oninput = (e) => slider.setIndex(e.target.valueAsNumber);
$("previous").onclick = () => slider.previous();
$("next").onclick = () => slider.next();
$("play").onclick = () => slider.toggle();
$("mode").onchange = (e) => slider.setMode(e.target.value);
