///|
/// The affine (a, b, c, d, e, f) from `TILE_EXTENT` units to CSS px of a `width` x `height` view that
/// tile matrix `m` (to clip space) gives, measured at three corners: exact for a map not tilted.
fn tile_affine(
  m : FixedArray[Double],
  width : Double,
  height : Double,
) -> FixedArray[Double] {
  let e = @core.TILE_EXTENT.to_double()
  let screen = (x : Double, y : Double) => {
    let w = m[3] * x + m[7] * y + m[15]
    (
      ((m[0] * x + m[4] * y + m[12]) / w * 0.5 + 0.5) * width,
      (-(m[1] * x + m[5] * y + m[13]) / w * 0.5 + 0.5) * height,
    )
  }
  let (x0, y0) = screen(0.0, 0.0)
  let (x1, y1) = screen(e, 0.0)
  let (x2, y2) = screen(0.0, e)
  [(x1 - x0) / e, (y1 - y0) / e, (x2 - x0) / e, (y2 - y0) / e, x0, y0]
}

///|
/// The affine `outer` after `inner`.
fn compose(
  outer : FixedArray[Double],
  inner : FixedArray[Double],
) -> FixedArray[Double] {
  let (a, b, c, d, e, f) = (
    outer[0],
    outer[1],
    outer[2],
    outer[3],
    outer[4],
    outer[5],
  )
  [
    a * inner[0] + c * inner[1],
    b * inner[0] + d * inner[1],
    a * inner[2] + c * inner[3],
    b * inner[2] + d * inner[3],
    a * inner[4] + c * inner[5] + e,
    b * inner[4] + d * inner[5] + f,
  ]
}

///|
/// The box (min x, min y, max x, max y) of what affine `t` takes onto the `width` x `height` view; None
/// when `t` flattens it.
fn view_box(
  t : FixedArray[Double],
  width : Double,
  height : Double,
) -> (Double, Double, Double, Double)? {
  let det = t[0] * t[3] - t[1] * t[2]
  guard det != 0.0 && det == det else { return None }
  let back = (px : Double, py : Double) => {
    let x = px - t[4]
    let y = py - t[5]
    ((t[3] * x - t[2] * y) / det, (t[0] * y - t[1] * x) / det)
  }
  let corners = [
    back(0.0, 0.0),
    back(width, 0.0),
    back(width, height),
    back(0.0, height),
  ]
  Some(box_of_points(corners))
}

///|
fn box_of_points(
  points : Array[(Double, Double)],
) -> (Double, Double, Double, Double) {
  let mut b = (
    @double.infinity, @double.infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for p in points {
    b = (
      @cmp.minimum(b.0, p.0),
      @cmp.minimum(b.1, p.1),
      @cmp.maximum(b.2, p.0),
      @cmp.maximum(b.3, p.1),
    )
  }
  b
}

///|
extern "js" fn set_result_layers(
  results : TileResults,
  ids : FixedArray[String],
) -> Unit =
  #|(r, ids) => { r.layers = ids }

///|
/// The fill and line layers `layers` (ids) of the tiles drawn in the last frame, drawn for print by
/// the workers (docs/dev/FORMATS.md "Print request", "Print vectors"): `page` (a, b, c, d, e, f)
/// takes CSS px of the view to the page's units, `grow` (CSS px) is how far all-opaque layers reach
/// past each tile. `done` gets each tile's `ops` and, as `layers`, the style's layer ids by index.
/// Returns why it cannot run, or "".
pub fn Map::query_print(
  self : Map,
  layers : Array[String],
  page : FixedArray[Double],
  grow : Double,
  done : (TileResults) -> Unit,
) -> String {
  let t = self.transform
  if t.camera.pitch != 0.0 || (self.globe is Some(g) && g.is_globe()) {
    return "mbt-map: vector print needs a flat map that is not tilted"
  }
  guard page.length() == 6 && grow >= 0.0 else {
    return "mbt-map: invalid print request"
  }
  let style = self.style
  let (query, q) = self.start_query(done)
  set_result_layers(
    q.results,
    FixedArray::from_array(style.layers.map(l => l.id)),
  )
  for src in self.sources {
    let wanted = []
    for i, l in style.layers {
      if l.source == src.source.id &&
        l.kind is (Fill | Line) &&
        layers.contains(l.id) {
        wanted.push(i)
      }
    }
    if wanted.is_empty() || src.source.kind is (RasterDem | Raster | Image) {
      continue
    }
    for drawn in self.drawn_tiles(src, copies=true) {
      let (e, wrap) = drawn
      let id = e.id
      let to_view = tile_affine(
        t.tile_matrix(id, @core.TILE_EXTENT, wrap~).m,
        t.width,
        t.height,
      )
      guard view_box(to_view, t.width, t.height) is Some(frame) else {
        continue
      }
      let pixels = 1.0 / t.tile_scale(id, @core.TILE_EXTENT)
      let w = @core.ByteWriter::new()
      w.f64(t.camera.zoom)
      w.f64(pixels)
      w.f64(@core.radians(t.camera.bearing))
      for v in compose(page, to_view) {
        w.f64(v)
      }
      w.f64(grow * pixels)
      w.f64(frame.0)
      w.f64(frame.1)
      w.f64(frame.2)
      w.f64(frame.3)
      w.u32(wanted.length())
      for i in wanted {
        w.u32(i)
      }
      self.send_part(
        query,
        q,
        "print",
        src,
        e,
        w.to_bytes(),
        Some(style),
        wrap~,
      )
      |> ignore
    }
  }
  later(() => self.finish_query(query))
  ""
}
