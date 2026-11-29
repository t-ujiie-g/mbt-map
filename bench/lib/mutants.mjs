// Text-level mutants of MoonBit source for bench/mutation/run.mjs. Every operator keeps
// the type of what it replaces, so a mutant that does not compile is rare.

/** `src` with comments, string and char literals, attributes and `///|` lines blanked, offsets kept. */
export function mask(src) {
  const out = src.split("");
  const blank = (a, b) => {
    for (let i = a; i < b; i++) if (out[i] !== "\n") out[i] = " ";
  };
  const eolFrom = (i) => (src.indexOf("\n", i) < 0 ? src.length : src.indexOf("\n", i));
  let lineStart = true;
  for (let i = 0; i < src.length; ) {
    const c = src[i];
    if (lineStart) {
      let j = i;
      while (src[j] === " " || src[j] === "\t") j++;
      if (src[j] === "#" || src.startsWith("$|", j) || src.startsWith("///|", j)) {
        blank(i, eolFrom(j));
        i = eolFrom(j);
        continue;
      }
      lineStart = false;
    }
    if (c === "\n") {
      lineStart = true;
      i++;
    } else if (c === "/" && src[i + 1] === "/") {
      blank(i, eolFrom(i));
      i = eolFrom(i);
    } else if (c === '"') {
      let j = i + 1;
      while (j < src.length && src[j] !== '"' && src[j] !== "\n") j += src[j] === "\\" ? 2 : 1;
      blank(i, j + 1);
      i = j + 1;
    } else if (c === "'") {
      const m = /^'(\\u\{[0-9a-fA-F]+\}|\\.|[^'\\\n])'/.exec(src.slice(i, i + 16));
      if (m) blank(i, i + m[0].length);
      i += m ? m[0].length : 1;
    } else i++;
  }
  return out.join("");
}

const TOKEN =
  /0[xX][0-9a-fA-F_]+(?:UL|U|L|N)?|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?(?:UL|U|L|N)?|[A-Za-z_][A-Za-z0-9_]*|\.\.<=|\.\.<|\.\.=|\.\.|<<=|>>=|->|=>|\|>|<<|>>|<=|>=|==|!=|\+=|-=|\*=|\/=|&&|\|\||[-+*\/<>=!&|^%~?:;,.@#(){}\[\]]/g;
const KEYWORDS = new Set("return if else match while for in let mut continue break fn pub priv const is as raise try catch".split(" "));
const SWAPS = {
  "<": ["<=", "rel"],
  "<=": ["<", "rel"],
  ">": [">=", "rel"],
  ">=": [">", "rel"],
  "==": ["!=", "rel"],
  "!=": ["==", "rel"],
  "+": ["-", "arith"],
  "-": ["+", "arith"],
  "*": ["/", "arith"],
  "/": ["*", "arith"],
  "+=": ["-=", "arith"],
  "-=": ["+=", "arith"],
  "*=": ["/=", "arith"],
  "/=": ["*=", "arith"],
  "&&": ["||", "bool"],
  "||": ["&&", "bool"],
};

/**
 * The mutants of one file, each `{ file, op, start, end, orig, repl, line }`. `op`: `rel` and
 * `arith` swap an operator for its neighbour, `bool` swaps `&&` and `||`, `boollit` flips a
 * literal, `int` nudges an integer literal (0 and 1 to each other, 1 also to 2, n to n + 1),
 * `if` replaces a condition by `true` or `false`. Floats and unary signs are left alone.
 */
export function mutantsOf(file, src) {
  const toks = [...mask(src).matchAll(TOKEN)].map((t) => ({ s: t[0], i: t.index }));
  const out = [];
  const add = (op, start, end, repl) =>
    out.push({ file, op, start, end, orig: src.slice(start, end), repl, line: src.slice(0, start).split("\n").length });
  const isOperand = (t) => t && (/^[)\]]$/.test(t.s) || (/^[A-Za-z0-9_]/.test(t.s) && !KEYWORDS.has(t.s)));
  toks.forEach((t, k) => {
    const prev = toks[k - 1];
    const end = t.i + t.s.length;
    if (SWAPS[t.s]) {
      if ((t.s === "+" || t.s === "-") && !isOperand(prev)) return;
      add(SWAPS[t.s][1], t.i, end, SWAPS[t.s][0]);
    } else if (t.s === "true" || t.s === "false") {
      add("boollit", t.i, end, t.s === "true" ? "false" : "true");
    } else if (/^\d/.test(t.s)) {
      const m = /^(0[xX][0-9a-fA-F_]+|\d[\d_]*)(UL|U|L|N)?$/.exec(t.s);
      if (!m || prev?.s === ".") return;
      const body = m[1].replaceAll("_", "");
      const v = BigInt(body);
      const text = (n) => (/^0[xX]/.test(body) ? "0x" + n.toString(16) : n.toString()) + (m[2] ?? "");
      for (const n of v === 0n ? [1n] : v === 1n ? [0n, 2n] : [v + 1n]) add("int", t.i, end, text(n));
    } else if (t.s === "if") {
      let depth = 0;
      for (let j = k + 1; j < toks.length; j++) {
        const s = toks[j].s;
        if (s === "(" || s === "[") depth++;
        else if (s === ")" || s === "]") depth--;
        else if (s === "{" && depth === 0) {
          if (j === k + 1) break;
          const [a, b] = [toks[k + 1].i, toks[j - 1].i + toks[j - 1].s.length];
          for (const repl of ["true", "false"]) if (src.slice(a, b) !== repl) add("if", a, b, repl);
          break;
        }
      }
    }
  });
  return out;
}

/** `src` with mutant `m` applied. */
export const applyMutant = (src, m) => src.slice(0, m.start) + m.repl + src.slice(m.end);

/** `n` of `list` in their original order, chosen by a generator seeded with `seed`; all of them when `n` is 0 or not fewer. */
export function sample(list, n, seed) {
  if (n <= 0 || list.length <= n) return list;
  let a = seed >>> 0;
  const random = () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const idx = list.map((_, i) => i);
  for (let i = idx.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [idx[i], idx[j]] = [idx[j], idx[i]];
  }
  return idx
    .slice(0, n)
    .sort((x, y) => x - y)
    .map((i) => list[i]);
}

/** Per test, how many of `results` it kills and how many only it kills; `names` seeds the tests that kill nothing. */
export function attribution(names, results) {
  const per = Object.fromEntries(names.map((n) => [n, { kills: 0, unique: 0 }]));
  for (const r of results) {
    for (const k of r.killers) (per[k] ??= { kills: 0, unique: 0 }).kills++;
    if (r.killers.length === 1) per[r.killers[0]].unique++;
  }
  return per;
}
