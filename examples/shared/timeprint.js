// The showcase's Time & print tab: the Yamanote Line stations by the year they opened, bookmarks, the map
// against its aerial photos, an overview map, and the page as a PDF. The plain-DOM examples draw these
// controllers with `mountTimePrint`, the React example in JSX.
import { createPrint } from "mbt-map/print";
import { createBookmarks, createOverview, createSwipe, createTimeSlider, syncMaps } from "mbt-map/ui";
import { DESTINATIONS } from "./places.js";
import { shownYear, stationsOpenBy } from "./stations.js";

/** The page's choices in the form, as [value, label]. */
export const PAPER_CHOICES = [["A3", "A3"], ["A4", "A4"]];
export const DPI_CHOICES = [[300, "300 dpi"], [150, "150 dpi"]];
export const SCALE_CHOICES = [["", "The view's width"], ["10000", "1 : 10,000"], ["25000", "1 : 25,000"]];

const BOOKMARKS_KEY = "mbt-map-showcase-bookmarks";

/** A small store: `state`, `subscribe` (called back on each change, as the library's controllers) and `set`. */
function store(state) {
  const listeners = new Set();
  return {
    state,
    subscribe(f) {
      listeners.add(f);
      return () => listeners.delete(f);
    },
    set(change) {
      this.state = { ...this.state, ...change };
      for (const f of listeners) f(this.state);
    },
  };
}

/**
 * The stations by the year they opened: a stop every ten years, all of them shown at first. The
 * source's data changes, not a filter, so that the clusters count only the stations shown.
 */
function stationYears(map) {
  const slider = createTimeSlider({ stops: { extent: [1870, 2020], interval: 10 }, mode: "cumulative-from-start", rate: 700, settle: () => map.once("idle") });
  slider.setIndex(slider.state.lastIndex);
  let shown = slider.state.extent;
  slider.subscribe((s) => {
    if (s.extent === shown) return;
    shown = s.extent;
    shownYear.until = s.extent[1];
    map.getSource("stations")?.setData(stationsOpenBy(shownYear.until));
  });
  return slider;
}

/** Keeps `value` in localStorage under `key`, where the browser lets the page store it. */
function keep(key, value) {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Storage off or full: the bookmarks last as long as the page.
  }
}

/** Bookmarks of the view, kept in localStorage (a stored list that does not read back is dropped). */
function viewBookmarks(map) {
  const start = DESTINATIONS.slice(0, 3).map((d) => ({ name: d.name, center: d.center, zoom: d.zoom, bearing: 0, pitch: 0 }));
  let bookmarks;
  try {
    bookmarks = createBookmarks(map, { bookmarks: localStorage.getItem(BOOKMARKS_KEY) ?? start });
  } catch {
    bookmarks = createBookmarks(map, { bookmarks: start });
  }
  bookmarks.subscribe(() => keep(BOOKMARKS_KEY, JSON.stringify(bookmarks)));
  return bookmarks;
}

/** The element over the map in the page: its container, or the `<mbt-map>` whose shadow holds it. */
const host = (map) => map.getContainer().getRootNode().host ?? map.getContainer();

/** A map of `style` in a new box of `className` after `map`'s, made with `map`'s own constructor. */
function mapBeside(map, className, style, options = {}) {
  const box = Object.assign(document.createElement("div"), { className });
  host(map).after(box);
  const Map = map.constructor;
  const other = new Map({ container: box, style, center: map.getCenter(), zoom: map.getZoom(), bearing: map.getBearing(), pitch: map.getPitch(), attributionControl: false, ...options });
  const remove = () => {
    other.remove();
    box.remove();
  };
  return { other, remove };
}

/**
 * The map against its aerial photos: a second map of `styleOf("photo")` over the first, kept on its
 * camera and cut by the swipe's divider. `state.on` while shown; `swipe` is the divider's controller.
 */
function photoCompare(map, styleOf) {
  const swipe = createSwipe();
  const c = store({ on: false });
  let shown = null;
  c.swipe = swipe;
  const hide = () => {
    shown.unsync();
    shown.unclip();
    shown.remove();
    shown = null;
  };
  c.toggle = () => {
    if (shown) hide();
    else {
      const beside = mapBeside(map, "compare-map", styleOf("photo"), { interactive: false });
      const clip = (s) => (beside.other.getContainer().style.clipPath = s.clip.after);
      clip(swipe.state);
      shown = { ...beside, unsync: syncMaps([map, beside.other]), unclip: swipe.subscribe(clip) };
      window.__compare = beside.other;
    }
    c.set({ on: !!shown });
  };
  c.destroy = () => {
    if (shown) hide();
    swipe.destroy();
  };
  return c;
}

