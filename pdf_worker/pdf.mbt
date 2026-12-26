///|
/// Makes room for `len` input bytes and returns where JS should write them,
/// or -1 if `len` is too large.
#export_name("prepare_input")
pub fn prepare_input(len : Int32) -> Int32 {
  @wasmio.prepare_input(len, @wasmio.MAX_INPUT_BYTES)
}

///|
/// Where the last call's output starts.
#export_name("output_addr")
pub fn output_addr() -> Int32 {
  @wasmio.output_addr()
}

///|
/// The content `content` wrote last, which `document` is about.
let drawn : Ref[@pdf.Content?] = Ref(None)

///|
/// Writes `values` as i32s; the bytes written, or -2 without memory.
fn write_i32s(values : ArrayView[Int32]) -> Int32 {
  let n = @wasmio.write_i32s(values)
  if n < 0 {
    n
  } else {
    4 * n
  }
}

///|
/// The page's font and the character each of its glyphs was asked for (0: none), from `font` on.
priv struct Loaded {
  font : @sfnt.Font
  codes : FixedArray[Int32]
}

///|
let loaded : Ref[Loaded?] = Ref(None)

///|
/// Most UTF-16 units of a date read (a valid one, as `@pdf` checks it, has 17).
const MAX_DATE : Int32 = 32

///|
/// The font's glyphs the last content used, as a font of their own.
let embedded : Ref[@sfnt.Subset?] = Ref(None)

///|
/// Takes the input, a TrueType font file, as the page's font. Writes four i32s (its units per
/// em, ascent, descent and capital height) and returns their bytes, or minus an error's length.
#export_name("font")
pub fn font() -> Int32 {
  loaded.val = None
  embedded.val = None
  drawn.val = None
  match @sfnt.Font::parse(@wasmio.input_bytes()) {
    Ok(font) => {
      loaded.val = Some({ font, codes: FixedArray::make(font.glyphs, 0), })
      let d = font.description()
      write_i32s([font.units_per_em, d.ascent, d.descent, d.cap_height])
    }
    Err(message) => @wasmio.fail_with(message)
  }
}

///|
/// Forgets the page's font.
#export_name("no_font")
pub fn no_font() -> Unit {
  loaded.val = None
  embedded.val = None
  drawn.val = None
}

///|
/// Looks the input's text (UTF-16 code units as f64s) up in the page's font: writes two i32s a
/// character, its glyph and advance in font units, glyph 0 for a character the font lacks or
/// that needs shaping. Returns the bytes written, or minus an error's length.
#export_name("measure")
pub fn measure() -> Int32 {
  guard loaded.val is Some({ font, codes, }) else {
    return @wasmio.fail_with("no font")
  }
  let units = @wasmio.input_f64s()
  let out : Array[Int32] = []
  let mut i = 0
  while i < units.length() {
    let mut code = units[i].to_int() & 0xFFFF
    i += 1
    if code is (0xD800..<=0xDBFF) && i < units.length() {
      let low = units[i].to_int() & 0xFFFF
      if low is (0xDC00..<=0xDFFF) {
        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
        i += 1
      }
    }
    let glyph = if @sfnt.needs_shaping(code) || code is (0xD800..<=0xDFFF) {
      0
    } else {
      font.glyph(code)
    }
    if glyph != 0 && codes[glyph] == 0 {
      codes[glyph] = code
    }
    out.push(glyph)
    out.push(font.advance(glyph))
  }
  write_i32s(out)
}

///|
/// Writes the content stream of the input's display list (the page's height in millimeters, then
/// the operations: docs/dev/FORMATS.md "Print display list") for a page of `images` images;
/// its text is in the glyphs of the page's font. Returns its length, or minus an error's length.
#export_name("content")
pub fn content(images : Int32) -> Int32 {
  drawn.val = None
  embedded.val = None
  let input = @wasmio.input_f64s()
  guard input.length() >= 1 else { return @wasmio.fail_with("no page") }
  let ops = input[1:]
  let used = @pdf.text_glyphs(ops)
  let mut places : FixedArray[Int32] = []
  if used.length() > 0 {
    guard loaded.val is Some({ font, .. }) else {
      return @wasmio.fail_with("text without a font")
    }
    match font.subset(used) {
      Ok(subset) => {
        places = FixedArray::make(font.glyphs, -1)
        for place, glyph in subset.glyphs {
          places[glyph] = place
        }
        embedded.val = Some(subset)
      }
      Err(message) => return @wasmio.fail_with(message)
    }
  }
  let glyph = (g : Int32) => if g < places.length() { places[g] } else { -1 }
  match @pdf.content(ops, input[0], images, glyph~) {
    Ok(c) => {
      drawn.val = Some(c)
      @wasmio.write_bytes(c.bytes)
    }
    Err(message) => @wasmio.fail_with(message)
  }
}

