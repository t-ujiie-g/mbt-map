///|
/// Largest font file read.
const MAX_FONT_BYTES : Int32 = 64 * 1024 * 1024

///|
/// Most tables a file's directory lists, and most encodings its `cmap` does.
const MAX_RECORDS : Int32 = 512

///|
/// The sfnt version of a TrueType file (OpenType's 0x00010000).
const TRUETYPE : Int32 = 0x00010000

///|
/// Offsets in `head` of `checksumAdjustment` and `indexToLocFormat`, and in `hhea` of `numberOfHMetrics`.
const HEAD_CHECKSUM_ADJUSTMENT : Int32 = 8

///|
const HEAD_INDEX_TO_LOC_FORMAT : Int32 = 50

///|
const HHEA_METRICS : Int32 = 34

///|
/// A TrueType font: its file and where the tables used are; `cmap` is where the `cmap` subtable
/// read starts, in its format `cmap_format` (4 or 12).
pub struct Font {
  priv data : Data
  priv head : Span
  priv hhea : Span
  priv maxp : Span
  priv hmtx : Span
  priv loca : Span
  priv glyf : Span
  priv os2 : Span
  priv post : Span
  priv name : Span
  priv cvt : Span
  priv fpgm : Span
  priv prep : Span
  priv long_loca : Bool
  priv metrics : Int32
  priv cmap : Int32
  priv cmap_format : Int32
  units_per_em : Int32
  glyphs : Int32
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
let tag_true : Int32 = tag("true")

///|
let tag_otto : Int32 = tag("OTTO")

///|
let tag_ttcf : Int32 = tag("ttcf")

///|
let tag_woff : Int32 = tag("wOFF")

///|
let tag_woff2 : Int32 = tag("wOF2")

///|
/// OS/2 `fsType`: no embedding (the value of its low four bits), no subsetting, bitmaps only.
const RESTRICTED : Int32 = 2

///|
const NO_SUBSETTING : Int32 = 0x0100

///|
const BITMAP_ONLY : Int32 = 0x0200

///|
/// Reads a font file: a single TrueType font with `glyf` outlines whose license lets it be
/// embedded and subset. An error says what the file is instead.
pub fn Font::parse(bytes : Bytes) -> Result[Font, String] {
  guard bytes.length() >= 12 && bytes.length() <= MAX_FONT_BYTES else {
    return Err("not a font, or one over 64 MB")
  }
  let data : Data = { bytes, ok: true, }
  let kind = data.bits32(0)
  if kind == tag_otto {
    return Err("a font with CFF outlines: a TrueType font (glyf) is needed")
  }
  if kind == tag_ttcf {
    return Err("a font collection: a single TrueType font is needed")
  }
  if kind == tag_woff || kind == tag_woff2 {
    return Err("a WOFF file: the TrueType file is needed")
  }
  guard kind == TRUETYPE || kind == tag_true else {
    return Err("not a TrueType font")
  }
  let count = data.u16(4)
  guard count <= MAX_RECORDS else { return Err("malformed font") }
  let table = (name : String) => {
    let wanted = tag(name)
    for i in 0..<count {
      let record = 12 + 16 * i
      if data.bits32(record) == wanted {
        let start = data.u32(record + 8)
        let len = data.u32(record + 12)
        guard len <= bytes.length() - start else {
          data.ok = false
          return absent
        }
        return { start, len, }
      }
    }
    absent
  }
  if table("fvar").len >= 0 {
    return Err("a variable font: a static TrueType font is needed")
  }
  let head = table("head")
  let hhea = table("hhea")
  let maxp = table("maxp")
  let hmtx = table("hmtx")
  let loca = table("loca")
  let glyf = table("glyf")
  let cmap = table("cmap")
  let os2 = table("OS/2")
  let post = table("post")
  let name = table("name")
  let cvt = table("cvt ")
  let fpgm = table("fpgm")
  let prep = table("prep")
  guard glyf.len >= 0 && loca.len >= 0 else {
    return Err("a font without glyf outlines")
  }
  guard data.ok &&
    head.len >= 54 &&
    hhea.len >= HHEA_METRICS + 2 &&
    maxp.len >= 6 &&
    hmtx.len >= 4 &&
    cmap.len >= 4 else {
    return Err("malformed font")
  }
  if os2.len >= 10 {
    let permission = data.u16(os2.start + 8)
    guard (permission & 0xF) != RESTRICTED &&
      (permission & (NO_SUBSETTING | BITMAP_ONLY)) == 0 else {
      return Err("the font's license does not let it be embedded as a subset")
    }
  }
  let units_per_em = data.u16(head.start + 18)
  let format = data.u16(head.start + HEAD_INDEX_TO_LOC_FORMAT)
  let glyphs = data.u16(maxp.start + 4)
  let metrics = data.u16(hhea.start + HHEA_METRICS)
  let long_loca = format == 1
  guard data.ok &&
    units_per_em >= 16 &&
    units_per_em <= 16384 &&
    format <= 1 &&
    glyphs >= 1 &&
    metrics >= 1 &&
    metrics <= glyphs &&
    hmtx.len >= 2 * metrics + 2 * glyphs &&
    loca.len >= (glyphs + 1) * (if long_loca { 4 } else { 2 }) else {
    return Err("malformed font")
  }
  let (subtable, cmap_format) = unicode_cmap(data, cmap)
  guard data.ok && cmap_format != 0 else {
    return Err("a font without a Unicode character map")
  }
  Ok({
    data,
    head,
    hhea,
    maxp,
    hmtx,
    loca,
    glyf,
    os2,
    post,
    name,
    cvt,
    fpgm,
    prep,
    long_loca,
    metrics,
    cmap: subtable,
    cmap_format,
    units_per_em,
    glyphs,
  })
}

///|
/// The best Unicode subtable of `cmap`: where it is and its format, 0 without one. Full Unicode
/// (format 12) before the basic plane (format 4), Windows encodings before Unicode ones.
fn unicode_cmap(data : Data, cmap : Span) -> (Int32, Int32) {
  let count = data.u16(cmap.start + 2)
  guard count <= MAX_RECORDS else { return (0, 0) }
  let mut best = (0, 0)
  let mut rank = 0
  for i in 0..<count {
    let record = cmap.start + 4 + 8 * i
    let platform = data.u16(record)
    let encoding = data.u16(record + 2)
    let offset = data.u32(record + 4)
    guard data.ok && offset <= cmap.len - 4 else { continue }
    let at = cmap.start + offset
    let format = data.u16(at)
    let fits = (size : Int32) => size <= cmap.len - offset
    let r = if format == 12 &&
      ((platform == 3 && encoding == 10) || (platform == 0 && encoding >= 4)) &&
      fits(16) &&
      fits(16 + 12 * data.u32(at + 12)) {
      if platform == 3 {
        4
      } else {
        3
      }
    } else if format == 4 &&
      ((platform == 3 && encoding == 1) || platform == 0) &&
      fits(14) &&
      fits(16 + 4 * data.u16(at + 6)) {
      if platform == 3 {
        2
      } else {
        1
      }
    } else {
      0
    }
    if data.ok && r > rank {
      rank = r
      best = (at, format)
    }
  }
  best
}

///|
/// The glyph of the character `code`, 0 without one.
pub fn Font::glyph(self : Font, code : Int32) -> Int32 {
  let d = self.data
  let at = self.cmap
  let glyph = if self.cmap_format == 12 {
    // Groups of 12 bytes: first and last character, the first one's glyph.
    let mut low = 0
    let mut high = d.u32(at + 12) - 1
    let mut found = 0
    while low <= high {
      let mid = (low + high) / 2
      let group = at + 16 + 12 * mid
      if code < d.bits32(group) {
        high = mid - 1
      } else if code > d.bits32(group + 4) {
        low = mid + 1
      } else {
        found = d.bits32(group + 8) + (code - d.bits32(group))
        break
      }
    }
    found
  } else {
    guard code <= 0xFFFF else { return 0 }
    // Four arrays a segment: end codes, a pad, start codes, deltas, range offsets.
    let segments = d.u16(at + 6) / 2
    let ends = at + 14
    let mut low = 0
    let mut high = segments - 1
    while low < high {
      let mid = (low + high) / 2
      if d.u16(ends + 2 * mid) < code {
        low = mid + 1
      } else {
        high = mid
      }
    }
    let starts = ends + 2 * segments + 2
    let deltas = starts + 2 * segments
    let ranges = deltas + 2 * segments
    guard segments > 0 &&
      d.u16(ends + 2 * low) >= code &&
      d.u16(starts + 2 * low) <= code else {
      return 0
    }
    let range = d.u16(ranges + 2 * low)
    if range == 0 {
      (code + d.u16(deltas + 2 * low)) & 0xFFFF
    } else {
      let slot = ranges + 2 * low + range + 2 * (code - d.u16(starts + 2 * low))
      // A font may point past its table; such a character has no glyph.
      guard slot + 2 <= d.bytes.length() else { return 0 }
      let g = d.u16(slot)
      if g == 0 {
        0
      } else {
        (g + d.u16(deltas + 2 * low)) & 0xFFFF
      }
    }
  }
  if glyph > 0 && glyph < self.glyphs {
    glyph
  } else {
    0
  }
}

///|
/// The advance width of `glyph` (one of the font's) in font units.
pub fn Font::advance(self : Font, glyph : Int32) -> Int32 {
  guard glyph >= 0 && glyph < self.glyphs else { return 0 }
  self.data.u16(self.hmtx.start + 4 * glyph.min(self.metrics - 1))
}

///|
fn Font::left_bearing(self : Font, glyph : Int32) -> Int32 {
  let at = if glyph < self.metrics {
    4 * glyph + 2
  } else {
    4 * self.metrics + 2 * (glyph - self.metrics)
  }
  self.data.i16(self.hmtx.start + at)
}

///|
/// What a PDF's font descriptor says of the font, lengths in font units: `flags` as ISO 32000-1
/// table 123 has them.
pub struct Description {
  name : String
  flags : Int32
  bbox : (Int32, Int32, Int32, Int32)
  italic_angle : Double
  ascent : Int32
  descent : Int32
  cap_height : Int32
}

///|
/// Font descriptor flags (ISO 32000-1 table 123).
const FIXED_PITCH : Int32 = 1

///|
const SERIF : Int32 = 1 << 1

///|
const SYMBOLIC : Int32 = 1 << 2

///|
const ITALIC : Int32 = 1 << 6

///|
/// The font descriptor's facts of the font.
pub fn Font::description(self : Font) -> Description {
  let d = self.data
  let head = self.head.start
  let ascent = d.i16(self.hhea.start + 4)
  let mut flags = SYMBOLIC
  if (d.u16(head + 44) & 2) != 0 {
    flags = flags | ITALIC
  }
  let mut italic_angle = 0.0
  if self.post.len >= 16 {
    italic_angle = d.bits32(self.post.start + 4).to_double() / 65536.0
    if d.bits32(self.post.start + 12) != 0 {
      flags = flags | FIXED_PITCH
    }
  }
  let mut cap_height = ascent
  if self.os2.len >= 32 {
    // sFamilyClass: classes 1 to 7 are the serif ones.
    let family = d.u16(self.os2.start + 30) >> 8
    if family >= 1 && family <= 7 {
      flags = flags | SERIF
    }
    if self.os2.len >= 90 && d.u16(self.os2.start) >= 2 {
      cap_height = d.i16(self.os2.start + 88)
    }
  }
  {
    name: self.postscript_name(),
    flags,
    bbox: (
      d.i16(head + 36),
      d.i16(head + 38),
      d.i16(head + 40),
      d.i16(head + 42),
    ),
    italic_angle,
    ascent,
    descent: d.i16(self.hhea.start + 6),
    cap_height,
  }
}

///|
/// Longest name taken from a font (`MAX_FONT_NAME` of pdf/font.mbt).
const MAX_NAME : Int32 = 63

///|
/// The font's PostScript name (name 6 of its Windows or Macintosh names) reduced to letters,
/// digits and hyphens; "Font" without one.
fn Font::postscript_name(self : Font) -> String {
  let d = self.data
  let t = self.name
  let out = StringBuilder()
  if t.len >= 6 {
    let count = d.u16(t.start + 2).min(MAX_RECORDS)
    let strings = d.u16(t.start + 4)
    for i in 0..<count {
      let record = t.start + 6 + 12 * i
      guard record + 12 <= t.start + t.len else { break }
      let platform = d.u16(record)
      let len = d.u16(record + 8)
      let offset = strings + d.u16(record + 10)
      guard d.u16(record + 6) == 6 &&
        (platform == 3 || platform == 1) &&
        offset + len <= t.len else {
        continue
      }
      // Windows names are UTF-16BE, Macintosh ones a byte a character.
      let step = if platform == 3 { 2 } else { 1 }
      for j = 0; j + step <= len && j < MAX_NAME * step; j = j + step {
        let c = if step == 2 {
          d.u16(t.start + offset + j)
        } else {
          d.u8(t.start + offset + j)
        }
        if c == '-' ||
          (c >= '0' && c <= '9') ||
          (c >= 'A' && c <= 'Z') ||
          (c >= 'a' && c <= 'z') {
          out.write_char(c.unsafe_to_char())
        }
      }
      break
    }
  }
  let name = out.to_string()
  if name == "" || !d.ok {
    d.ok = true
    "Font"
  } else {
    name
  }
}
