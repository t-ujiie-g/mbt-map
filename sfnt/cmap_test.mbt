///|
/// A format 4 subtable of `segments` (first and last character, delta, whether through the glyph
/// array), whose glyph array `ids` the segments that use it share in order.
fn format4(
  segments : Array[(Int32, Int32, Int32, Bool)],
  ids : Array[Int32],
) -> Array[Byte] {
  let n = segments.length()
  let out : Array[Byte] = []
  for v in [4, 16 + 8 * n + 2 * ids.length(), 0, 2 * n, 0, 0, 0] {
    be16(out, v)
  }
  for s in segments {
    be16(out, s.1)
  }
  be16(out, 0)
  for s in segments {
    be16(out, s.0)
  }
  for s in segments {
    be16(out, s.2)
  }
  let mut k = 0
  for i, s in segments {
    if s.3 {
      be16(out, 2 * (n - i) + 2 * k)
      k += s.1 - s.0 + 1
    } else {
      be16(out, 0)
    }
  }
  for id in ids {
    be16(out, id)
  }
  out
}

///|
/// A format 12 subtable of `groups` (first and last character, the first one's glyph).
fn format12(groups : Array[(Int32, Int32, Int32)]) -> Array[Byte] {
  let out : Array[Byte] = []
  be16(out, 12)
  be16(out, 0)
  be32(out, 16 + 12 * groups.length())
  be32(out, 0)
  be32(out, groups.length())
  for g in groups {
    be32(out, g.0)
    be32(out, g.1)
    be32(out, g.2)
  }
  out
}

///|
fn mapped(cmap : Array[Byte]) -> @sfnt.Font {
  font(replaced("cmap", cmap))
}

///|
test "format 4: a search through many segments, by delta and through the glyph array" {
  let f = mapped(
    cmap_of([
      (
        3,
        1,
        format4(
          [
            (0x20, 0x20, 1 - 0x20, false),
            (0x30, 0x31, 2 - 0x30, false),
            (0x40, 0x43, 1, true),
            (0x50, 0x50, 4 - 0x50, false),
            (0x60, 0x60, 5 - 0x60, false),
            (0xFFF0, 0xFFFF, 3, false),
          ],
          [0, 1, 2, 5],
        ),
      ),
    ]),
  )
  let codes = [
    0x1F, 0x20, 0x21, 0x30, 0x31, 0x40, 0x41, 0x42, 0x43, 0x44, 0x50, 0x60, 0xFFFE,
    0xFFFF, 0x10020,
  ]
  // A glyph array's 0 stays 0 whatever the delta; a glyph past the font's is none.
  assert_eq(codes.map(c => f.glyph(c)), [
    0, 1, 0, 2, 3, 0, 2, 3, 0, 0, 4, 5, 1, 2, 0,
  ])
  let one = mapped(
    cmap_of([(3, 1, format4([(0x41, 0xFFFF, -0x40, false)], []))]),
  )
  assert_eq([0x40, 0x41, 0x42].map(c => one.glyph(c)), [0, 1, 2])
}

///|
test "format 12: a search through groups that stops at the last one" {
  let groups = format12([
    (0x20, 0x20, 1),
    (0x30, 0x31, 2),
    (0x1F600, 0x1F600, 5),
  ])
  // Bytes after the subtable that would read as a fourth group.
  let after : Array[Byte] = []
  for v in [0x1F602, 0x1F602, 2] {
    be32(after, v)
  }
  let f = mapped(cmap_of([(3, 10, groups), (0, 4, after)]))
  assert_eq(
    [0x1F, 0x20, 0x21, 0x30, 0x31, 0x1F600, 0x1F602].map(c => f.glyph(c)),
    [0, 1, 0, 2, 3, 5, 0],
  )
}

///|
test "a glyph array read up to the file's last byte, and not past it" {
  let cmap = cmap_of([
    (3, 1, format4([(0x41, 0x42, 0, true), (0xFFFF, 0xFFFF, 1, false)], [3])),
  ])
  let f = font([..without(tables(), "cmap"), ("cmap", cmap)])
  assert_eq(f.glyph(0x41), 3)
  assert_eq(f.glyph(0x42), 0)
  assert_true(f.subset([3]) is Ok(_))
}

///|
test "a record pointing past the file is passed over for the next one" {
  let basic = of(tables(), "cmap")[12:].to_owned()
  let cmap : Array[Byte] = []
  for v in [0, 2, 3, 1] {
    be16(cmap, v)
  }
  be32(cmap, 4 + 16 + basic.length() + 2)
  be16(cmap, 3)
  be16(cmap, 1)
  be32(cmap, 4 + 16)
  cmap.append(basic)
  let f = font([..without(tables(), "cmap"), ("cmap", cmap)])
  assert_eq(f.glyph(65), 1)
}

///|
test "which encodings and formats a cmap is read in, and subtables that do not fit" {
  let basic = of(tables(), "cmap")[12:].to_owned()
  let full = of(tables(wide=true), "cmap")[12:].to_owned()
  let none = "a font without a Unicode character map"
  let read = (records : Array[(Int32, Int32, Array[Byte])]) => {
    match @sfnt.Font::parse(file(replaced("cmap", cmap_of(records)))) {
      Ok(f) => "glyph \{f.glyph(65)}"
      Err(message) => message
    }
  }
  assert_eq(read([(0, 3, basic)]), "glyph 1")
  assert_eq(read([(3, 1, basic[:40].to_owned())]), "glyph 1")
  assert_eq(read([(3, 1, basic[:39].to_owned())]), none)
  assert_eq(read([(3, 10, format12([]))]), "glyph 0")
  assert_eq(read([(3, 10, full[:full.length() - 1].to_owned())]), none)
  for record in [(3, 1), (1, 10), (0, 3), (1, 4)] {
    assert_eq(read([(record.0, record.1, full)]), none)
  }
  let junk : Array[(Int32, Int32, Array[Byte])] = Array::make(511, (1, 0, []))
  assert_eq(read([..junk, (3, 1, basic)]), "glyph 1")
  assert_eq(read([..junk, (1, 0, []), (3, 1, basic)]), none)
}
