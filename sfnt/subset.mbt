// Ported from typst/subsetter 0.2.6 (https://github.com/typst/subsetter), its TrueType path
// (glyf, hmtx, head, maxp and the file's construction): MIT OR Apache-2.0, Copyright (c) the
// subsetter authors. See NOTICE. Unlike it, `name` is left out and `post` is cut to its header.

///|
/// Flags of a composite glyph's component (OpenType `glyf`).
const ARG_1_AND_2_ARE_WORDS : Int32 = 0x0001

///|
const WE_HAVE_A_SCALE : Int32 = 0x0008

///|
const MORE_COMPONENTS : Int32 = 0x0020

///|
const WE_HAVE_AN_X_AND_Y_SCALE : Int32 = 0x0040

///|
const WE_HAVE_A_TWO_BY_TWO : Int32 = 0x0080

///|
/// A font of some of another's glyphs: the file, and for each of its glyphs (0, 1, …) the glyph
/// of the font it came from, ascending.
pub struct Subset {
  bytes : Bytes
  glyphs : Array[Int32]
}

///|
/// Where `glyph`'s description is in the file and its length, None if `loca` points outside `glyf`.
fn Font::outline(self : Font, glyph : Int32) -> (Int32, Int32)? {
  let d = self.data
  let (from, to) = if self.long_loca {
    let at = self.loca.start + 4 * glyph
    (d.u32(at), d.u32(at + 4))
  } else {
    let at = self.loca.start + 2 * glyph
    (2 * d.u16(at), 2 * d.u16(at + 2))
  }
  guard d.ok && from <= to && to <= self.glyf.len else { return None }
  Some((self.glyf.start + from, to - from))
}

///|
/// Calls `each` with where each component's glyph id is in the composite glyph at `start`;
/// false if the description ends early.
fn Font::components(
  self : Font,
  start : Int32,
  len : Int32,
  each : (Int32) -> Unit,
) -> Bool {
  let d = self.data
  let mut at = start + 10
  while true {
    guard at + 4 <= start + len else { return false }
    let flags = d.u16(at)
    each(at + 2)
    at += if (flags & ARG_1_AND_2_ARE_WORDS) != 0 { 8 } else { 6 }
    at += if (flags & WE_HAVE_A_SCALE) != 0 {
      2
    } else if (flags & WE_HAVE_AN_X_AND_Y_SCALE) != 0 {
      4
    } else if (flags & WE_HAVE_A_TWO_BY_TWO) != 0 {
      8
    } else {
      0
    }
    if (flags & MORE_COMPONENTS) == 0 {
      break
    }
  }
  at <= start + len
}

