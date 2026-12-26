///|
/// A print request (docs/dev/FORMATS.md "Print request") at zoom 14 of `layers`, one tile unit per
/// CSS px, through `matrix`.
fn print_request(
  layers : Array[Int32],
  zoom~ : Double = 14.0,
  pixels~ : Double = 1.0,
  bearing~ : Double = 0.0,
  matrix~ : Array[Double] = [1, 0, 0, 1, 0, 0],
  grow~ : Double = 0.0,
  frame~ : Array[Double] = [-1.0e6, -1.0e6, 1.0e6, 1.0e6],
) -> Bytes {
  let w = @core.ByteWriter::new()
  for v in [zoom, pixels, bearing, ..matrix, grow, ..frame] {
    w.f64(v)
  }
  w.u32(layers.length())
  for l in layers {
    w.u32(l)
  }
  w.to_bytes()
}

///|
/// Each layer's display list in a print output.
fn chunks(out : FixedArray[Double]) -> Array[(Int32, Array[Double])] {
  let list = []
  let mut i = 0
  while i < out.length() {
    let n = out[i + 1].to_int()
    list.push((out[i].to_int(), out[i + 2:i + 2 + n].to_owned()))
    i += 2 + n
  }
  list
}

///|
/// What a display list draws, after its save, transform and clip.
fn drawing(ops : Array[Double]) -> Array[Double] {
  ops[15:ops.length() - 1].to_owned()
}

///|
fn printed(
  style : String,
  layers : Array[Int32],
) -> Array[(Int32, Array[Double])] raise {
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  chunks(p.print("a", query_tile(), 14, print_request(layers)).unwrap())
}

///|
let square : Array[Double] = [1, 0, 0, 2, 100, 0, 2, 100, 100, 2, 0, 100, 4]

///|
test "print draws each asked fill and line layer clipped to its tile, through the matrix" {
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(query_style))
  let out = p
    .print(
      "a",
      query_tile(),
      14,
      print_request([0, 1, 2, 3], matrix=[0.5, 0, 0, 0.5, 10, 20], grow=3),
    )
    .unwrap()
  let list = chunks(out)
  assert_eq(list.map(c => c.0), [0, 1])
  let (_, fill) = list[0]
  assert_eq(
    fill,
    [9, 13, 0.5, 0, 0, 0.5, 10, 20, 5, -3, -3, 8198, 8198, 11, 0] +
    square +
    [6, 0, 0, 0, 1, 0, 10],
  )
  assert_eq(drawing(list[1].1), [
    15, 2, 1, 0, 200, 2, 100, 200, 7, 0, 0, 0, 1, 4, 0, 0,
  ])
  // The page writer takes what print writes.
  let page = [9.0, ..out[2:2 + out[1].to_int()], 10]
  assert_true(@pdf.content(page, 100.0, 0) is Ok(_))
}

///|
test "print shares one path among opaque features painted alike and keeps see-through ones apart" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "twice", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 2, "line-color": "red"}, "layout": {"line-join": "round", "line-cap": "round"}},
    #|  {"id": "faint", "type": "fill", "source": "a", "source-layer": "poly",
    #|   "paint": {"fill-color": "rgba(0, 0, 255, 0.5)", "fill-outline-color": "#00ff00"}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let tile = tile_of([
    tile_with("line", 2, [
      cmd(1, 1),
      0,
      0,
      cmd(2, 1),
      10,
      0,
      cmd(1, 1),
      0,
      10,
      cmd(2, 1),
      10,
      0,
    ]),
    tile_with("poly", 3, [cmd(1, 1), 0, 0, cmd(2, 2), 10, 0, 0, 10, cmd(7, 1)]),
  ])
  let list = chunks(
    p.print("a", tile, 14, print_request([0, 1], grow=2)).unwrap(),
  )
  assert_eq(drawing(list[0].1), [
    1, 0, 0, 2, 20, 0, 1, 20, 20, 2, 40, 20, 7, 1, 0, 0, 1, 2, 1, 1,
  ])
  // A see-through layer is clipped to its tile exactly; its outline is 1 px wide, in its opacity.
  let faint = list[1].1
  assert_eq(faint[8:13].to_owned(), [5, 0, 0, 8192, 8192])
  assert_eq(drawing(faint), [
    1, 0, 0, 2, 20, 0, 2, 20, 20, 4, 6, 0, 0, 1, 0.5, 0, 1, 0, 0, 2, 20, 0, 2, 20,
    20, 4, 7, 0, 1, 0, 1, 1, 0, 1,
  ])
}

