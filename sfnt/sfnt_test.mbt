///|
fn be16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v >> 8).to_byte())
  out.push(v.to_byte())
}

///|
fn be32(out : Array[Byte], v : Int32) -> Unit {
  be16(out, v >> 16)
  be16(out, v)
}

///|
fn zeros(n : Int32) -> Array[Byte] {
  Array::make(n, b'\x00')
}

///|
fn put16(table : Array[Byte], at : Int32, v : Int32) -> Unit {
  table[at] = (v >> 8).to_byte()
  table[at + 1] = v.to_byte()
}

///|
fn tag(name : String) -> Int32 {
  let mut v = 0
  for c in name {
    v = (v << 8) | c.to_int()
  }
  v
}

///|
/// A glyph of one contour whose bytes after the header are `fill`, `len` bytes long.
fn simple(len : Int32, fill : Int32) -> Array[Byte] {
  let g : Array[Byte] = [0, 1]
  while g.length() < len {
    g.push(fill.to_byte())
  }
  g
}

///|
/// A glyph composed of `first` (its offsets as words) and `second` (as bytes).
fn composite(first : Int32, second : Int32) -> Array[Byte] {
  let g : Array[Byte] = []
  be16(g, -1)
  for _ in 0..<4 {
    be16(g, 7)
  }
  be16(g, 0x0021)
  be16(g, first)
  be32(g, 0x00010002)
  be16(g, 0)
  be16(g, second)
  be16(g, 0x0304)
  g
}

///|
/// A font of glyphs 0, A, B (composed of `parts`, or `b`), C, D (empty), E and `extra` empty ones.
/// A to C map by a delta and D, E through the glyph array (format 4), or with `wide` A to C and
/// U+1F600, U+1F601 as D, E (format 12). Advances are 500, 600, 700 and 800 from C on.
fn tables(
  parts~ : (Int32, Int32) = (3, 5),
  b? : Array[Byte],
  long~ : Bool = true,
  wide~ : Bool = false,
  fs_type~ : Int32 = 0,
  big~ : Int32 = 12,
  extra~ : Int32 = 0,
) -> Array[(String, Array[Byte])] {
  let glyphs = [
    simple(12, 0xA0),
    simple(if long { 11 } else { 12 }, 0xA1),
    b.unwrap_or(composite(parts.0, parts.1)),
    simple(12, 0xA3),
    [],
    simple(big, 0xA5),
  ]
  for _ in 0..<extra {
    glyphs.push([])
  }
  let glyf : Array[Byte] = []
  let loca : Array[Byte] = []
  for g in [..glyphs, []] {
    if long {
      be32(loca, glyf.length())
    } else {
      be16(loca, glyf.length() / 2)
    }
    glyf.append(g)
  }
  let head = zeros(54)
  for i, v in [0x1234, 0x5678, 0x5F0F, 0x3CF5] {
    put16(head, 8 + 2 * i, v)
  }
  put16(head, 18, 1000)
  for i, v in [-50, -200, 900, 800] {
    put16(head, 36 + 2 * i, v)
  }
  put16(head, 44, 2)
  put16(head, 50, if long { 1 } else { 0 })
  let hhea = zeros(36)
  put16(hhea, 4, 800)
  put16(hhea, 6, -200)
  put16(hhea, 34, 4)
  let maxp : Array[Byte] = []
  be32(maxp, 0x00010000)
  be16(maxp, glyphs.length())
  for i in 0..<26 {
    maxp.push(i.to_byte())
  }
  let hmtx : Array[Byte] = []
  for i, advance in [500, 600, 700, 800] {
    be16(hmtx, advance)
    be16(hmtx, 10 * (i + 1))
  }
  be16(hmtx, 50)
  be16(hmtx, -60)
  for _ in 0..<extra {
    be16(hmtx, 0)
  }
  let cmap : Array[Byte] = []
  be16(cmap, 0)
  be16(cmap, 1)
  be16(cmap, 3)
  be16(cmap, if wide { 10 } else { 1 })
  be32(cmap, 12)
  if wide {
    be16(cmap, 12)
    be16(cmap, 0)
    be32(cmap, 40)
    be32(cmap, 0)
    be32(cmap, 2)
    for v in [65, 67, 1, 0x1F600, 0x1F601, 4] {
      be32(cmap, v)
    }
  } else {
    for
      v in [
        4, 40, 0, 6, 4, 1, 2, 67, 69, 0xFFFF, 0, 65, 68, 0xFFFF, 0xFFC0, 0, 1, 0,
        4, 0, 4, 5,
      ] {
      be16(cmap, v)
    }
  }
  let os2 = zeros(96)
  put16(os2, 0, 2)
  put16(os2, 8, fs_type)
  put16(os2, 30, 0x0500)
  put16(os2, 88, 700)
  let post = zeros(32)
  put16(post, 0, 2)
  put16(post, 4, -12)
  put16(post, 14, 1)
  let name : Array[Byte] = []
  let text = "Test Font-1!"
  for v in [0, 1, 18, 3, 1, 0x409, 6, 2 * text.length(), 0] {
    be16(name, v)
  }
  for c in text {
    be16(name, c.to_int())
  }
  [
    ("OS/2", os2),
    ("cmap", cmap),
    ("cvt ", [1, 2, 3, 4]),
    ("fpgm", [5, 6]),
    ("glyf", glyf),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
    ("name", name),
    ("post", post),
    ("prep", [7]),
  ]
}