///|
/// The font of `wanted` glyphs, the glyphs they are composed of and glyph 0, renumbered in the
/// order they have in this font. Glyph ids outside the font are left out.
pub fn Font::subset(
  self : Font,
  wanted : ArrayView[Int32],
) -> Result[Subset, String] {
  let d = self.data
  let malformed : Result[Subset, String] = Err("malformed font")
  // The closure: every glyph is taken once, so a glyph composed of itself ends.
  let taken = FixedArray::make(self.glyphs, false)
  taken[0] = true
  let pending : Array[Int32] = []
  for glyph in wanted {
    if glyph > 0 && glyph < self.glyphs && !taken[glyph] {
      taken[glyph] = true
      pending.push(glyph)
    }
  }
  while pending.pop() is Some(glyph) {
    guard self.outline(glyph) is Some((start, len)) else { return malformed }
    if len >= 10 && d.i16(start) < 0 {
      let whole = self.components(start, len, at => {
        let component = d.u16(at)
        if component < self.glyphs && !taken[component] {
          taken[component] = true
          pending.push(component)
        }
      })
      guard whole else { return malformed }
    }
  }
  let glyphs : Array[Int32] = []
  let renumbered = FixedArray::make(self.glyphs, -1)
  for glyph in 0..<self.glyphs {
    if taken[glyph] {
      renumbered[glyph] = glyphs.length()
      glyphs.push(glyph)
    }
  }
  // Short offsets count pairs of bytes, so they reach 2 * 65535. Outlines that do not overlap fit in
  // their file with the padding (`hmtx` holds more bytes than there are glyphs): a larger subset is
  // a `loca` pointing glyphs at the same bytes to blow it up.
  let mut size = 0
  for glyph in glyphs {
    guard self.outline(glyph) is Some((_, len)) &&
      len + len % 2 <= d.bytes.length() - size else {
      return malformed
    }
    size += len + len % 2
  }
  let long = size > 2 * 0xFFFF
  let glyf : Out = { buf: [], }
  let loca : Out = { buf: [], }
  let offset = () => {
    if long {
      loca.u32(glyf.buf.length())
    } else {
      loca.u16(glyf.buf.length() / 2)
    }
  }
  for glyph in glyphs {
    offset()
    guard self.outline(glyph) is Some((start, len)) else { return malformed }
    let from = glyf.buf.length()
    glyf.copy(d, start, len)
    if len >= 10 && d.i16(start) < 0 {
      let mut known = true
      let whole = self.components(start, len, at => {
        let component = d.u16(at)
        if component < self.glyphs && renumbered[component] >= 0 {
          let to = from + (at - start)
          glyf.buf[to] = (renumbered[component] >> 8).to_byte()
          glyf.buf[to + 1] = renumbered[component].to_byte()
        } else {
          known = false
        }
      })
      guard whole && known else { return malformed }
    }
    if !long {
      glyf.align(2)
    }
  }
  offset()

  // Advances after the last one that differs are left out, as the format allows.
  let mut metrics = glyphs.length()
  let last = self.advance(glyphs[metrics - 1])
  while metrics > 1 && self.advance(glyphs[metrics - 2]) == last {
    metrics -= 1
  }
  let hmtx : Out = { buf: [], }
  for i, glyph in glyphs {
    if i < metrics {
      hmtx.u16(self.advance(glyph))
    }
    hmtx.u16(self.left_bearing(glyph))
  }
  let hhea : Out = { buf: [], }
  hhea.copy(d, self.hhea.start, HHEA_METRICS)
  hhea.u16(metrics)
  hhea.copy(
    d,
    self.hhea.start + HHEA_METRICS + 2,
    self.hhea.len - HHEA_METRICS - 2,
  )
  let maxp : Out = { buf: [], }
  maxp.u32(0x00010000)
  maxp.u16(glyphs.length())
  maxp.copy(d, self.maxp.start + 6, self.maxp.len - 6)
  // The file's checksum adjustment is written once the file is whole.
  let head : Out = { buf: [], }
  head.copy(d, self.head.start, self.head.len)
  for i in HEAD_CHECKSUM_ADJUSTMENT..<(HEAD_CHECKSUM_ADJUSTMENT + 4) {
    head.buf[i] = b'\x00'
  }
  head.buf[HEAD_INDEX_TO_LOC_FORMAT] = b'\x00'
  head.buf[HEAD_INDEX_TO_LOC_FORMAT + 1] = if long { b'\x01' } else { b'\x00' }

  let tables : Array[(String, Array[Byte])] = []
  let copied = (name : String, span : Span) => {
    if span.len >= 0 {
      let out : Out = { buf: [], }
      out.copy(d, span.start, span.len)
      tables.push((name, out.buf))
    }
  }
  copied("cvt ", self.cvt)
  copied("fpgm", self.fpgm)
  tables.push(("glyf", glyf.buf))
  tables.push(("head", head.buf))
  tables.push(("hhea", hhea.buf))
  tables.push(("hmtx", hmtx.buf))
  tables.push(("loca", loca.buf))
  tables.push(("maxp", maxp.buf))
  if self.post.len >= 32 {
    // Version 3: no glyph names, which a PDF does not use.
    let post : Out = { buf: [], }
    post.u32(0x00030000)
    post.copy(d, self.post.start + 4, 28)
    tables.push(("post", post.buf))
  }
  copied("prep", self.prep)
  guard d.ok else {
    d.ok = true
    return malformed
  }
  Ok({ bytes: construct(tables), glyphs, })
}

///|
/// What the words of a whole font file add up to (OpenType `head`).
let file_sum : Int32 = 0xB1B0AFBAU.reinterpret_as_int()

///|
/// The font file of `tables`, which are in the order of their tags and include `head`.
fn construct(tables : Array[(String, Array[Byte])]) -> Bytes {
  let out : Out = { buf: [], }
  let count = tables.length()
  let mut selector = 0
  while 2 << selector <= count {
    selector += 1
  }
  out.u32(TRUETYPE)
  out.u16(count)
  out.u16(16 << selector)
  out.u16(selector)
  out.u16(count * 16 - (16 << selector))
  let mut offset = 12 + 16 * count
  let mut adjustment = 0
  for table in tables {
    let (name, bytes) = table
    if name == "head" {
      adjustment = offset + HEAD_CHECKSUM_ADJUSTMENT
    }
    out.u32(tag(name))
    out.u32(checksum(bytes))
    out.u32(offset)
    out.u32(bytes.length())
    offset += bytes.length() + (4 - bytes.length() % 4) % 4
  }
  for table in tables {
    out.buf.append(table.1)
    out.align(4)
  }
  let rest = file_sum - checksum(out.buf)
  for i in 0..<4 {
    out.buf[adjustment + i] = (rest >> (24 - 8 * i)).to_byte()
  }
  Bytes::from_array(out.buf)
}
