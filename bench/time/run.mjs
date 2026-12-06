// What one step of a time slider costs: `setFilter` with the next extent until `idle`, in mbt-map and
// MapLibre GL JS 6.16.0, on GeoJSON points and on the z14 vector tile fixtures (the road layer by `rdCtg`).
// Writes bench/results/time-step.json; needs the npm build and the gsi-bvmap fixture. `--steps=N` (default 30).
import { writeFile } from "node:fs/promises";
import path from "node:path";
import { chromium } from "playwright";
import { serve } from "../lib/serve.mjs";
import { ROOT } from "../lib/root.mjs";

const steps = Number(process.argv.find((a) => a.startsWith("--steps="))?.slice(8) ?? 30);
const SCENES = { "points-1000": 100, "points-10000": 100, "points-100000": 100, tiles: 4 };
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
    const drawn = [];
    for (let i = 0; i < steps + 3; i++) {
      const ms = await page.evaluate((k) => window.__step(k), (i * 7) % range);
      if (i >= 3) times.push(ms);
      if (i % 10 === 0) drawn.push(await page.evaluate(() => window.__drawn()));
    }
    await page.close();
    results[scene][engine] = { medianMs: +median(times).toFixed(1), minMs: +Math.min(...times).toFixed(1), maxMs: +Math.max(...times).toFixed(1), drawn };
    console.log(scene, engine, JSON.stringify(results[scene][engine]));
  }
}
await browser.close();
server.close();
const env = { maplibre: "6.16.0", browser: `chromium ${browser.version()}`, viewport: "1280x800", zoom: 14, steps, gpu: "--use-angle=metal", note: "frames are vsync-capped: a step takes at least one frame" };
await writeFile(path.join(ROOT, "bench/results/time-step.json"), JSON.stringify({ env, results }, null, 2) + "\n");
