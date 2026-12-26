///|
/// A composite glyph of `parts` (flags, glyph): arguments of words or bytes and the scale its
/// flags say, all zero.
fn composed(parts : Array[(Int32, Int32)]) -> Array[Byte] {
  let g : Array[Byte] = []
  be16(g, -1)
  for _ in 0..<4 {
    be16(g, 0)
  }
  for part in parts {
    let (flags, glyph) = part
    be16(g, flags)
    be16(g, glyph)
    let args = if (flags & 0x0001) != 0 { 4 } else { 2 }
    let scale = if (flags & 0x0008) != 0 {
      2
    } else if (flags & 0x0040) != 0 {
      4
    } else if (flags & 0x0080) != 0 {
      8
    } else {
      0
    }
    g.append(zeros(args + scale))
  }
  g
}

///|
fn made(
  t : Array[(String, Array[Byte])],
  wanted : Array[Int32],
) -> Result[Array[Int32], String] {
  font(t).subset(wanted).map(s => s.glyphs)
}

///|
test "components after one, two and four scale numbers are found and renumbered" {
  let b = composed([(0x0028, 3), (0x0060, 5), (0x00A0, 1), (0x0000, 4)])
  let s = font(tables(b~)).subset([2]).unwrap()
  assert_eq(s.glyphs, [0, 1, 2, 3, 4, 5])
  let glyf = read(s.bytes, "glyf")
  let renumbered = composed([(0x0028, 3), (0x0060, 5), (0x00A0, 1), (0x0000, 4)])
  assert_eq(
    glyf[24:24 + b.length()].to_owned(),
    renumbered.map(x => x.to_int()),
  )
}

///|
test "composites: a last component of words, glyph 0 as a component, a header alone" {
  assert_true(made(tables(b=composed([(0x0001, 3)])), [2]) is Ok([0, 2, 3]))
  assert_true(made(tables(b=composed([(0x0000, 0)])), [2]) is Ok([0, 2]))
  assert_true(made(tables(b=composed([])), [2]) is Err("malformed font"))
  // No contours is a simple glyph, not a composite.
  assert_true(made(tables(b=zeros(12)), [2]) is Ok([0, 2]))
  assert_true(made(tables(), [6]) is Ok([0]))
}

///|
test "components renumbered past 255 keep their high byte" {
  let t = tables(parts=(300, 5), extra=295)
  let s = font(t).subset(Array::makei(301, i => i)).unwrap()
  assert_eq(s.glyphs.length(), 301)
  let glyf = read(s.bytes, "glyf")
  assert_eq(glyf[24:48].to_owned(), composite(300, 5).map(x => x.to_int()))
}

///|
test "offsets are short up to 2 x 65535 bytes of glyphs, odd glyphs counted padded" {
  let format = (big : Int32) => {
    let s = font(tables(big~)).subset([5]).unwrap()
    words(read(s.bytes, "head"))[25]
  }
  assert_eq(format(131_058), 0)
  assert_eq(format(131_057), 0)
  assert_eq(format(131_059), 1)
  assert_eq(format(131_060), 1)
  let odd = font(tables(big=13)).subset([5]).unwrap()
  assert_eq(read(odd.bytes, "glyf").length(), 26)
  assert_eq(words(read(odd.bytes, "loca")), [0, 6, 13])
}

///|
test "advances all alike leave one metric" {
  let t = tables()
  put16(of(t, "hmtx"), 0, 800)
  let s = font(t).subset([3]).unwrap()
  assert_eq(words(read(s.bytes, "hhea"))[17], 1)
  assert_eq(words(read(s.bytes, "hmtx")), [800, 10, 40])
}

///|
test "the directory's search fields, head's magic number kept and an empty table copied" {
  let search = (t : Array[(String, Array[Byte])]) => {
    let s = font(t).subset([1]).unwrap()
    words(s.bytes[4:12].to_array().map(b => b.to_int()))
  }
  assert_eq(search(tables()), [10, 128, 3, 32])
  assert_eq(search(tables() |> without("cvt ") |> without("fpgm")), [
    8, 128, 3, 0,
  ])
  let six = tables()
    |> without("cvt ")
    |> without("fpgm")
    |> without("prep")
    |> without("post")
  assert_eq(search(six), [6, 64, 2, 32])
  let s = font(tables()).subset([1]).unwrap()
  assert_eq(read(s.bytes, "head")[12:16].to_owned(), [0x5F, 0x0F, 0x3C, 0xF5])
  assert_eq(search(replaced("cvt ", [])), [10, 128, 3, 32])
}

///|
test "characters at the edges of the ranges that need shaping" {
  let ranges = [
    (0x0300, 0x036F),
    (0x0590, 0x109F),
    (0x1780, 0x18AF),
    (0x1AB0, 0x1AFF),
    (0x1DC0, 0x1DFF),
    (0x200C, 0x200F),
    (0x202A, 0x202E),
    (0x2066, 0x2069),
    (0x20D0, 0x20FF),
    (0x3099, 0x309A),
    (0xA800, 0xAAFF),
    (0xFB1D, 0xFE0F),
    (0xFE20, 0xFE2F),
    (0xFE70, 0xFEFF),
    (0x10800, 0x11FFF),
    (0x1E800, 0x1EFFF),
    (0xE0100, 0xE01EF),
  ]
  for r in ranges {
    assert_true(@sfnt.needs_shaping(r.0), msg="\{r.0}")
    assert_true(@sfnt.needs_shaping(r.1), msg="\{r.1}")
    assert_false(@sfnt.needs_shaping(r.0 - 1), msg="\{r.0 - 1}")
    assert_false(@sfnt.needs_shaping(r.1 + 1), msg="\{r.1 + 1}")
  }
}
