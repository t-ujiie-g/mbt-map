///|
/// How an image's stream is stored: 8-bit RGB or gray samples compressed with zlib
/// (FlateDecode), or a JPEG file of three components (DCTDecode).
#derive(Eq)
pub(all) enum ImageKind {
  Rgb
  Gray
  Jpeg
}

///|
/// An image of a page: `length` bytes of stream, and `mask`, the gray image (by its place among
/// the images) giving its opacity, or -1.
pub(all) struct Image {
  width : Int32
  height : Int32
  kind : ImageKind
  length : Int64
  mask : Int32
}

///|
/// A file without its streams: `bytes`, and where each stream's bytes go in them (`splits`: the
/// page's content, then each image in order).
pub struct Frame {
  bytes : Bytes
  splits : Array[Int32]
}

///|
/// Most images in a page.
pub const MAX_IMAGES : Int32 = 4096

///|
/// Widest and highest image, in pixels.
pub const MAX_IMAGE_SIDE : Int32 = 1 << 20

///|
/// Longest stream and file, in bytes: an offset in the cross-reference table has ten digits.
pub const MAX_FILE_BYTES : Int64 = 9_999_999_999L

///|
/// Largest page side in millimeters: readers stop at 14,400 points (ISO 32000-1 annex C).
const MAX_PAGE_MM : Double = 5080.0

///|
/// Most UTF-16 code units of a title.
pub const MAX_TITLE : Int32 = 1000

///|
/// The objects before the images: catalog, page tree, page, content and information.
const FIRST_IMAGE_OBJECT : Int32 = 6

///|
priv struct Writer {
  out : Out
  offsets : Array[Int64]
  splits : Array[Int32]
  mut streamed : Int64
}

///|
fn Writer::object(self : Writer, number : Int32) -> Unit {
  self.offsets.push(self.out.buf.length().to_int64() + self.streamed)
  self.out.int(number.to_int64())
  self.out.text(" 0 obj\n")
}

///|
/// Ends a stream's dictionary with its length and leaves room for its `length` bytes.
fn Writer::stream(self : Writer, length : Int64) -> Unit {
  self.out.text("/Length ")
  self.out.int(length)
  self.out.text(" >>\nstream\n")
  self.splits.push(self.out.buf.length())
  self.streamed += length
  self.out.text("\nendstream\nendobj\n")
}

///|
/// `D:` and fourteen digits, then `Z`: a date in UTC as ISO 32000-1 7.9.4 writes it.
fn is_date(s : String) -> Bool {
  guard s.length() == 17 else { return false }
  for i, c in s {
    let ok = match i {
      0 => c == 'D'
      1 => c == ':'
      16 => c == 'Z'
      _ => c >= '0' && c <= '9'
    }
    guard ok else { return false }
  }
  true
}

///|
fn image_error(images : ArrayView[Image]) -> String? {
  guard images.length() <= MAX_IMAGES else { return Some("too many images") }
  for i, image in images {
    let sized = image.width >= 1 &&
      image.width <= MAX_IMAGE_SIDE &&
      image.height >= 1 &&
      image.height <= MAX_IMAGE_SIDE &&
      image.length >= 0L &&
      image.length <= MAX_FILE_BYTES
    let masked = image.mask == -1 ||
      (
        image.mask >= 0 &&
        image.mask < images.length() &&
        image.mask != i &&
        images[image.mask].kind == Gray &&
        images[image.mask].mask == -1
      )
    guard sized && masked else { return Some("image \{i}: invalid") }
  }
  None
}

