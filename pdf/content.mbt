///|
/// The operations of a display list (docs/dev/FORMATS.md "Print display list"): each is its code
/// followed by its numbers.
pub const OP_MOVE : Int32 = 1

///|
pub const OP_LINE : Int32 = 2

///|
pub const OP_CURVE : Int32 = 3

///|
pub const OP_CLOSE : Int32 = 4

///|
pub const OP_RECT : Int32 = 5

///|
pub const OP_FILL : Int32 = 6

///|
pub const OP_STROKE : Int32 = 7

///|
pub const OP_IMAGE : Int32 = 8

///|
pub const OP_SAVE : Int32 = 9

///|
pub const OP_RESTORE : Int32 = 10

///|
pub const OP_CLIP : Int32 = 11

///|
/// Glyphs of the page's font: a size, where the first one starts on its baseline, a color, an
/// opacity, a count, then as many glyph ids.
pub const OP_TEXT : Int32 = 12

///|
/// A matrix (a, b, c, d, e, f) from the units of what follows, up to the `OP_RESTORE` of the
/// innermost save, to the current ones: lengths are then written as they come.
pub const OP_TRANSFORM : Int32 = 13

///|
/// The dashes of strokes from here: a phase, a count (0: solid), then as many lengths.
pub const OP_DASH : Int32 = 14

///|
/// The miter limit of strokes from here (PDF's `M`, at least 1).
pub const OP_MITER : Int32 = 15

///|
/// The line caps (PDF's `J`) and joins (`j`) of `OP_STROKE`, and the fill rules of `OP_FILL` and `OP_CLIP`.
pub const CAP_BUTT : Int32 = 0

///|
pub const CAP_ROUND : Int32 = 1

///|
pub const CAP_SQUARE : Int32 = 2

///|
pub const JOIN_MITER : Int32 = 0

///|
pub const JOIN_ROUND : Int32 = 1

///|
pub const JOIN_BEVEL : Int32 = 2

///|
pub const RULE_NONZERO : Int32 = 0

///|
pub const RULE_EVEN_ODD : Int32 = 1

///|
/// The largest glyph id: a font has at most 65,536 glyphs.
const MAX_GLYPH_ID : Int32 = 0xFFFF

///|
/// Most lengths of one `OP_DASH`.
pub const MAX_DASHES : Int32 = 64

///|
/// Most glyphs of one `OP_TEXT`.
pub const MAX_TEXT_GLYPHS : Int32 = 4096

///|
/// Deepest nesting of `OP_SAVE`: readers stop at 28 (ISO 32000-1 annex C), the page's own `q` included.
pub const MAX_SAVES : Int32 = 24

///|
/// PDF points (1/72 inch) per millimeter.
const POINTS_PER_MM : Double = 72.0 / 25.4

///|
/// A page's content stream, not compressed, the opacities (0 to 255) its fills and strokes
/// use, which `document` declares, and whether it has `text`, which needs a font.
pub struct Content {
  bytes : Bytes
  fill_alphas : Array[Int32]
  stroke_alphas : Array[Int32]
  text : Bool
}

///|
/// The operation whose code is `v`, or 0 when no operation has that code.
fn op_code(v : Double) -> Int32 {
  if v >= OP_MOVE.to_double() && v <= OP_MITER.to_double() && v == v.floor() {
    v.to_int()
  } else {
    0
  }
}

///|
/// How many numbers follow each operation's code (`OP_DASH` and `OP_TEXT` have more after them).
fn arity(op : Int32) -> Int32 {
  match op {
    OP_MOVE | OP_LINE => 2
    OP_CURVE => 6
    OP_RECT => 4
    OP_FILL | OP_IMAGE => 5
    OP_STROKE => 7
    OP_CLIP | OP_MITER => 1
    OP_TEXT => 8
    OP_TRANSFORM => 6
    OP_DASH => 2
    _ => 0
  }
}

///|
priv struct Painter {
  out : Out
  fill_alphas : Array[Int32]
  stroke_alphas : Array[Int32]
  mut fill_alpha : Int32
  mut stroke_alpha : Int32
}

///|
/// Sets the opacity of fills (and images) to `alpha` of 255 unless it is the one in force.
fn Painter::fill_opacity(self : Painter, alpha : Int32) -> Unit {
  if alpha != self.fill_alpha {
    if !self.fill_alphas.contains(alpha) {
      self.fill_alphas.push(alpha)
    }
    self.out.text("/F")
    self.out.int(alpha.to_int64())
    self.out.text(" gs\n")
    self.fill_alpha = alpha
  }
}

///|
fn Painter::stroke_opacity(self : Painter, alpha : Int32) -> Unit {
  if alpha != self.stroke_alpha {
    if !self.stroke_alphas.contains(alpha) {
      self.stroke_alphas.push(alpha)
    }
    self.out.text("/S")
    self.out.int(alpha.to_int64())
    self.out.text(" gs\n")
    self.stroke_alpha = alpha
  }
}

