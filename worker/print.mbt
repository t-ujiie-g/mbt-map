///|
/// Most numbers one tile's print output may hold (a tile past it is refused).
const MAX_PRINT_VALUES : Int32 = 1 << 22

///|
/// Most layers one print request names.
const MAX_PRINT_LAYERS : Int32 = 65536

///|
/// Farthest a line may reach from its path, in `TILE_EXTENT` units, its points still numbers a page can hold.
const MAX_REACH : Double = 1.0e6

///|
const LN_2 : Double = 0.6931471805599453

///|
/// A print request of one tile, fields as docs/dev/FORMATS.md "Print request" lists them: `pixels`
/// `TILE_EXTENT` units per CSS px, `matrix` (a, b, c, d, e, f) from `TILE_EXTENT` units to the
/// page's, `grow` how far opaque layers reach past the tile, `frame` the box worth drawing.
priv struct PrintRequest {
  zoom : Double
  pixels : Double
  bearing : Double
  matrix : FixedArray[Double]
  grow : Double
  frame : (Double, Double, Double, Double)
  layers : Array[Int32]
}

///|
fn read_print_request(r : @core.ByteReader) -> PrintRequest? {
  let zoom = r.f64()
  let pixels = r.f64()
  let bearing = r.f64()
  let matrix = FixedArray::makei(6, _ => r.f64())
  let grow = r.f64()
  let frame = (r.f64(), r.f64(), r.f64(), r.f64())
  let n = r.u32()
  guard r.ok() && n >= 0 && n <= MAX_PRINT_LAYERS else { return None }
  let layers = Array::makei(n, _ => r.u32())
  guard r.done() &&
    zoom >= 0.0 &&
    zoom <= 30.0 &&
    pixels > 0.0 &&
    pixels < @pdf.MAX_NUMBER &&
    grow >= 0.0 &&
    grow < @pdf.MAX_NUMBER &&
    !bearing.is_nan() else {
    return None
  }
  for v in matrix {
    guard v.abs() < @pdf.MAX_NUMBER else { return None }
  }
  Some({ zoom, pixels, bearing, matrix, grow, frame, layers, })
}

///|
/// How a path is painted: filled (`width` < 0) or stroked, its color and opacity, a stroke's cap and
/// join (`@pdf` codes), dashes (lengths in tile units, none for solid) and their phase.
#derive(Eq)
priv struct PrintPaint {
  r : Double
  g : Double
  b : Double
  alpha : Double
  width : Double
  cap : Int32
  join : Int32
  dashes : Array[Double]
  phase : Double
}

///|
/// One layer's drawing in one tile: the paths so far and the paint they wait for. Opaque features
/// painted alike share one path; see-through ones each get their own, as MapLibre blends each.
priv struct PrintBody {
  ops : Array[Double]
  mut pending : PrintPaint?
  mut dashes : Array[Double]
  mut phase : Double
  mut solid : Bool
}

///|
fn PrintBody::new() -> PrintBody {
  { ops: [], pending: None, dashes: [], phase: 0.0, solid: true, }
}

///|
fn PrintBody::flush(self : PrintBody) -> Unit {
  guard self.pending is Some(p) else { return }
  self.pending = None
  if p.width < 0.0 {
    self.ops.append([
      @pdf.OP_FILL.to_double(),
      p.r,
      p.g,
      p.b,
      p.alpha,
      @pdf.RULE_NONZERO.to_double(),
    ])
  } else {
    self.ops.append([
      @pdf.OP_STROKE.to_double(),
      p.r,
      p.g,
      p.b,
      p.alpha,
      p.width,
      p.cap.to_double(),
      p.join.to_double(),
    ])
  }
}

///|
/// Starts a path painted `p`, or goes on with the one waiting if it is painted alike and opaque.
fn PrintBody::paint(self : PrintBody, p : PrintPaint) -> Unit {
  if self.pending is Some(q) && q == p && p.alpha == 1.0 {
    return
  }
  self.flush()
  if p.alpha < 1.0 {
    self.solid = false
  }
  if p.width >= 0.0 && (p.dashes != self.dashes || p.phase != self.phase) {
    self.ops.append([
      @pdf.OP_DASH.to_double(),
      p.phase,
      p.dashes.length().to_double(),
    ])
    self.ops.append(p.dashes)
    self.dashes = p.dashes
    self.phase = p.phase
  }
  self.pending = Some(p)
}