///|
/// Writes the font file of the last content's text and returns its length, 0 for a content
/// without text.
#export_name("font_file")
pub fn font_file() -> Int32 {
  match embedded.val {
    Some(subset) => @wasmio.write_bytes(subset.bytes)
    None => 0
  }
}

///|
/// What `document` says of the embedded font, whose compressed file is `length` bytes.
fn embedded_font(length : Int64) -> @pdf.EmbeddedFont? {
  guard loaded.val is Some({ font, codes, }) && embedded.val is Some(subset) else {
    return None
  }
  let d = font.description()
  let em = font.units_per_em
  let scaled = (v : Int32) => {
    (v.to_double() * 1000.0 / em.to_double()).round().to_int()
  }
  Some({
    name: d.name,
    flags: d.flags,
    bbox: (
      scaled(d.bbox.0),
      scaled(d.bbox.1),
      scaled(d.bbox.2),
      scaled(d.bbox.3),
    ),
    italic_angle: d.italic_angle,
    ascent: scaled(d.ascent),
    descent: scaled(d.descent),
    cap_height: scaled(d.cap_height),
    widths: subset.glyphs.map(g => scaled(font.advance(g))),
    unicode: subset.glyphs.map(g => codes[g]),
    length,
    raw_length: subset.bytes.length().to_int64(),
  })
}

///|
/// The numbers of a document read one after another; `ok` turns false past the end or at a
/// number that is not what was asked for.
priv struct Numbers {
  values : FixedArray[Double]
  mut at : Int32
  mut ok : Bool
}

///|
fn Numbers::next(self : Numbers) -> Double {
  guard self.ok && self.at < self.values.length() else {
    self.ok = false
    return 0.0
  }
  self.at += 1
  self.values[self.at - 1]
}

///|
/// A whole number from `min` to `max`.
fn Numbers::int(self : Numbers, min : Int64, max : Int64) -> Int64 {
  let v = self.next()
  guard v == v.floor() && v >= min.to_double() && v <= max.to_double() else {
    self.ok = false
    return min
  }
  v.to_int64()
}

///|
/// A count up to `max`, then as many UTF-16 code units.
fn Numbers::text(self : Numbers, max : Int32) -> String {
  let n = self.int(0L, max.to_int64()).to_int()
  let s = StringBuilder()
  for _ in 0..<n {
    s.write_char(self.int(0L, 0xFFFFL).to_int().unsafe_to_char())
  }
  s.to_string()
}

///|
/// Writes the file around the last content's stream, the images' and the font's (the input's numbers:
/// docs/dev/FORMATS.md "Print document"): a count of streams, where each goes, then the file's
/// bytes. Returns the length written, or minus an error's length.
#export_name("document")
pub fn document() -> Int32 {
  guard drawn.val is Some(page) else { return @wasmio.fail_with("no content") }
  let n : Numbers = { values: @wasmio.input_f64s(), at: 0, ok: true, }
  let width = n.next()
  let height = n.next()
  let content_length = n.int(0L, @pdf.MAX_FILE_BYTES)
  let deflated = n.int(0L, 1L) == 1L
  let count = n.int(0L, @pdf.MAX_IMAGES.to_int64()).to_int()
  let images : Array[@pdf.Image] = []
  for _ in 0..<count {
    let side = @pdf.MAX_IMAGE_SIDE.to_int64()
    let width = n.int(1L, side).to_int()
    let height = n.int(1L, side).to_int()
    let kind : @pdf.ImageKind = match n.int(0L, 2L) {
      0L => Rgb
      1L => Gray
      _ => Jpeg
    }
    let length = n.int(0L, @pdf.MAX_FILE_BYTES)
    let mask = n.int(-1L, @pdf.MAX_IMAGES.to_int64()).to_int()
    images.push({ width, height, kind, length, mask, })
  }
  let title = n.text(@pdf.MAX_TITLE)
  let date = n.text(MAX_DATE)
  let font_length = n.int(-1L, @pdf.MAX_FILE_BYTES)
  let font = embedded_font(font_length)
  guard (font_length >= 0L) == (font is Some(_)) else {
    return @wasmio.fail_with("invalid document")
  }
  guard n.ok && n.at == n.values.length() else {
    return @wasmio.fail_with("invalid document")
  }
  match
    @pdf.document(
      width,
      height,
      page,
      content_length,
      deflated,
      images,
      title~,
      date~,
      font?,
    ) {
    Ok(frame) => {
      let head : Array[Byte] = []
      for v in [frame.splits.length(), ..frame.splits] {
        for shift in [0, 8, 16, 24] {
          head.push((v >> shift).to_byte())
        }
      }
      @wasmio.write_bytes(Bytes::from_array(head) + frame.bytes)
    }
    Err(message) => @wasmio.fail_with(message)
  }
}
