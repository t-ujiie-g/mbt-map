// Mutation testing of MoonBit packages in a throwaway git worktree: which small changes to
// the code no test notices, and what each test is the only one to catch.
// Usage: node mutation/run.mjs <package dir>... [--sample=150] [--seed=1] [--target=wasm-gc] [--files=a.mbt,b.mbt] [--list]
import { execFileSync, spawn } from "node:child_process";
import { cpSync, mkdtempSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { arg } from "../lib/args.mjs";
import { applyMutant, attribution, mutantsOf, sample } from "../lib/mutants.mjs";
import { ROOT } from "../lib/root.mjs";

const packages = process.argv.slice(2).filter((a) => !a.startsWith("--"));
const sampleSize = Number(arg("sample", 150));
const seed = Number(arg("seed", 1));
const target = arg("target", "wasm-gc");
const only = arg("files", "") ? arg("files", "").split(",") : null;
const listOnly = process.argv.includes("--list");
if (packages.length === 0) {
  console.error("usage: node mutation/run.mjs <package dir>... [--sample=150] [--seed=1] [--target=wasm-gc] [--files=a.mbt,b.mbt] [--list]");
  process.exit(2);
}

const isTest = (f) => /_(wb)?test\.mbt$/.test(f);
const sourcesOf = (dir) =>
  readdirSync(dir)
    .filter((f) => f.endsWith(".mbt") && !isTest(f) && (target === "js" || !/_js\.mbt$/.test(f)))
    .filter((f) => !only || only.includes(f))
    .sort();
const testNamesOf = (dir) =>
  readdirSync(dir)
    .filter(isTest)
    .sort()
    .flatMap((f) => [...readFileSync(path.join(dir, f), "utf8").matchAll(/^(?:async )?test "(.*)" \{/gm)].map((m) => `${f}: ${m[1]}`));

let work = null;
const cleanup = () => {
  if (work) execFileSync("git", ["worktree", "remove", "--force", work], { cwd: ROOT, stdio: "ignore" });
  work = null;
};
let child = null;
const stopChild = () => {
  try {
    if (child) process.kill(-child.pid, "SIGKILL");
  } catch {}
};
for (const [signal, code] of [["SIGINT", 130], ["SIGTERM", 143]]) {
  process.on(signal, () => {
    stopChild();
    cleanup();
    process.exit(code);
  });
}

/** Runs `moon` in the worktree; a run past `timeout` ms is killed with its children. */
function moon(args, timeout) {
  return new Promise((resolve) => {
    const p = spawn("moon", args, { cwd: work, detached: true, stdio: ["ignore", "pipe", "pipe"] });
    let out = "";
    let timedOut = false;
    p.stdout.on("data", (d) => (out += d));
    p.stderr.on("data", (d) => (out += d));
    child = p;
    const timer = setTimeout(() => {
      timedOut = true;
      stopChild();
    }, timeout);
    p.on("close", (code) => {
      clearTimeout(timer);
      child = null;
      resolve({ code, out, timedOut });
    });
  });
}
const totals = (out) => /Total tests: (\d+), passed: (\d+), failed: (\d+)/.exec(out);
const failed = (out) => [...out.matchAll(/^\[[^\]]+\] test (\S+?):\d+ \("(.*)"\) failed/gm)].map((m) => `${path.basename(m[1])}: ${m[2]}`);

async function runPackage(pkg) {
  const dir = path.join(work, pkg);
  cpSync(path.join(ROOT, pkg), dir, { recursive: true });
  const files = sourcesOf(dir);
  const sources = Object.fromEntries(files.map((f) => [f, readFileSync(path.join(dir, f), "utf8")]));
  const all = files.flatMap((f) => mutantsOf(f, sources[f]));
  const chosen = sample(all, sampleSize, seed);
  const context = (m) => sources[m.file].split("\n")[m.line - 1].trim();
  const show = (m) => `${pkg}/${m.file}:${m.line} [${m.op}] ${m.orig} -> ${m.repl}   | ${context(m)}`;
  if (listOnly) {
    for (const m of chosen) console.log(show(m));
    console.log(`${pkg}: ${all.length} mutants, ${chosen.length} chosen`);
    return null;
  }
  const test = ["test", pkg, "--target", target];
  const started = Date.now();
  const base = await moon(test, 600000);
  if (totals(base.out)?.[3] !== "0") throw new Error(`${pkg}: the tests do not pass before mutation\n${base.out.slice(-2000)}`);
  const warm = Date.now();
  await moon(test, 600000);
  const timeout = Math.max(10000, 20 * (Date.now() - warm));
  const names = testNamesOf(dir);
  const results = [];
  for (const m of chosen) {
    writeFileSync(path.join(dir, m.file), applyMutant(sources[m.file], m));
    let status = "survived";
    let killers = [];
    if ((await moon(["check", pkg, "--target", target], 600000)).code !== 0) status = "invalid";
    else {
      const run = await moon(test, timeout);
      const t = totals(run.out);
      if (run.timedOut || !t) {
        status = run.timedOut ? "timeout" : "crash";
        for (const name of names) {
          const one = await moon([...test, "-F", name.replace(/^[^:]+: /, "").replace(/[*?[\]]/g, "?")], timeout);
          if (one.timedOut || totals(one.out)?.[3] !== "0") killers.push(name);
        }
      } else if (t[3] !== "0") {
        status = "killed";
        killers = failed(run.out);
      }
    }
    writeFileSync(path.join(dir, m.file), sources[m.file]);
    results.push({ ...m, status, killers });
    process.stderr.write({ killed: ".", survived: "S", invalid: "x", timeout: "T", crash: "C" }[status]);
  }
  process.stderr.write("\n");
  const count = (s) => results.filter((r) => r.status === s).length;
  const killed = count("killed") + count("timeout") + count("crash");
  const survivors = results.filter((r) => r.status === "survived");
  const perTest = attribution(names, results);
  console.log(`\n${pkg}: ${killed} killed, ${survivors.length} survived of ${chosen.length} (${all.length} generated), score ${((100 * killed) / (killed + survivors.length)).toFixed(1)}%`);
  console.log("survivors (a test gap, an equivalent change, or dead code: read each):");
  for (const m of survivors) console.log("  " + show(m));
  console.log("tests that are the only one to catch nothing (redundant or weak only if reading them agrees):");
  for (const [name, t] of Object.entries(perTest)) if (t.unique === 0) console.log(`  ${name}: kills ${t.kills}, unique 0`);
  return {
    package: pkg,
    files: only ?? undefined,
    target,
    tests: Number(totals(base.out)[1]),
    generated: all.length,
    sampled: chosen.length,
    seed: chosen.length < all.length ? seed : null,
    killed: count("killed"),
    timeout: count("timeout"),
    crash: count("crash"),
    survived: survivors.length,
    invalid: count("invalid"),
    score: killed / (killed + survivors.length),
    seconds: Math.round((Date.now() - started) / 1000),
    perTest,
    survivors: survivors.map((m) => ({ file: m.file, line: m.line, op: m.op, from: m.orig, to: m.repl, code: context(m) })),
  };
}

work = mkdtempSync(path.join(tmpdir(), "mbt-map-mutation-"));
execFileSync("git", ["worktree", "add", "--detach", "--force", work, "HEAD"], { cwd: ROOT, stdio: "ignore" });
try {
  for (const pkg of packages) {
    const summary = await runPackage(pkg.replace(/\/$/, ""));
    if (!summary) continue;
    const env = { moon: execFileSync("moon", ["version"], { encoding: "utf8" }).trim(), node: process.version };
    const part = only ? "-" + only.map((f) => f.replace(/\.mbt$/, "")).join("-") : "";
    const file = path.join(ROOT, "bench/results", `mutation-${summary.package.replaceAll("/", "-")}${part}.json`);
    writeFileSync(file, JSON.stringify({ env, ...summary }, null, 2) + "\n");
  }
} finally {
  cleanup();
}
