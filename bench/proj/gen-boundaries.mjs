// Regenerates ports/proj/boundaries*_test.mbt: each projection at its regime boundaries
// (boundary-cases.mjs) with proj4js's results. Usage: node proj/gen-boundaries.mjs && moon fmt
import { writeFile } from "node:fs/promises";
import path from "node:path";
import proj4 from "proj4";
import { ROOT } from "../lib/root.mjs";
import { header, tests } from "./boundary-cases.mjs";

const { parseProjString } = await import(path.join(ROOT, "npm/src/projstring.ts"));
const out = path.join(ROOT, "ports/proj/boundaries_test.mbt");

const num = (x) => (Number.isNaN(x) ? "nan" : Number.isInteger(x) && Math.abs(x) < 1e15 ? x.toFixed(1) : String(x).replace(/^(-?\d+)e/, "$1.0e"));
const run = (from, to, p) => {
  try {
    const r = proj4(from, to, p.slice());
    if (r && r.length >= 2 && Number.isFinite(r[0]) && Number.isFinite(r[1]) && Math.max(Math.abs(r[0]), Math.abs(r[1])) > 1e9) return null;
    return r && r.length >= 2 && Number.isFinite(r[0]) && Number.isFinite(r[1]) ? `Some((${num(r[0])}, ${num(r[1])}))` : "None";
  } catch (e) {
    return "None";
  }
};
const keep = (def) => ([p, r]) => {
  if (r === null) console.log(`dropped (beyond 1e9): ${def} ${p}`);
  return r !== null;
};
const texts = new Map();
for (const t of tests) {
  let text = texts.get(t.file ?? "") ?? (t.file ? `// Expected values are proj4js 2.22.0's, as boundaries_test.mbt's \`check\` reads them.\n` : header);
  text += `\n///|\ntest "${t.name}" {\n  let nan = @double.not_a_number\n`;
  for (const c of t.cases) {
    const P = proj4.Proj(c.def);
    const fwd = (c.fwd ?? []).map((p) => [p, run("EPSG:4326", P, p)]).filter(keep(c.def)).map(([p, r]) => `((${p.map(num).join(", ")}), ${r})`);
    const xy = (p) => (Array.isArray(p) ? p : proj4("EPSG:4326", P, p.ll.slice()));
    const inv = (c.inv ?? []).map(xy).map((p) => [p, run(P, "EPSG:4326", p)]).filter(keep(c.def)).map(([p, r]) => `((${p.map(num).join(", ")}), ${r})`);
    text += `  check(\n    "${c.def}",\n    [${[...parseProjString(c.def)].map(num).join(", ")}],\n    forward=[${fwd.join(", ")}],\n    inverse=[${inv.join(", ")}],\n  )\n`;
  }
  text += "}\n";
  texts.set(t.file ?? "", text);
}
for (const [file, text] of texts) await writeFile(out.replace(/_test\.mbt$/, `${file && "_" + file}_test.mbt`), text);
console.log(`${tests.length} tests`);
