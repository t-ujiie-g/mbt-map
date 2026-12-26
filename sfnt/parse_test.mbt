///|
fn patched(
  name : String,
  at : Int32,
  v : Int32,
) -> Array[(String, Array[Byte])] {
  let t = tables()
  put16(of(t, name), at, v)
  t
}

///|
fn cut(name : String, len : Int32) -> Array[(String, Array[Byte])] {
  replaced(name, of(tables(), name)[:len].to_owned())
}

///|
test "a file is read from 12 bytes up to 64 MB" {
  let header : Array[Byte] = []
  be32(header, 0x00010000)
  for _ in 0..<4 {
    be16(header, 0)
  }
  assert_eq(refused(Bytes::from_array(header)), "a font without glyf outlines")
  assert_eq(
    refused(Bytes::from_array(header[:11].to_owned())),
    "not a font, or one over 64 MB",
  )
  let most = 64 * 1024 * 1024
  assert_eq(refused(Bytes::make(most, b'\x00')), "not a TrueType font")
  assert_eq(
    refused(Bytes::make(most + 1, b'\x00')),
    "not a font, or one over 64 MB",
  )
}

///|
test "a directory of 512 tables, an empty fvar, glyf or table at the file's end" {
  let many = [..tables(), ..Array::make(499, ("zzzz", []))]
  assert_eq(many.length(), 512)
  assert_eq(refused(file(many)), "read")
  assert_eq(
    refused(file([..tables(), ("fvar", [])])),
    "a variable font: a static TrueType font is needed",
  )
  assert_eq(refused(file(replaced("glyf", []))), "read")
  assert_eq(refused(file(replaced("loca", []))), "malformed font")
  // prep is the last table: an empty one starts where the file ends.
  let s = font(replaced("prep", [])).subset([1]).unwrap()
  assert_eq(s.bytes[4:6].to_owned(), b"\x00\x0A")
}

///|
test "tables just long enough are read, a byte shorter refused" {
  assert_eq(refused(file(cut("hhea", 35))), "malformed font")
  assert_eq(refused(file(cut("maxp", 5))), "malformed font")
  let s = font(cut("maxp", 6)).subset([1]).unwrap()
  assert_eq(read(s.bytes, "maxp"), [0, 1, 0, 0, 0, 2])
  assert_eq(refused(file(cut("hmtx", 19))), "malformed font")
  assert_eq(refused(file(cut("loca", 27))), "malformed font")
  let short = tables(long=false)
  assert_eq(
    refused(file(replaced("loca", of(short, "loca")[:13].to_owned()))),
    "malformed font",
  )
  assert_eq(refused(file(cut("cmap", 3))), "malformed font")
  assert_eq(
    refused(file(cut("cmap", 4))),
    "a font without a Unicode character map",
  )
}

///|
test "units per em from 16 to 16384, metrics from 1 to the glyph count" {
  for units in [16, 16384] {
    assert_eq(refused(file(patched("head", 18, units))), "read")
  }
  for units in [15, 16385] {
    assert_eq(refused(file(patched("head", 18, units))), "malformed font")
  }
  let one = font(patched("hhea", 34, 1))
  assert_eq([0, 3, 5].map(g => one.advance(g)), [500, 500, 500])
  let all = patched("hhea", 34, 6)
  let hmtx = of(all, "hmtx")
  hmtx.append([0, 0, 0, 0])
  assert_eq(refused(file(all)), "read")
}

///|
test "an OS/2 of 10 bytes is enough to forbid, and a shorter one is not read" {
  let t = cut("OS/2", 10)
  put16(of(t, "OS/2"), 8, 2)
  assert_eq(
    refused(file(t)),
    "the font's license does not let it be embedded as a subset",
  )
  let short = cut("OS/2", 9)
  of(short, "OS/2")[8] = b'\x01'
  assert_eq(refused(file(short)), "read")
}

///|
test "flags: italic from macStyle bit 1, fixed pitch from post, serif from the family class" {
  let flags = (t : Array[(String, Array[Byte])]) => font(t).description().flags
  assert_eq(flags(patched("head", 44, 0)), 4 | 1 | 2)
  assert_eq(flags(patched("head", 44, 1)), 4 | 1 | 2)
  assert_eq(flags(cut("post", 16)), 4 | 64 | 1 | 2)
  let proportional = patched("post", 14, 0)
  of(proportional, "post")[16] = b'\x01'
  assert_eq(flags(proportional), 4 | 64 | 2)
  for class in [0x0100, 0x0700] {
    assert_eq(flags(patched("OS/2", 30, class)), 4 | 64 | 1 | 2)
  }
  for class in [0x0000, 0x0800] {
    assert_eq(flags(patched("OS/2", 30, class)), 4 | 64 | 1)
  }
  assert_eq(flags(cut("OS/2", 32)), 4 | 64 | 1 | 2)
  assert_eq(flags(cut("OS/2", 31)), 4 | 64 | 1)
}

///|
test "the cap height is OS/2's from version 2 and 90 bytes, else the ascent; metrics are signed" {
  let cap = (t : Array[(String, Array[Byte])]) => {
    font(t).description().cap_height
  }
  assert_eq(cap(cut("OS/2", 90)), 700)
  assert_eq(cap(cut("OS/2", 89)), 800)
  assert_eq(cap(patched("OS/2", 0, 1)), 800)
  assert_eq(font(patched("head", 36, 0x8000)).description().bbox.0, -32768)
}

///|
/// A `name` table of `records` (platform, name id, text): Windows (3) and Unicode (0) text in
/// UTF-16BE, Macintosh (1) a byte a character.
fn name_table(records : Array[(Int32, Int32, String)]) -> Array[Byte] {
  let out : Array[Byte] = []
  let strings : Array[Byte] = []
  be16(out, 0)
  be16(out, records.length())
  be16(out, 6 + 12 * records.length())
  for r in records {
    let (platform, id, text) = r
    let from = strings.length()
    for c in text {
      if platform == 1 {
        strings.push(c.to_int().to_byte())
      } else {
        be16(strings, c.to_int())
      }
    }
    for v in [platform, 0, 0, id, strings.length() - from, from] {
      be16(out, v)
    }
  }
  out + strings
}

///|
fn named(records : Array[(Int32, Int32, String)]) -> String {
  font(replaced("name", name_table(records))).description().name
}

///|
test "the PostScript name is the first Windows or Macintosh name 6, as long as it says" {
  assert_eq(
    named([(0, 6, "Uni"), (3, 1, "Fam"), (3, 6, "Test-1"), (3, 4, "Zzz")]),
    "Test-1",
  )
  assert_eq(named([(1, 6, "Mac-2"), (3, 6, "Win")]), "Mac-2")
  assert_eq(named([(3, 6, "Test\u{141}x")]), "Testx")
  assert_eq(named([(3, 6, "/09:@AZ[`az{-")]), "09AZaz-")
  let long = String::make(70, 'n')
  assert_eq(named([(3, 6, long)]), String::make(63, 'n'))
  assert_eq(named([(1, 6, long)]), String::make(63, 'n'))
  let none = name_table([(3, 6, "Hidden")])
  put16(none, 2, 0)
  assert_eq(font(replaced("name", none)).description().name, "Font")
}

///|
test "a name that runs past its table, though not past the file, is no name" {
  let t = tables()
  let name = of(t, "name")
  name.truncate(18)
  put16(name, 6, 1)
  put16(name, 14, 20)
  name.append([b'A', b' ', b'b'])
  assert_eq(font(t).description().name, "Font")
}