///|
test "print writes MapLibre's dashes in PDF's terms: odd counts joined, square caps butt" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "odd", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 2, "line-dasharray": [3, 1, 2]}, "layout": {"line-cap": "square", "line-join": "bevel"}},
    #|  {"id": "even", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": ["interpolate", ["linear"], ["zoom"], 14, 2, 15, 4], "line-dasharray": [1, 2]}},
    #|  {"id": "one", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-dasharray": [2]}, "layout": {"line-cap": "square", "line-join": "bevel"}},
    #|  {"id": "none", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-dasharray": [0, 0]}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let at = (zoom : Double) => {
    chunks(
      p
      .print("a", query_tile(), 14, print_request([0, 1, 2, 3], zoom~))
      .unwrap(),
    )
  }
  let list = at(14.0)
  assert_eq(list.map(c => c.0), [0, 1, 2])
  assert_eq(drawing(list[0].1), [
    14, 4, 2, 10, 2, 1, 0, 200, 2, 100, 200, 7, 0, 0, 0, 1, 2, 0, 2,
  ])
  assert_eq(drawing(list[2].1)[:3].to_owned(), [1, 0, 200])
  assert_eq(drawing(list[2].1)[11:].to_owned(), [1, 2, 2])
  // Half a zoom on, dashes keep the width at zoom 14 and grow with the map.
  let half = drawing(at(14.5)[1].1)
  let s = 1.4142135623730951
  assert_eq(half[:4].to_owned(), [15, 2, 14, 0])
  assert_true((half[5] - 2.0 * s).abs() < 1.0e-12)
  assert_true((half[6] - 4.0 * s).abs() < 1.0e-12)
}

///|
test "print moves gapped and offset lines aside, and layers by their translate" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "cased", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 1, "line-gap-width": 2}, "layout": {"line-join": "round"}},
    #|  {"id": "aside", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-offset": 3, "line-translate": [5, -1]}, "layout": {"line-join": "round"}},
    #|  {"id": "turned", "type": "fill", "source": "a", "source-layer": "poly",
    #|   "paint": {"fill-translate": [10, 0], "fill-translate-anchor": "viewport"}}
    #| ]}
  let list = printed(style, [0, 1, 2])
  assert_eq(drawing(list[0].1), [
    1, 0, 198.5, 2, 100, 198.5, 1, 0, 201.5, 2, 100, 201.5, 7, 0, 0, 0, 1, 1, 0,
    1,
  ])
  assert_eq(list[1].1[2:8].to_owned(), [1, 0, 0, 1, 5, -1])
  assert_eq(drawing(list[1].1)[:6].to_owned(), [1, 0, 203, 2, 100, 203])
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let pi = 3.141592653589793
  let turned = chunks(
    p
    .print("a", query_tile(), 14, print_request([2], bearing=pi / 2.0))
    .unwrap(),
  )
  assert_true((turned[0].1[6] - 0.0).abs() < 1.0e-9)
  assert_true((turned[0].1[7] - 10.0).abs() < 1.0e-9)
}

///|
test "print leaves out features off the frame, layers it cannot draw, and features not drawn" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "area", "type": "fill", "source": "a", "source-layer": "poly"},
    #|  {"id": "road", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 4}},
    #|  {"id": "patterned", "type": "fill", "source": "a", "source-layer": "poly", "paint": {"fill-pattern": "x"}},
    #|  {"id": "clear", "type": "fill", "source": "a", "source-layer": "poly", "paint": {"fill-opacity": 0}},
    #|  {"id": "thin", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 0}},
    #|  {"id": "dot", "type": "circle", "source": "a", "source-layer": "pts"}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let tile = query_tile()
  let all = [0, 1, 2, 3, 4, 5]
  assert_eq(
    chunks(p.print("a", tile, 14, print_request(all)).unwrap()).map(c => c.0),
    [0, 1],
  )
  // The road reaches 2 units past y = 200.
  let off = print_request(all, frame=[0, 150, 4096, 197.5])
  assert_eq(chunks(p.print("a", tile, 14, off).unwrap()).map(c => c.0), [])
  let near = print_request(all, frame=[0, 150, 4096, 198.5])
  assert_eq(chunks(p.print("a", tile, 14, near).unwrap()).map(c => c.0), [1])
  assert_eq(chunks(p.print("b", tile, 14, print_request(all)).unwrap()), [])
}