/** An overview map in a corner: what the map shows, as a ring; a click there moves the map. */
function overviewMap(map, styleOf) {
  const c = store({ on: false });
  let shown = null;
  const hide = () => {
    shown.overview.destroy();
    shown.remove();
    shown = null;
  };
  c.toggle = () => {
    if (shown) hide();
    else {
      const beside = mapBeside(map, "overview-map", styleOf("map"), { interactive: false, workerCount: 1 });
      const small = beside.other;
      const overview = createOverview(map, small, { zoomOffset: -4 });
      const ring = (s) => ({ type: "Feature", properties: {}, geometry: { type: "Polygon", coordinates: [s.footprint] } });
      small.once("load").then(() => {
        if (shown?.overview !== overview) return;
        small.addSource("footprint", { type: "geojson", data: ring(overview.state) });
        small.addLayer({ id: "footprint", type: "line", source: "footprint", paint: { "line-color": "#d14b2f", "line-width": 2 } });
        overview.subscribe((s) => small.getSource("footprint")?.setData(ring(s)));
      });
      small.on("click", (e) => overview.moveTo(e.lngLat, true));
      shown = { ...beside, overview };
      window.__overview = overview;
    }
    c.set({ on: !!shown });
  };
  c.destroy = () => {
    if (shown) hide();
  };
  return c;
}

/**
 * The page as a PDF: an A3 page at 300 dpi with a title, attribution, scale bar and north arrow; its
 * frame drawn on the map as an SVG ring. `job` holds `vector` (fills and lines as paths), the
 * result's `url`, `size` and `seconds`, and an `error`; `make` writes the file.
 */
function pagePrint(map) {
  const print = createPrint(map, {
    paper: "A3",
    dpi: 300,
    title: { text: "Tokyo — mbt-map" },
    attribution: { text: "地理院タイル・ベクトルタイル (GSI Japan)" },
    scaleBar: {},
    northArrow: {},
  });
  const job = store({ vector: true, url: null, size: 0, seconds: 0, error: "" });
  // The frame on the map: an SVG over its container, its ring projected on each move.
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "print-frame");
  const ring = document.createElementNS("http://www.w3.org/2000/svg", "polygon");
  svg.append(ring);
  host(map).after(svg);
  let frameShown = false;
  // Not drawn where a corner does not project (off the globe), nor while the tab is closed.
  const draw = () => {
    if (!frameShown) return;
    const points = print.state.frame.map((p) => map.project(p));
    ring.setAttribute("points", points.every((p) => Number.isFinite(p.x) && Number.isFinite(p.y)) ? points.map((p) => `${p.x},${p.y}`).join(" ") : "");
  };
  map.on("move", draw);
  const unsubscribe = print.subscribe(draw);
  job.showFrame = (on) => {
    frameShown = on;
    svg.classList.toggle("shown", on);
    draw();
  };
  job.setVector = (vector) => job.set({ vector });
  /** Applies a change to the page; a page it refuses is reported and the one before kept. */
  job.change = (apply) => {
    try {
      apply(print);
      job.set({ error: "" });
    } catch (e) {
      job.set({ error: e.message });
    }
  };
  job.make = async () => {
    const started = performance.now();
    job.set({ error: "" });
    try {
      const pdf = await print.toPDF({ vector: job.state.vector });
      if (job.state.url) URL.revokeObjectURL(job.state.url);
      job.set({ url: URL.createObjectURL(pdf), size: pdf.size, seconds: (performance.now() - started) / 1000 });
      window.__printed = { size: pdf.size, type: pdf.type };
    } catch (e) {
      job.set({ error: e.message });
    }
  };
  job.print = print;
  job.destroy = () => {
    map.off("move", draw);
    unsubscribe();
    print.destroy();
    svg.remove();
    if (job.state.url) URL.revokeObjectURL(job.state.url);
  };
  return job;
}

/**
 * The tab's controllers for `map`; `styleOf(basemap)` is the showcase's style now over that basemap.
 * `destroy()` removes what they added to the page.
 */
export function timePrintControllers(map, styleOf) {
  const c = { years: stationYears(map), bookmarks: viewBookmarks(map), compare: photoCompare(map, styleOf), overview: overviewMap(map, styleOf), page: pagePrint(map) };
  window.__timePrint = c;
  return { ...c, destroy: () => Object.values(c).forEach((x) => x.destroy()) };
}

/** What the print status line says. */
export function printStatus(page, job) {
  if (job.error) return job.error;
  if (page.printing) return `Drawing the map… ${Math.round(page.progress * 100)}%`;
  if (job.url) return `${(job.size / 1e6).toFixed(1)} MB in ${job.seconds.toFixed(1)} s`;
  const { width, height } = page.layout.pixels;
  return `1 : ${Math.round(page.scale).toLocaleString("en")}, a ${width} × ${height} pixel map`;
}

