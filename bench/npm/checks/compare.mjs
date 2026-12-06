// bench/npm/pages/compare: two maps on one page. Each side of the swipe shows its own map (by key and by
// dragging the divider), and a move of either map (jumpTo, a flight, a drag on its side) is the other's too.
import { pixel } from "./pixels.mjs";

const RED = [255, 0, 0];
const BLUE = [0, 0, 255];
const same = (a, b) => a.every((v, i) => Math.abs(v - b[i]) <= 2);

const cameras = (page) =>
  page.evaluate(() => window.__maps.map((m) => [m.getCenter().lng, m.getCenter().lat, m.getZoom(), m.getBearing(), m.getPitch()]));
const equal = ([a, b]) => a.every((v, i) => v === b[i]);
const near = (camera, to) => camera.every((v, i) => Math.abs(v - to[i]) < 1e-6);

export async function compareChecks(page) {
  const halves = [await pixel(page, 200, 300), await pixel(page, 600, 300)];
  await page.focus("#divider");
  for (let i = 0; i < 5; i++) await page.keyboard.press("ArrowRight");
  const keyed = { position: await page.evaluate(() => window.__swipe.state.position), now: await page.getAttribute("#divider", "aria-valuenow"), at440: await pixel(page, 440, 300), at520: await pixel(page, 520, 300) };
  await page.mouse.move(480, 300);
  await page.mouse.down();
  await page.mouse.move(300, 320, { steps: 4 });
  await page.mouse.move(200, 340, { steps: 4 });
  await page.mouse.up();
  await page.mouse.move(210, 500);
  const dragged = { position: await page.evaluate(() => window.__swipe.state.position), dragging: await page.evaluate(() => window.__swipe.state.dragging), at150: await pixel(page, 150, 300), at250: await pixel(page, 250, 300) };

  const jumped = await page.evaluate(() => {
    window.__maps[0].jumpTo({ center: [135.5, 34.7], zoom: 12, bearing: 30, pitch: 40 });
    return window.__maps.map((m) => [m.getCenter().lng, m.getCenter().lat, m.getZoom(), m.getBearing(), m.getPitch()]);
  });
  await page.evaluate(async () => {
    const [, b] = window.__maps;
    const end = b.once("moveend");
    b.flyTo({ center: [139.7671, 35.6812], zoom: 11, bearing: 0, pitch: 0, duration: 400 });
    await end;
  });
  const flown = await cameras(page);
  // A drag on each side's own map: the clipped part of the upper map takes no pointer.
  const drags = [];
  for (const x of [100, 600]) {
    const before = await cameras(page);
    await page.mouse.move(x, 300);
    await page.mouse.down();
    await page.mouse.move(x + 40, 330, { steps: 5 });
    await page.mouse.up();
    await page.waitForFunction(() => window.__maps.every((m) => !m.isMoving()));
    const after = await cameras(page);
    drags.push({ moved: after[0][0] !== before[0][0], equal: equal(after) });
  }
  const stopped = await page.evaluate(() => {
    window.__stop();
    window.__maps[0].jumpTo({ zoom: 5 });
    return window.__maps.map((m) => m.getZoom());
  });
  const ok =
    same(halves[0], RED) && same(halves[1], BLUE) &&
    Math.abs(keyed.position - 0.6) < 1e-9 && keyed.now === "60" && same(keyed.at440, RED) && same(keyed.at520, BLUE) &&
    Math.abs(dragged.position - 0.25) < 1e-9 && dragged.dragging === false && same(dragged.at150, RED) && same(dragged.at250, BLUE) &&
    equal(jumped) && near(jumped[1], [135.5, 34.7, 12, 30, 40]) &&
    equal(flown) && near(flown[0], [139.7671, 35.6812, 11, 0, 0]) &&
    drags.every((d) => d.moved && d.equal) &&
    stopped[0] === 5 && stopped[1] !== 5;
  return [ok, { halves, keyed, dragged, jumped, flown, drags, stopped }];
}
