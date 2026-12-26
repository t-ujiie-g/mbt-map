///|
/// A TrueType font file for the page's text (`OP_TEXT`) holding glyphs 0 to `widths.length() - 1`:
/// lengths in thousandths of its size, `flags` as ISO 32000-1 table 123, `unicode` each glyph's
/// character (0: none), its stream `length` bytes of zlib (`raw_length` before compression).
pub(all) struct EmbeddedFont {
  name : String
  flags : Int32
  bbox : (Int32, Int32, Int32, Int32)
  italic_angle : Double
  ascent : Int32
  descent : Int32
  cap_height : Int32
  widths : Array[Int32]
  unicode : Array[Int32]
  length : Int64
  raw_length : Int64
}

///|
/// Longest font name, and the largest magnitude of a font's metric.
const MAX_FONT_NAME : Int32 = 63

///|
const MAX_METRIC : Int32 = 100_000

///|
/// Characters of one `beginbfchar` block (ISO 32000-1 9.10.3 through Adobe's CMap rules).
const CMAP_BLOCK : Int32 = 100

///|
fn font_error(font : EmbeddedFont) -> String? {
  let metric = (v : Int32) => v >= -MAX_METRIC && v <= MAX_METRIC
  let mut named = font.name.length() >= 1 && font.name.length() <= MAX_FONT_NAME
  for c in font.name {
    named = named &&
      (c == '-' || c is ('0'..<='9') || c is ('A'..<='Z') || c is ('a'..<='z'))
  }
  let mut sized = font.widths.length() >= 1 &&
    font.widths.length() <= MAX_GLYPH_ID &&
    font.unicode.length() == font.widths.length()
  for w in font.widths {
    sized = sized && w >= 0 && w <= MAX_METRIC
  }
  for u in font.unicode {
    sized = sized && u >= 0 && u <= 0x10FFFF && !(u is (0xD800..<=0xDFFF))
  }
  let (x0, y0, x1, y1) = font.bbox
  guard named &&
    sized &&
    metric(x0) &&
    metric(y0) &&
    metric(x1) &&
    metric(y1) &&
    metric(font.ascent) &&
    metric(font.descent) &&
    metric(font.cap_height) &&
    usable(font.italic_angle) &&
    font.flags >= 0 &&
    font.length >= 0L &&
    font.length <= MAX_FILE_BYTES &&
    font.raw_length >= 0L &&
    font.raw_length <= MAX_FILE_BYTES else {
    return Some("invalid font")
  }
  None
}

///|
/// Six letters before a subset's name (ISO 32000-1 9.6.4), the same for the same glyphs.
fn subset_tag(font : EmbeddedFont) -> String {
  let mut h = font.widths.length()
  for i, u in font.unicode {
    h = h * 31 + u + font.widths[i] * 7
  }
  let s = StringBuilder()
  let mut rest = h.reinterpret_as_uint()
  for _ in 0..<6 {
    s.write_char(
      ('A'.to_int() + (rest % 26U).reinterpret_as_int()).unsafe_to_char(),
    )
    rest = rest / 26U
  }
  s.to_string()
}

///|
fn Out::hex16(self : Out, v : Int32) -> Unit {
  self.buf.push(hex((v >> 12) & 15))
  self.buf.push(hex((v >> 8) & 15))
  self.buf.push(hex((v >> 4) & 15))
  self.buf.push(hex(v & 15))
}

///|
/// The CMap giving each glyph's character, for copying and searching the text.
fn to_unicode(font : EmbeddedFont) -> Out {
  let out = Out::new()
  out.text(
    "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n",
  )
  let mapped : Array[Int32] = []
  for glyph, u in font.unicode {
    if u != 0 {
      mapped.push(glyph)
    }
  }
  for i, glyph in mapped {
    if i % CMAP_BLOCK == 0 {
      out.int((mapped.length() - i).min(CMAP_BLOCK).to_int64())
      out.text(" beginbfchar\n")
    }
    out.text("<")
    out.hex16(glyph)
    out.text("> <")
    let u = font.unicode[glyph]
    if u >= 0x10000 {
      out.hex16(0xD800 + ((u - 0x10000) >> 10))
      out.hex16(0xDC00 + ((u - 0x10000) & 0x3FF))
    } else {
      out.hex16(u)
    }
    out.text(">\n")
    if i % CMAP_BLOCK == CMAP_BLOCK - 1 || i == mapped.length() - 1 {
      out.text("endbfchar\n")
    }
  }
  out.text("endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n")
  out
}

///|
/// The five objects of `font` from object `first`: the composite font the page names, its
/// CIDFont, descriptor and character map, and the font file, whose stream the caller has.
fn Writer::font(self : Writer, font : EmbeddedFont, first : Int32) -> Unit {
  let out = self.out
  let name = () => {
    out.text("/")
    out.text(subset_tag(font))
    out.text("+")
    out.text(font.name)
  }
  let reference = (offset : Int32) => {
    out.int((first + offset).to_int64())
    out.text(" 0 R ")
  }
  self.object(first)
  out.text("<< /Type /Font /Subtype /Type0 /BaseFont ")
  name()
  out.text(" /Encoding /Identity-H /DescendantFonts [")
  reference(1)
  out.text("] /ToUnicode ")
  reference(3)
  out.text(">>\nendobj\n")
  self.object(first + 1)
  out.text("<< /Type /Font /Subtype /CIDFontType2 /BaseFont ")
  name()
  out.text(
    " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor ",
  )
  reference(2)
  out.text("/CIDToGIDMap /Identity /W [0 [")
  for w in font.widths {
    out.int(w.to_int64())
    out.text(" ")
  }
  out.text("]] >>\nendobj\n")
  self.object(first + 2)
  out.text("<< /Type /FontDescriptor /FontName ")
  name()
  out.text(" /Flags ")
  out.int(font.flags.to_int64())
  out.text(" /FontBBox [")
  let (x0, y0, x1, y1) = font.bbox
  for v in [x0, y0, x1, y1] {
    out.int(v.to_int64())
    out.text(" ")
  }
  out.text("] /ItalicAngle ")
  out.number(font.italic_angle)
  out.text("/Ascent ")
  out.int(font.ascent.to_int64())
  out.text(" /Descent ")
  out.int(font.descent.to_int64())
  out.text(" /CapHeight ")
  out.int(font.cap_height.to_int64())
  // The stem's width is not in a TrueType font; readers use it only to stand in for a missing one.
  out.text(" /StemV 80 /FontFile2 ")
  reference(4)
  out.text(">>\nendobj\n")
  self.object(first + 3)
  let cmap = to_unicode(font)
  out.text("<< /Length ")
  out.int(cmap.buf.length().to_int64())
  out.text(" >>\nstream\n")
  out.buf.append(cmap.buf)
  out.text("endstream\nendobj\n")
  self.object(first + 4)
  out.text("<< /Filter /FlateDecode /Length1 ")
  out.int(font.raw_length)
  out.text(" ")
  self.stream(font.length)
}