///|
/// Points `start` to `end` of `coords` (pairs) times `f`, closed when `closed`; repeated points are
/// left out, and rings too short to draw.
fn PrintBody::ring(
  self : PrintBody,
  coords : ArrayView[Int32],
  start : Int32,
  end : Int32,
  f : Double,
  closed : Bool,
) -> Unit {
  let at = self.ops.length()
  let mut points = 0
  let mut px = 0
  let mut py = 0
  // A closed ring's last point repeats its first: `OP_CLOSE` draws that side.
  let last = if closed &&
    end - start > 1 &&
    coords[start * 2] == coords[end * 2 - 2] &&
    coords[start * 2 + 1] == coords[end * 2 - 1] {
    end - 1
  } else {
    end
  }
  for k in start..<last {
    let x = coords[k * 2]
    let y = coords[k * 2 + 1]
    if points > 0 && x == px && y == py {
      continue
    }
    let op = if points == 0 { @pdf.OP_MOVE } else { @pdf.OP_LINE }
    self.ops.push(op.to_double())
    self.ops.push(x.to_double() * f)
    self.ops.push(y.to_double() * f)
    points += 1
    px = x
    py = y
  }
  if points < (if closed { 3 } else { 2 }) {
    self.ops.truncate(at)
  } else if closed {
    self.ops.push(@pdf.OP_CLOSE.to_double())
  }
}

///|
/// `ring` for lines already in `TILE_EXTENT` units.
fn PrintBody::line(self : PrintBody, line : @core.Line, closed : Bool) -> Unit {
  let at = self.ops.length()
  let line = if closed &&
    line.length() > 1 &&
    line[0] == line[line.length() - 1] {
    line[:line.length() - 1]
  } else {
    line
  }
  for k, p in line {
    let op = if k == 0 { @pdf.OP_MOVE } else { @pdf.OP_LINE }
    self.ops.push(op.to_double())
    self.ops.push(p.0)
    self.ops.push(p.1)
  }
  if line.length() < (if closed { 3 } else { 2 }) {
    self.ops.truncate(at)
  } else if closed {
    self.ops.push(@pdf.OP_CLOSE.to_double())
  }
}

///|
/// A color from `e` for `feature`, if it gives one.
fn color_at(
  e : @style.Expr,
  zoom : Double,
  feature : FeatureRef,
) -> @style.Color? {
  match e.eval(zoom, feature) {
    Color(c) => Some(c)
    _ => None
  }
}

///|
/// MapLibre's dashes of `pattern` (in line widths, at most `@pdf.MAX_DASHES` + 1) as PDF dashes
/// times `unit`, and their phase: an odd count joins the last dash to the first. None draws
/// nothing (a pattern of zero length); empty dashes draw solid, as do dashes too long to write.
fn pdf_dashes(
  pattern : Array[Double],
  unit : Double,
) -> (Array[Double], Double)? {
  let n = pattern.length()
  let odd = n % 2 == 1
  let dashes : Array[Double] = []
  let mut total = 0.0
  let mut gaps = false
  for i, v in pattern {
    total += v
    // An odd count's last length is a dash: its index is even.
    if i % 2 == 1 && v > 0.0 {
      gaps = true
    }
    if !odd || i < n - 1 {
      dashes.push(v * unit)
    }
  }
  if n > 0 && total == 0.0 {
    return None
  }
  let phase = if odd { pattern[n - 1] * unit } else { 0.0 }
  if !gaps ||
    dashes.length() > @pdf.MAX_DASHES ||
    !(total * unit + phase < @pdf.MAX_NUMBER) {
    return Some(([], 0.0))
  }
  dashes[0] += phase
  Some((dashes, phase))
}

///|
/// A `line-dasharray` value: a list of numbers of at least 0, or None (drawn solid).
fn dash_pattern(v : @style.Value) -> Array[Double]? {
  guard v is List(items) else { return None }
  let d = []
  for item in items {
    guard item is Num(n) && n >= 0.0 else { return None }
    d.push(n)
  }
  Some(d)
}