///|
/// The font file of `tables`, starting with `kind`.
fn file(
  tables : Array[(String, Array[Byte])],
  kind~ : Int32 = 0x00010000,
) -> Bytes {
  let out : Array[Byte] = []
  be32(out, kind)
  be16(out, tables.length())
  for _ in 0..<3 {
    be16(out, 0)
  }
  let mut offset = 12 + 16 * tables.length()
  for t in tables {
    be32(out, tag(t.0))
    be32(out, 0)
    be32(out, offset)
    be32(out, t.1.length())
    offset += t.1.length()
  }
  for t in tables {
    out.append(t.1)
  }
  Bytes::from_array(out)
}

///|
fn without(
  tables : Array[(String, Array[Byte])],
  name : String,
) -> Array[(String, Array[Byte])] {
  tables.filter(t => t.0 != name)
}

///|
fn of(tables : Array[(String, Array[Byte])], name : String) -> Array[Byte] {
  tables.filter(t => t.0 == name)[0].1
}

///|
fn font(tables : Array[(String, Array[Byte])]) -> @sfnt.Font {
  @sfnt.Font::parse(file(tables)).unwrap()
}

///|
fn refused(bytes : Bytes) -> String {
  match @sfnt.Font::parse(bytes) {
    Ok(_) => "read"
    Err(message) => message
  }
}

///|
/// The table `name` of a font file written by `subset`, with the tags of all its tables.
fn read(bytes : Bytes, name : String) -> Array[Int32] {
  let u16 = (at : Int32) => (bytes[at].to_int() << 8) | bytes[at + 1].to_int()
  for i in 0..<u16(4) {
    let record = 12 + 16 * i
    if ((u16(record) << 16) | u16(record + 2)) == tag(name) {
      let start = (u16(record + 8) << 16) | u16(record + 10)
      let len = (u16(record + 12) << 16) | u16(record + 14)
      return Array::makei(len, k => bytes[start + k].to_int())
    }
  }
  []
}

///|
fn words(table : Array[Int32]) -> Array[Int32] {
  Array::makei(table.length() / 2, i => (table[2 * i] << 8) | table[2 * i + 1])
}

///|
test "a font's size, glyph count and description" {
  let f = font(tables())
  assert_eq(f.units_per_em, 1000)
  assert_eq(f.glyphs, 6)
  let d = f.description()
  assert_eq(d.name, "TestFont-1")
  // Symbolic, italic (macStyle), fixed pitch (post) and serif (family class 5).
  assert_eq(d.flags, 4 | 64 | 1 | 2)
  assert_eq(d.bbox, (-50, -200, 900, 800))
  assert_eq(d.italic_angle, -12.0)
  assert_eq((d.ascent, d.descent, d.cap_height), (800, -200, 700))
}

///|
test "a font without OS/2, post and name describes itself from head and hhea" {
  let f = font(
    tables() |> without("OS/2") |> without("post") |> without("name"),
  )
  let d = f.description()
  assert_eq(d.name, "Font")
  assert_eq(d.flags, 4 | 64)
  assert_eq(d.italic_angle, 0.0)
  assert_eq(d.cap_height, 800)
}

///|
test "a Macintosh name is read a byte a character, a name cut short gives Font" {
  let t = tables()
  let name = of(t, "name")
  name.truncate(18)
  put16(name, 6, 1)
  put16(name, 14, 3)
  name.append([b'A', b' ', b'b'])
  assert_eq(font(t).description().name, "Ab")
  put16(name, 14, 300)
  assert_eq(font(t).description().name, "Font")
}

