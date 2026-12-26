// What one step of a time slider costs: `setFilter` with the next extent until `idle` (and the call alone), in
// mbt-map and MapLibre GL JS, on GeoJSON points, eight layers of them and the z14 vector tile fixtures (roads by `rdCtg`).
// Writes bench/results/time-step.json; needs the npm build and the gsi-bvmap fixture. `--steps=N` (default 30).
import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { chromium } from "playwright";
import { serve } from "../lib/serve.mjs";
import { ROOT } from "../lib/root.mjs";
import { arg } from "../lib/args.mjs";

const steps = Number(arg("steps", 30));
const SCENES = { "points-1000": 100, "points-10000": 100, "points-100000": 100, "layers-8": 100, tiles: 4 };
const median = (a) => [...a].sort((x, y) => x - y)[a.length >> 1];

const { server, origin } = await serve();
const browser = await chromium.launch({ args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
const results = {};
for (const [scene, range] of Object.entries(SCENES)) {
  results[scene] = {};
  for (const engine of ["mbtmap", "maplibre"]) {
    const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
    page.on("pageerror", (e) => console.log(engine, "pageerror", e.message));
    await page.goto(`${origin}/bench/time/index.html?engine=${engine}&scene=${scene}`);
    await page.waitForFunction(() => window.__ready, null, { timeout: 120_000 });
    const times = [];
    const calls = [];
    const drawn = [];
    for (let i = 0; i < steps + 3; i++) {
      const [ms, call] = await page.evaluate((k) => window.__step(k), (i * 7) % range);
      if (i >= 3) {
        times.push(ms);
        calls.push(call);
      }
      if (i % 10 === 0) drawn.push(await page.evaluate(() => window.__drawn()));
    }
    await page.close();
    results[scene][engine] = { medianMs: +median(times).toFixed(1), minMs: +Math.min(...times).toFixed(1), maxMs: +Math.max(...times).toFixed(1), callMedianMs: +median(calls).toFixed(2), drawn };
    console.log(scene, engine, JSON.stringify(results[scene][engine]));
  }
  const { mbtmap, maplibre } = results[scene];
  if (JSON.stringify(mbtmap.drawn) !== JSON.stringify(maplibre.drawn)) console.log(`${scene}: the engines draw different features, the times do not compare`);
}
await browser.close();
server.close();
const env = { maplibre: JSON.parse(await readFile(path.join(ROOT, "bench/node_modules/maplibre-gl/package.json"), "utf8")).version, browser: `chromium ${browser.version()}`, viewport: "1280x800", zoom: 14, steps, gpu: "--use-angle=metal", note: "frames are vsync-capped: a step takes at least one frame" };
await writeFile(path.join(ROOT, "bench/results/time-step.json"), JSON.stringify({ env, results }, null, 2) + "\n");