///|
/// A one-page PDF 1.4 file around streams the caller has: a `width` x `height` mm page drawn by
/// `content` (`content_length` bytes, zlib if `deflated`) with `images`, a `title`, a creation
/// `date` (`D:`, fourteen digits, `Z`) and the `font` of its text. `Frame.splits` are in that order.
pub fn document(
  width : Double,
  height : Double,
  content : Content,
  content_length : Int64,
  deflated : Bool,
  images : ArrayView[Image],
  title~ : String = "",
  date~ : String = "",
  font? : EmbeddedFont,
) -> Result[Frame, String] {
  let side = (v : Double) => v == v && v >= 1.0 && v <= MAX_PAGE_MM
  guard side(width) && side(height) else { return Err("invalid page size") }
  guard content_length >= 0L && content_length <= MAX_FILE_BYTES else {
    return Err("invalid content length")
  }
  guard title.length() <= MAX_TITLE else { return Err("title too long") }
  guard date == "" || is_date(date) else { return Err("invalid date") }
  if image_error(images) is Some(message) {
    return Err(message)
  }
  guard font is Some(_) || !content.text else {
    return Err("text without a font")
  }
  if font is Some(f) && font_error(f) is Some(message) {
    return Err(message)
  }
  let first_font = FIRST_IMAGE_OBJECT + images.length()
  let out = Out::new()
  let w : Writer = { out, offsets: [], splits: [], streamed: 0L, }
  // Four bytes over 127 tell tools the file is binary (ISO 32000-1 7.5.2).
  out.text("%PDF-1.4\n%")
  for _ in 0..<4 {
    out.buf.push(b'\xE2')
  }
  out.text("\n")
  w.object(1)
  out.text("<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")
  w.object(2)
  out.text("<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n")
  w.object(3)
  out.text("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ")
  out.number(width * POINTS_PER_MM)
  out.number(height * POINTS_PER_MM)
  out.text(
    "] /Group << /S /Transparency /CS /DeviceRGB >> /Contents 4 0 R /Resources << ",
  )
  if images.length() > 0 {
    out.text("/XObject << ")
    for i in 0..<images.length() {
      out.text("/I")
      out.int(i.to_int64())
      out.text(" ")
      out.int((FIRST_IMAGE_OBJECT + i).to_int64())
      out.text(" 0 R ")
    }
    out.text(">> ")
  }
  if content.fill_alphas.length() + content.stroke_alphas.length() > 0 {
    out.text("/ExtGState << ")
    // `/F` states set the opacity of fills (`ca`), `/S` states that of strokes (`CA`).
    let states = (name : String, key : String, alphas : Array[Int32]) => {
      for alpha in alphas {
        out.text(name)
        out.int(alpha.to_int64())
        out.text(" << ")
        out.text(key)
        out.number(alpha.to_double() / 255.0)
        out.text(">> ")
      }
    }
    states("/F", "/ca ", content.fill_alphas)
    states("/S", "/CA ", content.stroke_alphas)
    out.text(">> ")
  }
  if font is Some(_) {
    out.text("/Font << /T0 ")
    out.int(first_font.to_int64())
    out.text(" 0 R >> ")
  }
  out.text(">> >>\nendobj\n")
  w.object(4)
  out.text(if deflated { "<< /Filter /FlateDecode " } else { "<< " })
  w.stream(content_length)
  w.object(5)
  out.text("<< /Producer (mbt-map) ")
  if title != "" {
    // UTF-16BE after its byte order mark, in hexadecimal.
    out.text("/Title <FEFF")
    for i in 0..<title.length() {
      out.hex16(title.code_unit_at(i).to_int())
    }
    out.text("> ")
  }
  if date != "" {
    out.text("/CreationDate (")
    out.text(date)
    out.text(") ")
  }
  out.text(">>\nendobj\n")
  for i, image in images {
    w.object(FIRST_IMAGE_OBJECT + i)
    out.text("<< /Type /XObject /Subtype /Image /Width ")
    out.int(image.width.to_int64())
    out.text(" /Height ")
    out.int(image.height.to_int64())
    out.text(
      match image.kind {
        Rgb =>
          " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode "
        Gray =>
          " /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode "
        Jpeg =>
          " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode "
      },
    )
    if image.mask >= 0 {
      out.text("/SMask ")
      out.int((FIRST_IMAGE_OBJECT + image.mask).to_int64())
      out.text(" 0 R ")
    }
    w.stream(image.length)
  }
  if font is Some(f) {
    w.font(f, first_font)
  }
  let table = out.buf.length().to_int64() + w.streamed
  guard table <= MAX_FILE_BYTES else { return Err("file too large") }
  let count = (w.offsets.length() + 1).to_int64()
  out.text("xref\n0 ")
  out.int(count)
  out.text("\n0000000000 65535 f \n")
  for offset in w.offsets {
    let mut place = 1_000_000_000L
    while place > 0L {
      out.buf.push((offset / place % 10L).to_int().to_byte() + b'0')
      place /= 10L
    }
    out.text(" 00000 n \n")
  }
  out.text("trailer\n<< /Size ")
  out.int(count)
  out.text(" /Root 1 0 R /Info 5 0 R >>\nstartxref\n")
  out.int(table)
  out.text("\n%%EOF\n")
  Ok({ bytes: Bytes::from_array(out.buf), splits: w.splits, })
}
