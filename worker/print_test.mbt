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