///|
test "characters map to glyphs by delta and through the glyph array (format 4)" {
  let f = font(tables())
  assert_eq([64, 65, 66, 67, 68, 69, 70].map(c => f.glyph(c)), [
    0, 1, 2, 3, 4, 5, 0,
  ])
  assert_eq(f.glyph(0xFFFF), 0)
  assert_eq(f.glyph(0x10041), 0)
  assert_eq(f.glyph(-1), 0)
}

///|
test "characters map to glyphs by groups (format 12)" {
  let f = font(tables(wide=true))
  assert_eq(
    [64, 65, 67, 68, 0x1F5FF, 0x1F600, 0x1F601, 0x1F602].map(c => f.glyph(c)),
    [0, 1, 3, 0, 0, 4, 5, 0],
  )
}

///|
test "a glyph the map gives outside the font is no glyph" {
  let t = tables()
  put16(of(t, "cmap"), 12 + 14 + 14, 0xFFC0 + 10)
  let f = font(t)
  assert_eq(f.glyph(65), 0)
  assert_eq(f.glyph(68), 4)
}

///|
test "advances, the last one repeated for the glyphs after it" {
  let f = font(tables())
  assert_eq([0, 1, 2, 3, 4, 5, 6, -1].map(g => f.advance(g)), [
    500, 600, 700, 800, 800, 800, 0, 0,
  ])
}

///|
test "what is not a single static TrueType font is refused by its kind" {
  assert_eq(refused(b"\x00\x01\x00\x00"), "not a font, or one over 64 MB")
  assert_eq(
    refused(file(tables(), kind=tag("OTTO"))),
    "a font with CFF outlines: a TrueType font (glyf) is needed",
  )
  assert_eq(
    refused(file(tables(), kind=tag("ttcf"))),
    "a font collection: a single TrueType font is needed",
  )
  assert_eq(
    refused(file(tables(), kind=tag("wOFF"))),
    "a WOFF file: the TrueType file is needed",
  )
  assert_eq(
    refused(file(tables(), kind=tag("wOF2"))),
    "a WOFF file: the TrueType file is needed",
  )
  assert_eq(refused(file(tables(), kind=0x00020000)), "not a TrueType font")
  assert_true(@sfnt.Font::parse(file(tables(), kind=tag("true"))) is Ok(_))
  assert_eq(
    refused(file([..tables(), ("fvar", [0, 0, 0, 0])])),
    "a variable font: a static TrueType font is needed",
  )
  assert_eq(
    refused(file(tables() |> without("glyf"))),
    "a font without glyf outlines",
  )
}

///|
test "a font that forbids embedding or subsetting is refused" {
  let message = "the font's license does not let it be embedded as a subset"
  assert_eq(refused(file(tables(fs_type=2))), message)
  assert_eq(refused(file(tables(fs_type=0x0100))), message)
  assert_eq(refused(file(tables(fs_type=0x0200))), message)
  // Preview and print (4) and editable (8) embedding allow a subset in a document.
  assert_true(@sfnt.Font::parse(file(tables(fs_type=4))) is Ok(_))
  assert_true(@sfnt.Font::parse(file(tables(fs_type=8))) is Ok(_))
  assert_true(@sfnt.Font::parse(file(tables(fs_type=1))) is Ok(_))
}

///|
test "a font without a Unicode character map is refused" {
  let t = tables()
  put16(of(t, "cmap"), 4, 1)
  assert_eq(refused(file(t)), "a font without a Unicode character map")
  let cut = tables()
  put16(of(cut, "cmap"), 12 + 6, 4000)
  assert_eq(refused(file(cut)), "a font without a Unicode character map")
}

///|
test "malformed fonts are refused" {
  for name in ["head", "hhea", "maxp", "hmtx", "cmap"] {
    assert_eq(refused(file(tables() |> without(name))), "malformed font")
  }
  let whole = file(tables())
  assert_eq(refused(whole[:whole.length() - 1].to_owned()), "malformed font")
  let patched = (name : String, at : Int32, v : Int32) => {
    let t = tables()
    put16(of(t, name), at, v)
    refused(file(t))
  }
  assert_eq(patched("head", 18, 8), "malformed font")
  assert_eq(patched("head", 50, 2), "malformed font")
  assert_eq(patched("maxp", 4, 0), "malformed font")
  assert_eq(patched("maxp", 4, 7), "malformed font")
  assert_eq(patched("hhea", 34, 0), "malformed font")
  assert_eq(patched("hhea", 34, 7), "malformed font")
  let many = file(tables()).to_array()
  put16(many, 4, 513)
  assert_eq(refused(Bytes::from_array(many)), "malformed font")
}

