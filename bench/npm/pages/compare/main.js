// Two maps of one size stacked, a red one under a blue one, their cameras kept the same by `syncMaps` and
// each clipped to its side of `createSwipe`'s divider, for the pack test's compare check.
import { Map } from "mbt-map";
import { createSwipe, syncMaps } from "mbt-map/ui";

const flat = (color) => ({ version: 8, sources: {}, layers: [{ id: "bg", type: "background", paint: { "background-color": color } }] });
const camera = { center: [139.7671, 35.6812], zoom: 10 };
const a = new Map({ container: "a", style: flat("#ff0000"), ...camera, attributionControl: false });
const b = new Map({ container: "b", style: flat("#0000ff"), ...camera, attributionControl: false });
for (const map of [a, b]) map.on("error", (e) => console.error(e.error));

const swipe = createSwipe();
const maps = document.getElementById("maps");
const divider = document.getElementById("divider");
const render = (s) => {
  a.getContainer().style.clipPath = s.clip.before;
  b.getContainer().style.clipPath = s.clip.after;
  divider.style.left = `${s.position * 100}%`;
  divider.setAttribute("aria-valuenow", s.valueNow);
  divider.setAttribute("aria-orientation", s.orientation);
};
render(swipe.state);
swipe.subscribe(render);
divider.onkeydown = (e) => swipe.key(e);
divider.onpointerdown = (e) => {
  divider.setPointerCapture(e.pointerId);
  swipe.dragStart();
};
divider.onpointermove = (e) => swipe.dragTo(e.clientX, e.clientY, maps.getBoundingClientRect());
divider.onpointerup = divider.onpointercancel = () => swipe.dragEnd();

window.__map = a;
window.__maps = [a, b];
window.__swipe = swipe;
window.__stop = syncMaps([a, b]);
Promise.all([a.once("load"), b.once("load")]).then(() => {
  window.__loaded = performance.now();
});