///|
/// Tile `bytes` (tile `z`, `x`, `y`) of `source` drawn for print as `request` asks (docs/dev/FORMATS.md
/// "Print request", "Print vectors"): each fill and line layer asked, clipped to the tile. None, with
/// the error set, if anything is malformed or the output too large.
pub fn TileProcessor::print(
  self : TileProcessor,
  source : String,
  bytes : BytesView,
  z : Int32,
  request : BytesView,
  x~ : Int32 = 0,
  y~ : Int32 = 0,
) -> FixedArray[Double]? {
  self.locate(z, x, y)
  guard read_print_request(@core.ByteReader::new(request)) is Some(req) else {
    self.error = "malformed print request"
    return None
  }
  guard self.read_tile(source, bytes) is Some(features_of) else { return None }
  let out : Array[Double] = []
  for index, sl in self.style.layers {
    guard req.layers.contains(index) &&
      sl.pattern is None &&
      sl.gradient is None &&
      sl.kind is (Fill | Line) &&
      builds(sl, source, z.to_double()) &&
      features_of(sl.source_layer) is Some(layer) else {
      continue
    }
    guard self.print_layer(req, sl, layer, z.to_double()) is Some((body, m)) else {
      return None
    }
    guard body.ops.length() > 0 else { continue }
    let extent = @core.TILE_EXTENT.to_double()
    let g = if body.solid { req.grow } else { 0.0 }
    let head = [
      @pdf.OP_SAVE.to_double(),
      @pdf.OP_TRANSFORM.to_double(),
      ..m,
      @pdf.OP_RECT.to_double(),
      -g,
      -g,
      extent + 2.0 * g,
      extent + 2.0 * g,
      @pdf.OP_CLIP.to_double(),
      @pdf.RULE_NONZERO.to_double(),
    ]
    let n = head.length() + body.ops.length() + 1
    if out.length() + n + 2 > MAX_PRINT_VALUES {
      self.error = "too much to print in one tile"
      return None
    }
    out.append([index.to_double(), n.to_double()])
    out.append(head)
    out.append(body.ops)
    out.push(@pdf.OP_RESTORE.to_double())
  }
  Some(FixedArray::from_array(out))
}