///|
test "a subset holds the wanted glyphs, their components and glyph 0, renumbered" {
  let f = font(tables())
  let s = f.subset([2, 2, 99, -1]).unwrap()
  assert_eq(s.glyphs, [0, 2, 3, 5])
  let tags : Array[Int32] = []
  for i in 0..<10 {
    tags.push(words(Array::makei(4, k => s.bytes[12 + 16 * i + k].to_int()))[0])
  }
  assert_eq(s.bytes[4:6].to_owned(), b"\x00\x0A")
  assert_eq(words(read(s.bytes, "loca")), [0, 6, 18, 24, 30])
  let glyf = read(s.bytes, "glyf")
  assert_eq(glyf.length(), 60)
  // The composite's components 3 and 5 are now 2 and 3; the rest of it is as it was.
  let was = composite(2, 3).map(b => b.to_int())
  assert_eq(glyf[12:36].to_owned(), was)
  assert_eq(glyf[36:48].to_owned(), simple(12, 0xA3).map(b => b.to_int()))
  assert_eq(words(read(s.bytes, "hmtx")), [500, 10, 700, 30, 800, 40, 0xFFC4])
  assert_eq(words(read(s.bytes, "hhea"))[17], 3)
  assert_eq(words(read(s.bytes, "hhea"))[2], 800)
  let maxp = read(s.bytes, "maxp")
  assert_eq(maxp[0:6].to_owned(), [0, 1, 0, 0, 0, 4])
  assert_eq(maxp[6:].to_owned(), Array::makei(26, i => i))
  assert_eq(words(read(s.bytes, "head"))[25], 0)
  assert_eq(words(read(s.bytes, "head"))[9], 1000)
  assert_eq(read(s.bytes, "cvt "), [1, 2, 3, 4])
  assert_eq(read(s.bytes, "fpgm"), [5, 6])
  assert_eq(read(s.bytes, "prep"), [7])
  let post = read(s.bytes, "post")
  assert_eq(post.length(), 32)
  assert_eq(post[0:8].to_owned(), [0, 3, 0, 0, 0xFF, 0xF4, 0, 0])
  assert_eq(read(s.bytes, "cmap"), [])
  assert_eq(read(s.bytes, "name"), [])
  assert_eq(read(s.bytes, "OS/2"), [])
  assert_true(tags.length() == 10)
}

///|
test "a subset's file and tables add up to their checksums" {
  let s = font(tables()).subset([1, 4]).unwrap()
  assert_eq(s.glyphs, [0, 1, 4])
  let sum = (from : Int32, len : Int32) => {
    let mut total = 0
    for i in 0..<len {
      total += s.bytes[from + i].to_int() << (24 - 8 * (i % 4))
    }
    total
  }
  assert_eq(s.bytes.length() % 4, 0)
  assert_eq(sum(0, s.bytes.length()), 0xB1B0AFBAU.reinterpret_as_int())
  let u32 = (at : Int32) => sum(at, 4)
  for i in 0..<10 {
    let record = 12 + 16 * i
    let (start, len) = (u32(record + 8), u32(record + 12))
    // The checksum of head counts its checksum adjustment as zero.
    let adjustment = if u32(record) == tag("head") { u32(start + 8) } else { 0 }
    assert_eq(sum(start, len) - adjustment, u32(record + 4))
    assert_eq(u32(record + 8) % 4, 0)
  }
  // An odd glyph is padded to the pairs of bytes short offsets count; the empty glyph has none.
  assert_eq(words(read(s.bytes, "loca")), [0, 6, 12, 12])
  assert_eq(read(s.bytes, "glyf")[23], 0)
  assert_eq(words(read(s.bytes, "hmtx")), [500, 10, 600, 20, 800, 50])
}

///|
test "a subset of a font with short offsets, and one too large for them" {
  let short = font(tables(long=false)).subset([5]).unwrap()
  assert_eq(short.glyphs, [0, 5])
  assert_eq(words(read(short.bytes, "loca")), [0, 6, 12])
  let large = font(tables(big=140_001)).subset([5]).unwrap()
  assert_eq(words(read(large.bytes, "head"))[25], 1)
  assert_eq(words(read(large.bytes, "loca")), [0, 0, 0, 12, 2, 0x22ED])
  assert_eq(read(large.bytes, "glyf").length(), 140_013)
}

///|
test "a subset without the optional tables" {
  let t = tables()
    |> without("cvt ")
    |> without("fpgm")
    |> without("prep")
    |> without("post")
  let s = font(t).subset([]).unwrap()
  assert_eq(s.glyphs, [0])
  assert_eq(s.bytes[4:6].to_owned(), b"\x00\x06")
  assert_eq(read(s.bytes, "post"), [])
  assert_eq(words(read(s.bytes, "hmtx")), [500, 10])
}