///|
fn rule(v : Double) -> Bool {
  v == RULE_NONZERO.to_double() || v == RULE_EVEN_ODD.to_double()
}

///|
fn unit(v : Double) -> Bool {
  v >= 0.0 && v <= 1.0
}

///|
/// The content stream of the display list `ops` (docs/dev/FORMATS.md "Print display list") for a
/// page `page_height` mm high with `images` images. `glyph` gives the id a glyph of a text is
/// written with (-1: not in the font). An error names the wrong operation by its place in `ops`.
pub fn content(
  ops : ArrayView[Double],
  page_height : Double,
  images : Int32,
  glyph~ : (Int32) -> Int32 = g => g,
) -> Result[Content, String] {
  guard usable(page_height) && page_height > 0.0 else {
    return Err("invalid page height")
  }
  let out = Out::new()
  let p : Painter = {
    out,
    fill_alphas: [],
    stroke_alphas: [],
    fill_alpha: 255,
    stroke_alpha: 255,
  }
  // From the top-left corner, y down. Lengths are written in points, each rounded by itself: a
  // rounded scale in this matrix would make a page-wide image a hair wider than its page.
  out.text("1 0 0 -1 0 ")
  out.number(page_height * POINTS_PER_MM)
  out.text("cm\n")
  // Points per unit of the lengths in force: 1 once a transform set the units.
  let mut scale = POINTS_PER_MM
  let scales : Array[Double] = []
  let length = (v : Double) => out.number(v * scale)
  let mut i = 0
  let mut saves = 0
  let mut has_point = false
  let mut has_path = false
  let mut text = false
  while i < ops.length() {
    let op = op_code(ops[i])
    let n = arity(op)
    guard op != 0 && i + n < ops.length() else {
      return Err("operation \{i}: unknown or cut short")
    }
    let a = ops[i + 1:i + 1 + n]
    for v in a {
      guard usable(v) else { return Err("operation \{i}: invalid number") }
    }
    let wrong = () => Err("operation \{i}: invalid")
    match op {
      OP_MOVE => {
        length(a[0])
        length(a[1])
        out.text("m\n")
        has_point = true
        has_path = true
      }
      OP_LINE | OP_CURVE => {
        guard has_point else { return wrong() }
        for v in a {
          length(v)
        }
        out.text(if op == OP_LINE { "l\n" } else { "c\n" })
      }
      OP_CLOSE => {
        guard has_point else { return wrong() }
        out.text("h\n")
      }
      OP_RECT => {
        for v in a {
          length(v)
        }
        out.text("re\n")
        has_point = true
        has_path = true
      }
      OP_FILL => {
        guard has_path &&
          unit(a[0]) &&
          unit(a[1]) &&
          unit(a[2]) &&
          unit(a[3]) &&
          rule(a[4]) else {
          return wrong()
        }
        p.fill_opacity((a[3] * 255.0).round().to_int())
        out.number(a[0])
        out.number(a[1])
        out.number(a[2])
        out.text(
          if a[4] == RULE_NONZERO.to_double() {
            "rg\nf\n"
          } else {
            "rg\nf*\n"
          },
        )
        has_point = false
        has_path = false
      }
      OP_STROKE => {
        guard has_path &&
          unit(a[0]) &&
          unit(a[1]) &&
          unit(a[2]) &&
          unit(a[3]) &&
          a[4] >= 0.0 &&
          (
            a[5] == CAP_BUTT.to_double() ||
            a[5] == CAP_ROUND.to_double() ||
            a[5] == CAP_SQUARE.to_double()
          ) &&
          (
            a[6] == JOIN_MITER.to_double() ||
            a[6] == JOIN_ROUND.to_double() ||
            a[6] == JOIN_BEVEL.to_double()
          ) else {
          return wrong()
        }
        p.stroke_opacity((a[3] * 255.0).round().to_int())
        out.number(a[0])
        out.number(a[1])
        out.number(a[2])
        out.text("RG\n")
        length(a[4])
        out.text("w\n")
        out.number(a[5])
        out.text("J\n")
        out.number(a[6])
        out.text("j\nS\n")
        has_point = false
        has_path = false
      }
      OP_IMAGE => {
        guard !has_path &&
          a[0] >= 0.0 &&
          a[0] < images.to_double() &&
          a[0] == a[0].floor() &&
          a[3] > 0.0 &&
          a[4] > 0.0 else {
          return wrong()
        }
        p.fill_opacity(255)
        // An image fills the unit square with its top at y = 1.
        out.text("q\n")
        length(a[3])
        out.text("0 0 ")
        length(-a[4])
        length(a[1])
        length(a[2] + a[4])
        out.text("cm\n/I")
        out.int(a[0].to_int64())
        out.text(" Do\nQ\n")
      }
      OP_SAVE => {
        guard !has_path && saves < MAX_SAVES else { return wrong() }
        saves += 1
        scales.push(scale)
        out.text("q\n")
      }
      OP_RESTORE => {
        guard !has_path && saves > 0 else { return wrong() }
        saves -= 1
        scale = scales.unsafe_pop()
        out.text("Q\n")
        // What `Q` brings back is not tracked: the next paint sets its opacity again.
        p.fill_alpha = -1
        p.stroke_alpha = -1
      }
      OP_CLIP => {
        guard has_path && rule(a[0]) else { return wrong() }
        out.text(
          if a[0] == RULE_NONZERO.to_double() {
            "W\nn\n"
          } else {
            "W*\nn\n"
          },
        )
        has_point = false
        has_path = false
      }
      OP_TRANSFORM => {
        guard !has_path && saves > 0 && a[0] * a[3] - a[1] * a[2] != 0.0 else {
          return wrong()
        }
        for v in a {
          length(v)
        }
        out.text("cm\n")
        scale = 1.0
      }
      OP_DASH => {
        let count = a[1]
        guard !has_path &&
          a[0] >= 0.0 &&
          count >= 0.0 &&
          count <= MAX_DASHES.to_double() &&
          count == count.floor() &&
          i + n + count.to_int() < ops.length() else {
          return wrong()
        }
        let dashes = ops[i + 1 + n:i + 1 + n + count.to_int()]
        let mut total = 0.0
        for v in dashes {
          guard usable(v) && v >= 0.0 else { return wrong() }
          total += v
        }
        // PDF has no dash pattern of zero length.
        guard count == 0.0 || total > 0.0 else { return wrong() }
        out.text("[")
        for v in dashes {
          length(v)
        }
        out.text("] ")
        length(a[0])
        out.text("d\n")
        i += count.to_int()
      }
      OP_MITER => {
        guard !has_path && a[0] >= 1.0 else { return wrong() }
        out.number(a[0])
        out.text("M\n")
      }
      OP_TEXT => {
        let count = a[7]
        guard !has_path &&
          a[0] > 0.0 &&
          unit(a[3]) &&
          unit(a[4]) &&
          unit(a[5]) &&
          unit(a[6]) &&
          count >= 1.0 &&
          count <= MAX_TEXT_GLYPHS.to_double() &&
          count == count.floor() &&
          i + n + count.to_int() < ops.length() else {
          return wrong()
        }
        p.fill_opacity((a[6] * 255.0).round().to_int())
        out.number(a[3])
        out.number(a[4])
        out.number(a[5])
        out.text("rg\nBT\n/T0 ")
        length(a[0])
        // The page runs down, so the text is turned back up.
        out.text("Tf\n1 0 0 -1 ")
        length(a[1])
        length(a[2])
        out.text("Tm\n<")
        for v in ops[i + 1 + n:i + 1 + n + count.to_int()] {
          let id = if v >= 0.0 &&
            v <= MAX_GLYPH_ID.to_double() &&
            v == v.floor() {
            glyph(v.to_int())
          } else {
            -1
          }
          guard id >= 0 && id <= MAX_GLYPH_ID else { return wrong() }
          out.hex16(id)
        }
        out.text("> Tj\nET\n")
        text = true
        i += count.to_int()
      }
      _ => return wrong()
    }
    i += 1 + n
  }
  guard saves == 0 && !has_path else {
    return Err("unfinished path or save at the end")
  }
  Ok({
    bytes: Bytes::from_array(out.buf),
    fill_alphas: p.fill_alphas,
    stroke_alphas: p.stroke_alphas,
    text,
  })
}

///|
/// The glyph ids of every `OP_TEXT` of `ops`, in order and as often as they come; a list
/// `content` refuses gives those before what it refuses.
pub fn text_glyphs(ops : ArrayView[Double]) -> Array[Int32] {
  let glyphs : Array[Int32] = []
  let mut i = 0
  while i < ops.length() {
    let op = op_code(ops[i])
    guard op != 0 else { break }
    let n = arity(op)
    guard i + n < ops.length() else { break }
    i += 1 + n
    let count = ops[i - 1]
    if op == OP_DASH {
      guard count >= 0.0 &&
        count <= MAX_DASHES.to_double() &&
        count == count.floor() else {
        break
      }
      i += count.to_int()
    } else if op == OP_TEXT {
      guard count >= 1.0 &&
        count <= MAX_TEXT_GLYPHS.to_double() &&
        count == count.floor() &&
        i + count.to_int() <= ops.length() else {
        break
      }
      for v in ops[i:i + count.to_int()] {
        if v >= 0.0 && v <= MAX_GLYPH_ID.to_double() {
          glyphs.push(v.to_int())
        }
      }
      i += count.to_int()
    }
  }
  glyphs
}