const option = ([value, label], chosen) => Object.assign(document.createElement("option"), { value, textContent: label, selected: String(value) === String(chosen) });

/** Draws the tab's controllers `c` in the plain-DOM examples' markup (shell.js). */
export function mountTimePrint(c) {
  const $ = (id) => document.getElementById(id);
  const { years, bookmarks, compare, overview, page } = c;

  const slider = $("time-slider");
  slider.oninput = () => years.setIndex(Number(slider.value));
  $("time-play").onclick = () => years.toggle();
  const showYears = (s) => {
    slider.max = s.lastIndex;
    slider.value = s.index;
    slider.setAttribute("aria-valuetext", `Opened by ${s.extent[1]}`);
    $("time-year").textContent = s.index === s.lastIndex ? "Every station" : `Opened by ${s.extent[1]}`;
    $("time-play").textContent = s.playing ? "Pause" : "Play";
    $("time-play").setAttribute("aria-pressed", String(s.playing));
  };
  years.subscribe(showYears);
  showYears(years.state);

  const showBookmarks = (s) => {
    $("bookmarks").replaceChildren(
      ...s.bookmarks.map((b) => {
        const li = document.createElement("li");
        const go = Object.assign(document.createElement("button"), { textContent: b.name, className: "go" });
        go.setAttribute("aria-pressed", String(b.id === s.active));
        go.onclick = () => bookmarks.goTo(b.id);
        const remove = Object.assign(document.createElement("button"), { textContent: "×" });
        remove.setAttribute("aria-label", `Remove ${b.name}`);
        remove.onclick = () => bookmarks.remove(b.id);
        li.append(go, remove);
        return li;
      }),
    );
  };
  bookmarks.subscribe(showBookmarks);
  showBookmarks(bookmarks.state);
  $("bookmark-add").onclick = () => bookmarks.add();

  const divider = Object.assign(document.createElement("div"), { className: "compare-divider", tabIndex: 0 });
  divider.setAttribute("role", "separator");
  divider.setAttribute("aria-label", "Divider between the map and the photos");
  divider.onkeydown = (e) => compare.swipe.key(e);
  divider.onpointerdown = (e) => {
    divider.setPointerCapture(e.pointerId);
    compare.swipe.dragStart();
  };
  divider.onpointermove = (e) => compare.swipe.dragTo(e.clientX, e.clientY, document.body.getBoundingClientRect());
  divider.onpointerup = divider.onpointercancel = () => compare.swipe.dragEnd();
  document.body.append(divider);
  const showDivider = (s) => {
    divider.style.left = `${s.position * 100}%`;
    divider.setAttribute("aria-valuenow", s.valueNow);
  };
  compare.swipe.subscribe(showDivider);
  showDivider(compare.swipe.state);
  // The print frame and the divider show while this tab is open.
  let open = false;
  const showToggles = () => {
    divider.hidden = !(open && compare.state.on);
    $("compare").setAttribute("aria-pressed", String(compare.state.on));
    $("overview").setAttribute("aria-pressed", String(overview.state.on));
  };
  compare.subscribe(showToggles);
  overview.subscribe(showToggles);
  showToggles();
  for (const b of document.querySelectorAll(".tabs button")) {
    b.addEventListener("click", () => {
      open = b.dataset.tab === "time";
      page.showFrame(open);
      showToggles();
    });
  }
  $("compare").onclick = () => compare.toggle();
  $("overview").onclick = () => overview.toggle();

  const print = page.print;
  const { page: spec, fixedScale } = print.state;
  $("print-paper").replaceChildren(...PAPER_CHOICES.map((p) => option(p, spec.paper)));
  $("print-dpi").replaceChildren(...DPI_CHOICES.map((d) => option(d, spec.dpi)));
  $("print-scale").replaceChildren(...SCALE_CHOICES.map((s) => option(s, fixedScale ?? "")));
  $("print-paper").onchange = (e) => page.change((p) => p.setPage({ paper: e.target.value }));
  $("print-dpi").onchange = (e) => page.change((p) => p.setPage({ dpi: Number(e.target.value) }));
  $("print-scale").onchange = (e) => page.change((p) => p.setScale(e.target.value ? Number(e.target.value) : null));
  $("print-vector").onchange = (e) => page.setVector(e.target.checked);
  $("print-make").onclick = () => page.make();
  const showPrint = () => {
    const s = print.state;
    const j = page.state;
    $("print-vector").checked = j.vector;
    $("print-make").disabled = s.printing;
    $("print-status").textContent = printStatus(s, j);
    Object.assign($("print-download"), { hidden: !j.url, href: j.url ?? "" });
  };
  print.subscribe(showPrint);
  page.subscribe(showPrint);
  showPrint();
}
