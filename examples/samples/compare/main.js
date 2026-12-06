import { Map } from "mbt-map";
import { createSwipe, syncMaps } from "mbt-map/ui";

const gsi = (id, extension, maxzoom) => ({
  version: 8,
  sources: {
    gsi: {
      type: "raster",
      tiles: [`https://cyberjapandata.gsi.go.jp/xyz/${id}/{z}/{x}/{y}.${extension}`],
      tileSize: 256,
      minzoom: 2,
      maxzoom,
      attribution: "国土地理院",
    },
  },
  layers: [{ id: "gsi", type: "raster", source: "gsi" }],
});

// Two maps of one size, one over the other, started on one camera.
const camera = { center: [139.7671, 35.6812], zoom: 14 };
const map = new Map({ container: "map", style: gsi("pale", "png", 18), ...camera });
const photo = new Map({ container: "photo", style: gsi("seamlessphoto", "jpg", 18), ...camera });
await Promise.all([map.once("load"), photo.once("load")]);
syncMaps([map, photo]);

const $ = (id) => document.getElementById(id);
const divider = $("divider");
const swipe = createSwipe();

function render(s) {
  map.getContainer().style.clipPath = s.clip.before;
  photo.getContainer().style.clipPath = s.clip.after;
  const vertical = s.orientation === "vertical";
  divider.style.left = vertical ? `${s.position * 100}%` : "";
  divider.style.top = vertical ? "" : `${s.position * 100}%`;
  divider.setAttribute("aria-orientation", s.orientation);
  divider.setAttribute("aria-valuenow", s.valueNow);
  $("turn").textContent = vertical ? "Top and bottom" : "Side by side";
}
render(swipe.state);
swipe.subscribe(render);

divider.onkeydown = (e) => swipe.key(e);
divider.onpointerdown = (e) => {
  divider.setPointerCapture(e.pointerId);
  swipe.dragStart();
};
divider.onpointermove = (e) => swipe.dragTo(e.clientX, e.clientY, $("maps").getBoundingClientRect());
divider.onpointerup = divider.onpointercancel = () => swipe.dragEnd();
$("turn").onclick = () => swipe.setOrientation(swipe.state.orientation === "vertical" ? "horizontal" : "vertical");
