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
/// Deepest nesting of `OP_SAVE`: readers stop at 28 (ISO 32000-1 annex C), the page's own `q` included.
pub const MAX_SAVES : Int32 = 24

///|
/// PDF points (1/72 inch) per millimeter.
pub const POINTS_PER_MM : Double = 72.0 / 25.4

///|
/// A page's content stream, not compressed, and the opacities (0 to 255) its fills and strokes
/// use, which `document` declares.
pub struct Content {
  bytes : Bytes
  fill_alphas : Array[Int32]
  stroke_alphas : Array[Int32]
}

///|
/// How many numbers follow each operation's code; 0 for an unknown code.
fn arity(op : Int32) -> Int32 {
  match op {
    OP_MOVE | OP_LINE => 2
    OP_CURVE => 6
    OP_RECT => 4
    OP_FILL | OP_IMAGE => 5
    OP_STROKE => 7
    OP_CLIP => 1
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
fn unit(v : Double) -> Bool {
  v >= 0.0 && v <= 1.0
}

///|
/// The content stream drawing `ops` on a page `page_height` millimeters high with `images`
/// images to place. Lengths are millimeters from the page's top-left corner, y down; colors and
/// opacities run from 0 to 1. An error says which operation (by its place in `ops`) is wrong.
pub fn content(
  ops : ArrayView[Double],
  page_height : Double,
  images : Int32,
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
  let length = (v : Double) => out.number(v * POINTS_PER_MM)
  let mut i = 0
  let mut saves = 0
  let mut has_point = false
  let mut has_path = false
  while i < ops.length() {
    let code = ops[i]
    let op = if code >= 1.0 &&
      code <= OP_CLIP.to_double() &&
      code == code.floor() {
      code.to_int()
    } else {
      0
    }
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
          (a[4] == 0.0 || a[4] == 1.0) else {
          return wrong()
        }
        p.fill_opacity((a[3] * 255.0).round().to_int())
        out.number(a[0])
        out.number(a[1])
        out.number(a[2])
        out.text(if a[4] == 0.0 { "rg\nf\n" } else { "rg\nf*\n" })
        has_point = false
        has_path = false
      }
      OP_STROKE => {
        let style = (v : Double) => v == 0.0 || v == 1.0 || v == 2.0
        guard has_path &&
          unit(a[0]) &&
          unit(a[1]) &&
          unit(a[2]) &&
          unit(a[3]) &&
          a[4] >= 0.0 &&
          style(a[5]) &&
          style(a[6]) else {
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
        out.text("q\n")
      }
      OP_RESTORE => {
        guard !has_path && saves > 0 else { return wrong() }
        saves -= 1
        out.text("Q\n")
        // What `Q` brings back is not tracked: the next paint sets its opacity again.
        p.fill_alpha = -1
        p.stroke_alpha = -1
      }
      _ => {
        guard has_path && (a[0] == 0.0 || a[0] == 1.0) else { return wrong() }
        out.text(if a[0] == 0.0 { "W\nn\n" } else { "W*\nn\n" })
        has_point = false
        has_path = false
      }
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
  })
}