///|
/// One layer's paths in `TILE_EXTENT` units and the matrix they are drawn through (the request's,
/// moved by the layer's `*-translate`); None, with the error set, on malformed geometry.
fn TileProcessor::print_layer(
  self : TileProcessor,
  req : PrintRequest,
  sl : @style.StyleLayer,
  layer : Features,
  tile_zoom : Double,
) -> (PrintBody, Array[Double])? {
  let zoom = req.zoom
  let feature = self.feature_ref(layer)
  let (tx, ty) = @style.translate_at(sl.translate, zoom, feature)
  let (tx, ty) = if sl.translate_viewport {
    let c = self.trig.cos(req.bearing)
    let s = self.trig.sin(req.bearing)
    (tx * c - ty * s, tx * s + ty * c)
  } else {
    (tx, ty)
  }
  let dx = tx * req.pixels
  let dy = ty * req.pixels
  let m = req.matrix
  let matrix = [
    m[0],
    m[1],
    m[2],
    m[3],
    m[4] + m[0] * dx + m[2] * dy,
    m[5] + m[1] * dx + m[3] * dy,
  ]
  let (fx0, fy0, fx1, fy1) = req.frame
  let f = @core.TILE_EXTENT.to_double() / layer.extent().to_double()
  let order = self.feature_order(sl, layer, zoom, self.keys)
  let body = PrintBody::new()
  // Whether a feature reaching `reach` past its rings' box is in the frame.
  let in_frame = (reach : Double) => {
    let g = self.geometry
    let mut x0 = @double.infinity
    let mut y0 = @double.infinity
    let mut x1 = @double.neg_infinity
    let mut y1 = @double.neg_infinity
    for k in 0..<g.num_points() {
      let x = g.coords[k * 2].to_double() * f
      let y = g.coords[k * 2 + 1].to_double() * f
      x0 = @cmp.minimum(x0, x)
      y0 = @cmp.minimum(y0, y)
      x1 = @cmp.maximum(x1, x)
      y1 = @cmp.maximum(y1, y)
    }
    x0 + dx - reach < fx1 &&
    x1 + dx + reach > fx0 &&
    y0 + dy - reach < fy1 &&
    y1 + dy + reach > fy0
  }
  let passes_at = (i : Int32) => {
    feature.index = i
    passes(sl.filter, feature, tile_zoom)
  }
  match sl.kind {
    Fill => {
      // MapLibre's outline is its edges' antialiasing unless `fill-outline-color` is set.
      let outline = if sl.antialias { sl.outline_color } else { None }
      for pass in 0..<(if outline is Some(_) { 2 } else { 1 }) {
        for k in 0..<layer.length() {
          let i = order.map_or(k, o => o[k])
          guard layer.geom_type(i) is Polygon && passes_at(i) else { continue }
          let color = if pass == 0 { sl.color } else { outline.unwrap() }
          guard color_at(color, zoom, feature) is Some(c) else { continue }
          let alpha = c.a * number_at(sl.opacity, zoom, feature)
          guard alpha > 0.0 else { continue }
          if !self.decode(layer, i) {
            return None
          }
          let width = if pass == 0 { -1.0 } else { req.pixels }
          guard in_frame(@cmp.maximum(width, 0.0)) else { continue }
          body.paint({
            r: c.r,
            g: c.g,
            b: c.b,
            alpha: @cmp.minimum(alpha, 1.0),
            width,
            cap: @pdf.CAP_BUTT,
            join: @pdf.JOIN_ROUND,
            dashes: [],
            phase: 0.0,
          })
          let g = self.geometry
          for r in 0..<g.num_rings() {
            body.ring(g.coords, g.ring_start(r), g.ring_ends[r], f, true)
          }
        }
        body.flush()
      }
    }
    _ => {
      let join = match sl.join {
        Miter => @pdf.JOIN_MITER
        Round => @pdf.JOIN_ROUND
        Bevel => @pdf.JOIN_BEVEL
      }
      // Miter joins need their limit, written before the first path painted.
      let mut miter = join == @pdf.JOIN_MITER
      let floor_zoom = @cmp.maximum(0.0, zoom.floor())
      let stretch = self.trig.exp((zoom - floor_zoom) * LN_2)
      for k in 0..<layer.length() {
        let i = order.map_or(k, o => o[k])
        let ty = layer.geom_type(i)
        guard ty is (LineString | Polygon) && passes_at(i) else { continue }
        let width = number_at(sl.width, zoom, feature)
        guard width > 0.0 && color_at(sl.color, zoom, feature) is Some(c) else {
          continue
        }
        let alpha = c.a * number_at(sl.opacity, zoom, feature)
        guard alpha > 0.0 else { continue }
        let gap = number_at(sl.gap_width, zoom, feature)
        let offset = number_at(sl.offset, zoom, feature)
        let (dashes, phase) = match sl.dasharray {
          None => ([], 0.0)
          Some(e) =>
            match dash_pattern(e.eval(floor_zoom, feature)) {
              None => ([], 0.0)
              Some(pattern) => {
                // MapLibre's `line-floorwidth`: dashes scale with the width at the integer zoom.
                let floor_width = match sl.width.eval(floor_zoom, feature) {
                  Num(n) => n
                  _ => 1.0
                }
                guard pdf_dashes(pattern, floor_width * req.pixels * stretch)
                  is Some(d) else {
                  continue
                }
                d
              }
            }
        }
        // MapLibre dashes square caps as butt ones.
        let cap = match sl.cap {
          Butt => @pdf.CAP_BUTT
          Round => @pdf.CAP_ROUND
          Square =>
            if dashes.is_empty() {
              @pdf.CAP_SQUARE
            } else {
              @pdf.CAP_BUTT
            }
        }
        if !self.decode(layer, i) {
          return None
        }
        // A width or offset too large for the page's numbers leaves the feature out, not the page.
        let reach = (line_width(width, gap) / 2.0 + offset.abs()) * req.pixels
        guard reach < MAX_REACH && in_frame(reach) else { continue }
        if miter {
          body.ops.push(@pdf.OP_MITER.to_double())
          body.ops.push(@cmp.maximum(1.0, sl.miter_limit))
          miter = false
        }
        body.paint({
          r: c.r,
          g: c.g,
          b: c.b,
          alpha: @cmp.minimum(alpha, 1.0),
          width: width * req.pixels,
          cap,
          join,
          dashes,
          phase,
        })
        let closed = ty is Polygon
        let g = self.geometry
        if gap <= 0.0 && offset == 0.0 {
          for r in 0..<g.num_rings() {
            body.ring(g.coords, g.ring_start(r), g.ring_ends[r], f, closed)
          }
        } else {
          // A gapped line is two lines of its width on either side of the gap.
          let rings = rings_of(g, f)
          let sides = if gap > 0.0 {
            let side = gap / 2.0 + width / 2.0
            [offset - side, offset + side]
          } else {
            [offset]
          }
          for o in sides {
            for line in offset_line(rings, o * req.pixels) {
              body.line(line, closed)
            }
          }
        }
      }
      body.flush()
    }
  }
  Some((body, matrix))
}