///|
test "print refuses a malformed request or tile" {
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(query_style))
  let tile = query_tile()
  for
    bad in [
      b"\x00\x01",
      print_request([0], zoom=-1.0),
      print_request([0], zoom=30.5),
      print_request([0], pixels=0.0),
      print_request([0], pixels=1.0e7),
      print_request([0], bearing=0.0 / 0.0),
      print_request([0], grow=-1.0),
      print_request([0], grow=1.0 / 0.0),
      print_request([0], matrix=[1.0e8, 0, 0, 1, 0, 0]),
      print_request([0], matrix=[0.0 / 0.0, 0, 0, 1, 0, 0]),
      print_request(Array::make(65537, 0)),
      print_request([0]) + b"\x00",
    ] {
    assert_eq(p.print("a", tile, 14, bad), None)
    assert_eq(p.error(), "malformed print request")
  }
  assert_eq(p.print("a", b"\xff\xff", 14, print_request([0])), None)
}

///|
test "print leaves out lines too wide for a page and draws dashes too long for it solid" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "wide", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 1e9}},
    #|  {"id": "far", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-offset": 1e9}},
    #|  {"id": "long", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 2, "line-dasharray": [1e9, 1]}}
    #| ]}
  let list = printed(style, [0, 1, 2])
  assert_eq(list.map(c => c.0), [2])
  assert_eq(drawing(list[0].1), [
    15, 2, 1, 0, 200, 2, 100, 200, 7, 0, 0, 0, 1, 2, 0, 0,
  ])
}

///|
/// A layer `name` of `extent` units holding `features` (geometry type, command stream).
fn layer_of(
  name : String,
  extent : Int32,
  features : Array[(Int32, Array[Int32])],
) -> @pbf.Writer {
  let l = @pbf.Writer::new()
  l.write_tag(1, @pbf.WIRE_LEN)
  l.write_string(name)
  for feature in features {
    let g = @pbf.Writer::new()
    let geometry = feature.1
    let mut i = 0
    while i < geometry.length() {
      let header = geometry[i]
      g.write_varint32(header)
      i += 1
      if (header & 7) != 7 {
        for _ in 0..<((header >> 3) * 2) {
          g.write_svarint32(geometry[i])
          i += 1
        }
      }
    }
    let f = @pbf.Writer::new()
    f.write_tag(3, @pbf.WIRE_VARINT)
    f.write_varint32(feature.0)
    f.write_tag(4, @pbf.WIRE_LEN)
    f.write_bytes(g.to_bytes())
    l.write_tag(2, @pbf.WIRE_LEN)
    l.write_bytes(f.to_bytes())
  }
  l.write_tag(5, @pbf.WIRE_VARINT)
  l.write_varint32(extent)
  l
}

///|
/// Lines along y = 200 and y = 300, the square (0, 0)-(100, 100) and a point, in 8192 units.
fn two_lines_tile() -> Bytes {
  tile_of([
    layer_of("line", 8192, [
      (2, [cmd(1, 1), 0, 200, cmd(2, 1), 100, 0]),
      (2, [cmd(1, 1), 0, 300, cmd(2, 1), 100, 0]),
    ]),
    layer_of("poly", 8192, [
      (3, [cmd(1, 1), 0, 0, cmd(2, 3), 100, 0, 0, 100, -100, 0, cmd(7, 1)]),
    ]),
    layer_of("pts", 8192, [(1, [cmd(1, 1), 50, 50])]),
  ])
}

