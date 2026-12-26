import assert from "node:assert/strict";
import test from "node:test";
import { asPaths, flatOnly, planMap, type PlanLayer } from "../src/print/plan.ts";

const layer = (id: string, type: string, paint: Record<string, unknown> = {}, layout: Record<string, unknown> = {}): PlanLayer => ({ id, type, paint, layout });
const ids = (layers: PlanLayer[]) => planMap(layers).map((r) => `${r.raster ? "R" : "V"}:${r.layers.map((l) => l.id).join(",")}`);

test("asPaths: one-colored backgrounds, fills and lines without patterns, gradients or blur", () => {
  assert.ok(asPaths(layer("a", "background")));
  assert.ok(asPaths(layer("a", "background", { "background-color": "#fff", "background-opacity": 0.5 })));
  assert.ok(!asPaths(layer("a", "background", { "background-color": ["interpolate", ["linear"], ["zoom"], 1, "#fff", 2, "#000"] })));
  assert.ok(!asPaths(layer("a", "background", { "background-opacity": ["zoom"] })));
  assert.ok(!asPaths(layer("a", "background", { "background-pattern": "x" })));
  assert.ok(asPaths(layer("a", "fill", { "fill-color": ["get", "c"] })));
  assert.ok(!asPaths(layer("a", "fill", { "fill-pattern": "x" })));
  assert.ok(asPaths(layer("a", "line", { "line-dasharray": [1, 2], "line-blur": 0 })));
  for (const key of ["line-pattern", "line-gradient", "line-blur"]) assert.ok(!asPaths(layer("a", "line", { [key]: 1 })), key);
  for (const type of ["symbol", "circle", "raster", "hillshade", "fill-extrusion", "heatmap", "color-relief"]) assert.ok(!asPaths(layer("a", type)), type);
});

test("planMap: runs of paths and images in style order, hidden layers left out", () => {
  assert.deepEqual(ids([layer("bg", "background"), layer("f", "fill"), layer("l", "line"), layer("c", "circle"), layer("s", "symbol")]), ["V:bg,f,l", "R:c,s"]);
  assert.deepEqual(ids([layer("h", "hillshade"), layer("f", "fill", {}, { visibility: "none" }), layer("l", "line")]), ["R:h", "V:l"]);
  assert.deepEqual(ids([]), []);
});

test("planMap: past three images, the rest of the layers go in the third", () => {
  const style = [layer("r1", "raster"), layer("f1", "fill"), layer("r2", "raster"), layer("f2", "fill"), layer("r3", "raster"), layer("f3", "fill"), layer("r4", "raster")];
  assert.deepEqual(ids(style), ["R:r1", "V:f1", "R:r2", "V:f2", "R:r3,f3,r4"]);
  assert.deepEqual(planMap(style, 1).map((r) => r.layers.length), [7]);
});

test("flatOnly: a tilted map, terrain or another projection than mercator cannot be printed as paths", () => {
  assert.equal(flatOnly({}, 0), "");
  assert.equal(flatOnly({ projection: { type: "mercator" } }, 0), "");
  assert.equal(flatOnly({}, 10), "the map is tilted");
  assert.equal(flatOnly({ terrain: { source: "dem" } }, 0), "the map has terrain");
  assert.equal(flatOnly({ projection: { type: "globe" } }, 0), "the map is not in mercator");
});
