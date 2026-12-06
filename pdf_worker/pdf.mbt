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
/// Writes the content stream of the input's display list (the page's height in millimeters, then
/// the operations: docs/dev/FORMATS.md "Print display list") for a page of `images` images;
/// returns its length, or minus an error's length.
#export_name("content")
pub fn content(images : Int32) -> Int32 {
  drawn.val = None
  let input = @wasmio.input_f64s()
  guard input.length() >= 1 else { return @wasmio.fail_with("no page") }
  match @pdf.content(input[1:], input[0], images) {
    Ok(c) => {
      drawn.val = Some(c)
      @wasmio.write_bytes(c.bytes)
    }
    Err(message) => @wasmio.fail_with(message)
  }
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
/// Writes the file around the last content's stream and the images' (the input's numbers:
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
  let date = n.text(32)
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