///|
test "print takes no layers or 65536 of them and zooms 0 to 30, not numbers as large as a page's largest" {
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(query_style))
  let tile = query_tile()
  assert_true(
    p.print("a", tile, 14, print_request([])) is Some(out) && out.length() == 0,
  )
  for
    request in [
      print_request(Array::make(65536, 0)),
      print_request([0], zoom=0),
      print_request([0], zoom=30),
    ] {
    assert_true(p.print("a", tile, 14, request) is Some(_))
  }
  for
    request in [
      print_request([0], grow=1.0e7),
      print_request([0], matrix=[1, 0, 0, -1.0e7, 0, 0]),
    ] {
    assert_eq(p.print("a", tile, 14, request), None)
  }
}

///|
test "print paints opaque features alike as one path after one miter limit, see-through ones each" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "opaque", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 2}},
    #|  {"id": "faint", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 2, "line-color": "rgba(0, 0, 0, 0.5)", "line-opacity": 0.5}},
    #|  {"id": "clear", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-opacity": 0}},
    #|  {"id": "dots", "type": "line", "source": "a", "source-layer": "pts"},
    #|  {"id": "lines filled", "type": "fill", "source": "a", "source-layer": "line"},
    #|  {"id": "no outline", "type": "fill", "source": "a", "source-layer": "poly",
    #|   "paint": {"fill-antialias": false, "fill-outline-color": "red"}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let list = chunks(
    p
    .print(
      "a",
      two_lines_tile(),
      14,
      print_request([0, 1, 2, 3, 4, 5], pixels=2),
    )
    .unwrap(),
  )
  assert_eq(list.map(c => c.0), [0, 1, 5])
  let paths : Array[Double] = [1, 0, 200, 2, 100, 200, 1, 0, 300, 2, 100, 300]
  assert_eq(drawing(list[0].1), [15, 2, ..paths, 7, 0, 0, 0, 1, 4, 0, 0])
  let faint = [7.0, 0, 0, 0, 0.25, 4, 0, 0]
  assert_eq(
    drawing(list[1].1),
    [15, 2, ..paths[:6], ..faint, ..paths[6:], ..faint],
  )
  assert_eq(drawing(list[2].1), square + [6, 0, 0, 0, 1, 0])
}

///|
test "print moves a layer through its whole matrix, turned by the bearing when on the viewport" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "map", "type": "fill", "source": "a", "source-layer": "poly", "paint": {"fill-translate": [3, 4]}},
    #|  {"id": "view", "type": "fill", "source": "a", "source-layer": "poly",
    #|   "paint": {"fill-translate": [3, 4], "fill-translate-anchor": "viewport"}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let request = print_request([0, 1], pixels=2, bearing=1, matrix=[
    2, 0.5, 0.25, 3, 7, 11,
  ])
  let list = chunks(p.print("a", query_tile(), 14, request).unwrap())
  assert_eq(list[0].1[2:8].to_owned(), [2, 0.5, 0.25, 3, 21, 38])
  let (c, s) = (@math.cos(1.0), @math.sin(1.0))
  let (dx, dy) = (2.0 * (3.0 * c - 4.0 * s), 2.0 * (3.0 * s + 4.0 * c))
  let turned = list[1].1
  assert_eq(turned[2:6].to_owned(), [2, 0.5, 0.25, 3])
  assert_true((turned[6] - (7.0 + 2.0 * dx + 0.25 * dy)).abs() < 1.0e-9)
  assert_true((turned[7] - (11.0 + 0.5 * dx + 3.0 * dy)).abs() < 1.0e-9)
}

