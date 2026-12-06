// bench/npm/pages/overview: the overview map follows the main map at its zoom offset and draws the footprint;
// the footprint is the view's bounds when flat, and ground inside the view when tilted to the horizon and on
// the globe; a click on the overview moves the main map; a bookmark brings the camera back.
import { pixel } from "./pixels.mjs";
import { step } from "./step.mjs";

/** The footprint's box, its points as the main map's pixels, and both cameras. */
const READ = `
  const ring = window.__overview.state.footprint;
  const lngs = ring.map((p) => p[0]), lats = ring.map((p) => p[1]);
  const b = map.getBounds();
  const camera = (m) => [m.getCenter().lng, m.getCenter().lat, m.getZoom(), m.getBearing(), m.getPitch()];
  return {
    points: ring.length,
    finite: ring.flat().every(Number.isFinite),
    box: [Math.min(...lngs), Math.min(...lats), Math.max(...lngs), Math.max(...lats)],
    bounds: [b.getWest(), b.getSouth(), b.getEast(), b.getNorth()],
    pixels: ring.map((p) => map.project(p)).map((p) => [p.x, p.y]),
    main: camera(map),
    small: camera(window.__small),
  };`;

const near = (a, b, e) => a.every((v, i) => Math.abs(v - b[i]) <= e);
const inView = (r) => r.finite && r.pixels.every(([x, y]) => x >= -1.5 && x <= 801.5 && y >= -1.5 && y <= 601.5);

export async function overviewChecks(page) {
  const flat = await page.evaluate(new Function(`const map = window.__map; ${READ}`));
  // The overview draws its frame again first: WebKit on Linux shows a canvas one frame late (pixels.mjs).
  await page.evaluate(() => {
    const drawn = window.__small.once("render");
    window.__small.triggerRepaint();
    return drawn.then(() => new Promise((done) => requestAnimationFrame(() => done())));
  });
  const drawn = await pixel(page, 100, 75);
  const outside = await pixel(page, 10, 10);
  const tilted = await step(page, "tilt to the horizon", `map.jumpTo({ pitch: 85, bearing: 30 }); ${READ}`);
  const top = Math.min(...tilted.pixels.map((p) => p[1]));
  const globe = await step(page, "globe", `map.setProjection({ type: "globe" }); map.jumpTo({ center: [139.7671, 10], zoom: 3, pitch: 0, bearing: 0 }); ${READ}`);
  await step(page, "back to mercator", `map.setProjection({ type: "mercator" }); map.jumpTo({ center: [139.7671, 35.6812], zoom: 10 });`);

  const target = await page.evaluate(() => {
    const p = window.__small.unproject([150, 40]);
    return [p.lng, p.lat];
  });
  await page.mouse.click(150, 40);
  const clicked = await page.evaluate(() => [window.__map.getCenter().lng, window.__map.getCenter().lat]);

  const bookmark = await page.evaluate(async () => {
    const map = window.__map;
    const c = window.__bookmarks;
    map.jumpTo({ center: [135.5, 34.7], zoom: 12, bearing: 30, pitch: 40 });
    const id = c.add("Osaka");
    map.jumpTo({ center: [0, 0], zoom: 3, bearing: 0, pitch: 0 });
    const away = c.state.active;
    const end = map.once("moveend");
    c.goTo(id);
    await end;
    const active = c.state.active === id;
    const saved = JSON.stringify(c);
    c.load(saved);
    let refused = "";
    try {
      c.load('[{"name": "x", "center": [0, 91], "zoom": 1, "bearing": 0, "pitch": 0}]');
    } catch (e) {
      refused = e.message;
    }
    return { away, active, camera: [map.getCenter().lng, map.getCenter().lat, map.getZoom(), map.getBearing(), map.getPitch()], saved, loaded: c.state.bookmarks.length, refused };
  });

  const ok =
    flat.points === 33 && near(flat.box, flat.bounds, 1e-9) && near(flat.small, [flat.main[0], flat.main[1], 6, 0, 0], 1e-9) &&
    near(drawn, [255, 0, 0], 2) && near(outside, [0, 0, 255], 2) &&
    inView(tilted) && top > 5 && near(tilted.box, tilted.bounds, 0.5) && tilted.small[3] === 0 && tilted.small[4] === 0 &&
    inView(globe) && globe.small[2] === 0 && near(globe.box, globe.bounds, 0.5) &&
    near(clicked, target, 1e-9) &&
    bookmark.away === null && bookmark.active === true && near(bookmark.camera, [135.5, 34.7, 12, 30, 40], 1e-6) && bookmark.loaded === 1 && /latitude/.test(bookmark.refused);
  const brief = (r) => ({ points: r.points, finite: r.finite, box: r.box, bounds: r.bounds, main: r.main, small: r.small, inView: inView(r) });
  return [ok, { flat: brief(flat), drawn, outside, tilted: { ...brief(tilted), top }, globe: brief(globe), target, clicked, bookmark }];
}
