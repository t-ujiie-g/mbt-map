import assert from "node:assert/strict";
import test from "node:test";
import { applyMutant, attribution, mask, mutantsOf, sample } from "./mutants.mjs";

const texts = (src) => mutantsOf("f.mbt", src).map((m) => `${m.op} ${m.orig}>${m.repl}`);

test("mask blanks comments, literals, attributes and block separators and keeps every offset", () => {
  const src = '///|\n#inline\nfn f() -> Int { // a < b\n  g("x + y", \'-\') * 2\n}\n  #|a == b\n';
  const m = mask(src);
  assert.equal(m.length, src.length);
  assert.equal(m.replace(/ +/g, " "), " \n \nfn f() -> Int { \n g( , ) * 2\n}\n \n");
  assert.equal(m.indexOf("*"), src.indexOf("*"));
});

test("operators are swapped for their neighbour, and arrows, ranges and unary signs are left alone", () => {
  assert.deepEqual(texts("fn f(a : Int, b : Int) -> Bool { a + b <= -a && a != b }"), [
    "arith +>-",
    "rel <=><",
    "bool &&>||",
    "rel !=>==",
  ]);
  assert.deepEqual(texts("for i in 0..<n { g(x => x) }"), ["int 0>1"]);
});

test("integer literals are nudged, floats and tuple accessors are not", () => {
  assert.deepEqual(texts("let a = (0, 1, 7, 0xFFUL, 2.5, t.0)"), ["int 0>1", "int 1>0", "int 1>2", "int 7>8", "int 0xFFUL>0x100UL"]);
});

test("an if condition becomes true and false, up to the brace outside brackets", () => {
  const src = "if f(a, { x: 1 }.x) { true } else { false }";
  const ifs = mutantsOf("f.mbt", src).filter((m) => m.op === "if");
  assert.deepEqual(
    ifs.map((m) => applyMutant(src, m)),
    ["if true { true } else { false }", "if false { true } else { false }"],
  );
});

test("a mutant records its line and applies at its offsets", () => {
  const src = "let a = 1\nlet b = a > 2\n";
  const m = mutantsOf("f.mbt", src).find((x) => x.op === "rel");
  assert.equal(m.line, 2);
  assert.equal(applyMutant(src, m), "let a = 1\nlet b = a >= 2\n");
});

test("sample is deterministic per seed, keeps order, and returns everything when asked for no fewer", () => {
  const list = Array.from({ length: 50 }, (_, i) => i);
  const a = sample(list, 10, 1);
  assert.equal(a.length, 10);
  assert.deepEqual(a, sample(list, 10, 1));
  assert.notDeepEqual(a, sample(list, 10, 2));
  assert.deepEqual(a, [...a].sort((x, y) => x - y));
  assert.equal(sample(list, 0, 1), list);
  assert.equal(sample(list, 50, 1), list);
});

test("attribution counts kills and the kills no other test makes, and lists tests that kill nothing", () => {
  const per = attribution(["a", "b", "c"], [{ killers: ["a", "b"] }, { killers: ["a"] }, { killers: [] }]);
  assert.deepEqual(per, { a: { kills: 2, unique: 1 }, b: { kills: 1, unique: 0 }, c: { kills: 0, unique: 0 } });
});
