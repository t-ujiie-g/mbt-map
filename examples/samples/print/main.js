import { Map } from "mbt-map";
import { createPrint } from "mbt-map/print";

const map = new Map({
  container: "map",
  style: "https://tiles.openfreemap.org/styles/liberty",
  center: [139.7671, 35.6812],
  zoom: 12,
});
await map.once("load");

const $ = (id) => document.getElementById(id);
const legend = {
  items: [
    { label: "Park", color: "#d8e8c8", outline: "#9db38a" },
    { label: "Water", color: "#a0c8f0" },
    { label: "Motorway", shape: "line", color: "#fc8" },
  ],
};
const print = createPrint(map, {
  paper: "A3",
  dpi: 300,
  title: { text: $("title").value },
  attribution: { text: "© OpenMapTiles  Data from OpenStreetMap" },
  scaleBar: {},
  northArrow: {},
  legend,
  exclude: ["frame"],
});

// The frame of what prints, drawn on the map (and left out of the page: `exclude`).
map.addSource("frame", { type: "geojson", data: { type: "FeatureCollection", features: [] } });
map.addLayer({ id: "frame", type: "line", source: "frame", paint: { "line-color": "#d32f2f", "line-width": 2, "line-dasharray": [3, 2] } });

// The status line: the last PDF made or error, or else the page's scale and image size.
let said = "";
function showStatus(s = print.state) {
  const { width, height } = s.layout.pixels;
  $("status").textContent = said || `1 : ${Math.round(s.scale).toLocaleString("en")}, a ${width} × ${height} pixel map`;
}

let frame;
print.subscribe((s) => {
  if (s.frame !== frame) {
    frame = s.frame;
    map.getSource("frame").setData({ type: "Feature", properties: {}, geometry: { type: "LineString", coordinates: frame } });
  }
  $("progress").hidden = !s.printing;
  $("progress").value = s.progress;
  $("make").disabled = s.printing;
  if (!s.printing) showStatus(s);
});

function change(apply) {
  said = "";
  try {
    apply();
  } catch (e) {
    said = e.message;
  }
  showStatus();
}
$("paper").onchange = () => change(() => print.setPage({ paper: $("paper").value }));
$("orientation").onchange = () => change(() => print.setPage({ orientation: $("orientation").value }));
$("dpi").onchange = () => change(() => print.setPage({ dpi: Number($("dpi").value) }));
$("scale").onchange = () => change(() => print.setScale($("scale").value ? Number($("scale").value) : null));
$("title").onchange = () => change(() => print.setPage({ title: { text: $("title").value } }));

let url;
$("make").onclick = async () => {
  $("download").hidden = true;
  const started = performance.now();
  try {
    // With a TrueType font, the page's text can be selected and searched in the file.
    const font = await $("font").files[0]?.arrayBuffer();
    const pdf = await print.toPDF({ image: $("image").value, font });
    if (url) URL.revokeObjectURL(url);
    url = URL.createObjectURL(pdf);
    Object.assign($("download"), { href: url, download: "map.pdf", hidden: false });
    said = `${(pdf.size / 1e6).toFixed(1)} MB in ${((performance.now() - started) / 1000).toFixed(1)} s`;
  } catch (e) {
    said = e.message;
  }
  showStatus();
};
