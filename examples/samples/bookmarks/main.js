import { Map } from "mbt-map";
import { createBookmarks } from "mbt-map/ui";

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
    },
    layers: [{ id: "pale", type: "raster", source: "pale" }],
  },
  center: [139.7671, 35.6812],
  zoom: 12,
});
await map.once("load");

const start = [
  { name: "Tokyo Station", center: [139.7671, 35.6812], zoom: 15, bearing: 0, pitch: 0 },
  { name: "Mount Fuji", center: [138.7274, 35.3606], zoom: 11, bearing: 30, pitch: 50 },
  { name: "Osaka Castle", center: [135.5262, 34.6873], zoom: 15, bearing: 0, pitch: 0 },
];

// The list is kept as JSON by the page; what is read back is checked, and a bad list is dropped.
const KEY = "mbt-map-sample-bookmarks";
let bookmarks;
try {
  bookmarks = createBookmarks(map, { bookmarks: localStorage.getItem(KEY) ?? start });
} catch {
  bookmarks = createBookmarks(map, { bookmarks: start });
}

const list = document.getElementById("list");
function render(s) {
  list.replaceChildren(
    ...s.bookmarks.map((b) => {
      const item = document.createElement("li");
      const go = document.createElement("button");
      go.className = "go";
      go.textContent = b.name;
      go.setAttribute("aria-pressed", b.id === s.active);
      go.onclick = () => bookmarks.goTo(b.id);
      const rename = document.createElement("button");
      rename.textContent = "✎";
      rename.setAttribute("aria-label", `Rename ${b.name}`);
      rename.onclick = () => {
        const name = prompt("Name", b.name);
        if (name) bookmarks.rename(b.id, name.slice(0, 200));
      };
      const remove = document.createElement("button");
      remove.textContent = "×";
      remove.setAttribute("aria-label", `Remove ${b.name}`);
      remove.onclick = () => bookmarks.remove(b.id);
      item.append(go, rename, remove);
      return item;
    }),
  );
  try {
    localStorage.setItem(KEY, JSON.stringify(bookmarks));
  } catch {
    // Storage off or full: the list lasts as long as the page.
  }
}
render(bookmarks.state);
bookmarks.subscribe(render);
document.getElementById("add").onclick = () => bookmarks.add();