///|
test "print keeps features whose reach crosses into the frame, not those that meet its edge" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "road", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 4, "line-translate": [10, 20]}},
    #|  {"id": "area", "type": "fill", "source": "a", "source-layer": "poly",
    #|   "paint": {"fill-translate": [10, 20]}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  // Layers of 4096 units: the road runs from (10, 220) to (110, 220), 2 units each way, the
  // area from (10, 20) to (110, 100).
  let tile = tile_of([
    layer_of("line", 4096, [(2, [cmd(1, 1), 0, 100, cmd(2, 1), 50, 0])]),
    layer_of("poly", 4096, [
      (3, [cmd(1, 1), 0, 0, cmd(2, 3), 50, 0, 0, 40, -50, 0, cmd(7, 1)]),
    ]),
  ])
  let drawn = (layer : Int32, frame : Array[Double]) => {
    chunks(p.print("a", tile, 14, print_request([layer], frame~)).unwrap()).length() ==
    1
  }
  let far = 1.0e6
  for
    i, case in [
      (0, [-far, -far, 8.0, far], false),
      (0, [-far, -far, 8.5, far], true),
      (0, [112.0, -far, far, far], false),
      (0, [111.5, -far, far, far], true),
      (0, [-far, -far, far, 218.0], false),
      (0, [-far, -far, far, 218.5], true),
      (0, [-far, 222.0, far, far], false),
      (0, [-far, 221.5, far, far], true),
      (1, [-far, -far, 10.0, far], false),
      (1, [-far, -far, 10.5, far], true),
      (1, [110.0, -far, far, far], false),
      (1, [-far, -far, far, 20.0], false),
      (1, [-far, -far, far, 20.5], true),
      (1, [-far, 100.0, far, far], false),
      (1, [-far, 99.5, far, far], true),
    ] {
    assert_eq(drawn(case.0, case.1), case.2, msg="case \{i}")
  }
}

///|
test "print leaves out lines reaching 10^6 units, and scales widths, gaps and dashes by pixels" {
  let style =
    #|{"sources": {"a": {"type": "vector", "tiles": ["t"]}},
    #| "layers": [
    #|  {"id": "edge", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 2, "line-offset": 999999}},
    #|  {"id": "inside", "type": "line", "source": "a", "source-layer": "line", "paint": {"line-width": 2, "line-offset": 999998}},
    #|  {"id": "cased", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 1, "line-gap-width": 2}, "layout": {"line-join": "round"}},
    #|  {"id": "dashed", "type": "line", "source": "a", "source-layer": "line",
    #|   "paint": {"line-width": 2, "line-dasharray": [1, 2]}, "layout": {"line-join": "round"}},
    #|  {"id": "ring", "type": "line", "source": "a", "source-layer": "poly",
    #|   "paint": {"line-gap-width": 0}, "layout": {"line-join": "round"}}
    #| ]}
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let tile = query_tile()
  let at = (pixels : Double) => {
    chunks(
      p.print("a", tile, 14, print_request([0, 1, 2, 3, 4], pixels~)).unwrap(),
    )
  }
  assert_eq(at(1).map(c => c.0), [1, 2, 3, 4])
  let doubled = at(2)
  assert_eq(doubled.map(c => c.0), [2, 3, 4])
  assert_eq(drawing(doubled[0].1), [
    1, 0, 197, 2, 100, 197, 1, 0, 203, 2, 100, 203, 7, 0, 0, 0, 1, 2, 0, 1,
  ])
  assert_eq(drawing(doubled[1].1)[:5].to_owned(), [14, 0, 2, 4, 8])
  assert_eq(drawing(doubled[2].1), square + [7, 0, 0, 0, 1, 2, 0, 1])
}

///|
test "print refuses a tile that would print more than 2^22 numbers" {
  // A zigzag of 20,000 points prints 60,000 numbers a layer: 72 layers are past the limit.
  let geometry = [cmd(1, 1), 0, 0, cmd(2, 19_999)]
  for k in 0..<19_999 {
    geometry.push(1)
    geometry.push(if k % 2 == 0 { 1 } else { -1 })
  }
  let tile = tile_of([layer_of("line", 8192, [(2, geometry)])])
  let layers = StringBuilder()
  for i in 0..<72 {
    if i > 0 {
      layers.write_string(",")
    }
    layers.write_string(
      "{\"id\": \"l\{i}\", \"type\": \"line\", \"source\": \"a\", \"source-layer\": \"line\"}",
    )
  }
  let style = "{\"sources\": {\"a\": {\"type\": \"vector\", \"tiles\": [\"t\"]}}, \"layers\": [\{layers}]}"
  let p = @worker.TileProcessor::from_utf8(@utf8.encode(style))
  let few = p.print("a", tile, 14, print_request(Array::makei(69, i => i)))
  assert_true(few is Some(out) && out.length() > 4_000_000)
  assert_eq(
    p.print("a", tile, 14, print_request(Array::makei(72, i => i))),
    None,
  )
  assert_eq(p.error(), "too much to print in one tile")
}