///|
test "a glyph composed of itself is taken once" {
  let s = font(tables(parts=(2, 3))).subset([2]).unwrap()
  assert_eq(s.glyphs, [0, 2, 3])
  assert_eq(
    read(s.bytes, "glyf")[12:36].to_owned(),
    composite(1, 2).map(b => b.to_int()),
  )
}

///|
test "malformed glyphs make no subset" {
  let refused = (t : Array[(String, Array[Byte])], wanted : Array[Int32]) => {
    match font(t).subset(wanted) {
      Ok(_) => "made"
      Err(message) => message
    }
  }
  // A component that is not one of the font's glyphs.
  assert_eq(refused(tables(parts=(3, 6)), [2]), "malformed font")
  assert_eq(refused(tables(parts=(3, 6)), [1]), "made")
  // A composite that ends within its second component.
  let cut = tables()
  put16(of(cut, "loca"), 4 * 3 + 2, 23 + 20)
  assert_eq(refused(cut, [2]), "malformed font")
  // Offsets that run backwards, and past the glyphs.
  let backwards = tables()
  put16(of(backwards, "loca"), 4 * 2 + 2, 5)
  assert_eq(refused(backwards, [1]), "malformed font")
  let past = tables()
  put16(of(past, "loca"), 4 * 6 + 2, 500)
  assert_eq(refused(past, [5]), "malformed font")
  assert_eq(refused(past, [1]), "made")
}

///|
/// The tables of `tables()` with `name`'s replaced by `table`.
fn replaced(name : String, table : Array[Byte]) -> Array[(String, Array[Byte])] {
  tables().map(t => if t.0 == name { (name, table) } else { t })
}

///|
/// A `cmap` of `records` (platform, encoding, subtable), each subtable after the others.
fn cmap_of(records : Array[(Int32, Int32, Array[Byte])]) -> Array[Byte] {
  let out : Array[Byte] = []
  be16(out, 0)
  be16(out, records.length())
  let mut offset = 4 + 8 * records.length()
  for r in records {
    be16(out, r.0)
    be16(out, r.1)
    be32(out, offset)
    offset += r.2.length()
  }
  for r in records {
    out.append(r.2)
  }
  out
}

///|
test "the cmap read is full Unicode before the basic plane, Windows before Unicode" {
  // Each subtable's second copy maps A one glyph further on.
  let basic = of(tables(), "cmap")[12:].to_owned()
  let basic_b = basic.copy()
  basic_b[29] = basic_b[29] + 1
  let full = of(tables(wide=true), "cmap")[12:].to_owned()
  let full_b = full.copy()
  full_b[27] = full_b[27] + 1
  let a = (records : Array[(Int32, Int32, Array[Byte])]) => {
    font(replaced("cmap", cmap_of(records))).glyph(65)
  }
  assert_eq(a([(0, 3, basic_b), (3, 1, basic)]), 1)
  assert_eq(a([(3, 1, basic), (0, 3, basic_b)]), 1)
  assert_eq(a([(3, 1, basic), (0, 4, full_b)]), 2)
  assert_eq(a([(0, 4, full_b), (3, 10, full)]), 1)
  assert_eq(a([(3, 10, full), (0, 4, full_b)]), 1)
}

///|
test "a subset keeps an hhea longer than its 36 bytes, the metrics count in place" {
  let s = font(replaced("hhea", of(tables(), "hhea") + [1, 2, 3, 4]))
    .subset([2])
    .unwrap()
  let hhea = read(s.bytes, "hhea")
  assert_eq(hhea.length(), 40)
  assert_eq(words(hhea)[17], 3)
  assert_eq(hhea[36:].to_owned(), [1, 2, 3, 4])
}

///|
test "a subset larger than its file, outlines shared through loca, is refused" {
  let glyf = of(tables(big=2000), "glyf")
  let loca : Array[Byte] = []
  for v in [0, glyf.length(), 0, glyf.length(), 0, glyf.length(), glyf.length()] {
    be32(loca, v)
  }
  let shared = tables(big=2000).map(t => {
    if t.0 == "loca" {
      ("loca", loca)
    } else {
      t
    }
  })
  let f = font(shared)
  assert_true(f.subset([]) is Ok(_))
  assert_true(f.subset([2]) is Err("malformed font"))
  assert_true(font(tables(big=2000)).subset([1, 2, 3, 4, 5]) is Ok(_))
}
