///|
fn cmd(id : Int32, count : Int32) -> Int32 {
  (count << 3) | id
}

///|
/// Encodes a feature; `geometry` is the raw command/parameter integer stream.
fn feature_bytes(
  id? : UInt64,
  geom_type~ : Int32 = 3,
  tags~ : Array[Int32] = [],
  geometry~ : Array[Int32] = [],
  zigzag_params~ : Bool = true,
) -> Bytes {
  let w = @pbf.Writer::new()
  if id is Some(id) {
    w.write_tag(1, @pbf.WIRE_VARINT)
    w.write_varint(id)
  }
  if tags.length() > 0 {
    let t = @pbf.Writer::new()
    for v in tags {
      t.write_varint32(v)
    }
    w.write_tag(2, @pbf.WIRE_LEN)
    w.write_bytes(t.to_bytes())
  }
  w.write_tag(3, @pbf.WIRE_VARINT)
  w.write_varint32(geom_type)
  let g = @pbf.Writer::new()
  // geometry is [header, params..., header, params...]; params are zigzagged.
  let mut i = 0
  while i < geometry.length() {
    let header = geometry[i]
    g.write_varint32(header)
    i += 1
    if (header & 7) != 7 {
      for _ in 0..<((header >> 3) * 2) {
        if i < geometry.length() {
          if zigzag_params {
            g.write_svarint32(geometry[i])
          } else {
            g.write_varint32(geometry[i])
          }
          i += 1
        }
      }
    }
  }
  w.write_tag(4, @pbf.WIRE_LEN)
  w.write_bytes(g.to_bytes())
  w.to_bytes()
}

///|
fn layer_bytes(
  name : String,
  version? : Int32,
  extent? : Int32,
  keys~ : Array[String] = [],
  values~ : Array[@mvt.Value] = [],
  features~ : Array[Bytes] = [],
) -> Bytes {
  let w = @pbf.Writer::new()
  if version is Some(v) {
    w.write_tag(15, @pbf.WIRE_VARINT)
    w.write_varint32(v)
  }
  w.write_tag(1, @pbf.WIRE_LEN)
  w.write_string(name)
  for f in features {
    w.write_tag(2, @pbf.WIRE_LEN)
    w.write_bytes(f)
  }
  for k in keys {
    w.write_tag(3, @pbf.WIRE_LEN)
    w.write_string(k)
  }
  for v in values {
    let vw = @pbf.Writer::new()
    match v {
      String(s) => {
        vw.write_tag(1, @pbf.WIRE_LEN)
        vw.write_string(s)
      }
      Float(f) => {
        vw.write_tag(2, @pbf.WIRE_FIXED32)
        vw.write_fixed32(f.reinterpret_as_uint())
      }
      Double(d) => {
        vw.write_tag(3, @pbf.WIRE_FIXED64)
        vw.write_fixed64(d.reinterpret_as_uint64())
      }
      Int(i) => {
        vw.write_tag(4, @pbf.WIRE_VARINT)
        vw.write_varint(i.reinterpret_as_uint64())
      }
      UInt(u) => {
        vw.write_tag(5, @pbf.WIRE_VARINT)
        vw.write_varint(u)
      }
      SInt(s) => {
        vw.write_tag(6, @pbf.WIRE_VARINT)
        vw.write_sint64(s)
      }
      Bool(b) => {
        vw.write_tag(7, @pbf.WIRE_VARINT)
        vw.write_varint(if b { 1UL } else { 0UL })
      }
      Null => ()
    }
    w.write_tag(4, @pbf.WIRE_LEN)
    w.write_bytes(vw.to_bytes())
  }
  if extent is Some(e) {
    w.write_tag(5, @pbf.WIRE_VARINT)
    w.write_varint32(e)
  }
  w.to_bytes()
}

///|
fn tile_bytes(layers : Array[Bytes]) -> Bytes {
  let w = @pbf.Writer::new()
  for l in layers {
    w.write_tag(3, @pbf.WIRE_LEN)
    w.write_bytes(l)
  }
  w.to_bytes()
}

///|
/// A layer holding just `f`, which is then feature 0.
fn single_feature(
  f : Bytes,
  keys~ : Array[String] = [],
  values~ : Array[@mvt.Value] = [],
) -> @mvt.Layer raise @mvt.MvtError {
  let tile = @mvt.Tile::parse(
    tile_bytes([layer_bytes("l", keys~, values~, features=[f])]),
  )
  tile.layers[0]
}

///|
fn parse_error(tile : Bytes) -> @mvt.MvtError? {
  try @mvt.Tile::parse(tile) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
/// Hand-encoded from vector_tile.proto; the geometry is the polygon of MVT 2.1 §4.3.5.
test "a tile written out byte by byte decodes field by field" {
  let layer = b"\x78\x02\x0a\x01\x61" +
    b"\x12\x13\x08\x05\x12\x02\x00\x06\x18\x03" +
    b"\x22\x09\x09\x06\x0c\x12\x0a\x0c\x18\x2c\x0f" +
    b"\x1a\x01\x6b" +
    b"\x22\x03\x0a\x01\x76" +
    b"\x22\x05\x15\x00\x00\xc0\x3f" +
    b"\x22\x09\x19\x00\x00\x00\x00\x00\x00\xd0\xbf" +
    b"\x22\x0b\x20\xfd\xff\xff\xff\xff\xff\xff\xff\xff\x01" +
    b"\x22\x02\x28\x05" +
    b"\x22\x02\x30\x05" +
    b"\x22\x02\x38\x01" +
    b"\x28\x80\x10"
  let tile = @mvt.Tile::parse(b"\x1a\x50" + layer)
  assert_eq(tile.layers.length(), 1)
  let l = tile.layers[0]
  assert_eq((l.name, l.version, l.extent, l.length()), ("a", 2, 2048, 1))
  assert_eq(l.keys, ["k"])
  assert_eq(l.values, [
    String("v"),
    Float(1.5),
    Double(-0.25),
    Int(-3L),
    UInt(5UL),
    SInt(-3L),
    Bool(true),
  ])
  assert_eq(l.id(0), Some(5UL))
  assert_eq(l.geom_type(0), Polygon)
  assert_eq(l.tag_count(0), 1)
  assert_eq(l.tag(0, 0), ("k", Bool(true)))
  assert_eq(l.load_geometry(0), [[(3, 6), (8, 12), (20, 34), (3, 6)]])
}

///|
test "layer metadata, defaults and duplicate names" {
  let tile = @mvt.Tile::parse(
    tile_bytes([
      layer_bytes("water", version=2, extent=8192),
      layer_bytes("land", extent=256),
      layer_bytes("road", features=[feature_bytes(), feature_bytes()]),
      layer_bytes("road", extent=512),
    ]),
  )
  assert_eq(tile.layers.length(), 4)
  let road = tile.layers[2]
  assert_eq(
    (road.name, road.version, road.extent, road.length()),
    ("road", 1, 4096, 2),
  )
  let water = tile.layer("water").unwrap()
  assert_eq((water.version, water.extent, water.length()), (2, 8192, 0))
  assert_eq(tile.layer("road").unwrap().extent, 512)
  assert_eq(tile.layer("land").unwrap().extent, 256)
  assert_true(tile.layer("missing") is None)
}

///|
test "unknown fields are skipped at every level" {
  let feature = b"\x28\x07" +
    feature_bytes(id=3UL, tags=[0, 0], geometry=[cmd(1, 1), 1, 1])
  let layer = b"\x30\x07\x08\x07" +
    layer_bytes("l", keys=["k"], values=[Int(1L)], features=[feature]) +
    b"\x22\x02\x40\x07"
  let tile = @mvt.Tile::parse(
    b"\x08\x07\x18\x07" + tile_bytes([layer]) + b"\x25\x00\x00\x00\x00",
  )
  assert_eq(tile.layers.length(), 1)
  let l = tile.layers[0]
  assert_eq((l.name, l.length()), ("l", 1))
  assert_eq(l.values, [Int(1L), Null])
  assert_eq(l.id(0), Some(3UL))
  assert_eq(l.tag(0, 0), ("k", Int(1L)))
  assert_eq(l.load_geometry(0), [[(1, 1)]])
}

///|
test "features of one layer keep their own id, type, tags and geometry" {
  let tile = @mvt.Tile::parse(
    tile_bytes([
      layer_bytes("l", keys=["a", "b"], values=[Int(1L), Int(2L)], features=[
        feature_bytes(id=1UL, geom_type=1, tags=[0, 0], geometry=[
          cmd(1, 1),
          1,
          1,
        ]),
        feature_bytes(geom_type=2, geometry=[cmd(1, 1), 2, 2, cmd(2, 1), 3, 3]),
        feature_bytes(id=9UL, tags=[1, 1, 0, 1], geometry=[cmd(1, 1), 7, 7]),
      ]),
    ]),
  )
  let l = tile.layers[0]
  assert_eq(l.length(), 3)
  assert_eq((l.id(0), l.id(1), l.id(2)), (Some(1UL), None, Some(9UL)))
  assert_eq(
    (l.geom_type(0), l.geom_type(1), l.geom_type(2)),
    (Point, LineString, Polygon),
  )
  assert_eq((l.tag_count(0), l.tag_count(1), l.tag_count(2)), (1, 0, 2))
  assert_eq(l.tag(2, 1), ("a", Int(2L)))
  assert_eq(l.property(0, 0), Some(Int(1L)))
  assert_eq(l.property(1, 0), None)
  assert_eq(l.property(2, 0), Some(Int(2L)))
  assert_eq(l.properties(1).length(), 0)
  assert_eq(l.properties(2).to_array(), [("b", Int(2L)), ("a", Int(2L))])
  assert_eq(l.load_geometry(0), [[(1, 1)]])
  assert_eq(l.load_geometry(1), [[(2, 2), (5, 5)]])
  assert_eq(l.load_geometry(2), [[(7, 7)]])
}

///|
test "a feature with no fields has no id, an unknown type and no geometry" {
  let l = single_feature(b"")
  assert_eq(l.length(), 1)
  assert_eq(l.id(0), None)
  assert_eq(l.geom_type(0), Unknown)
  assert_eq(l.tag_count(0), 0)
  assert_eq(l.load_geometry(0), [])
}

///|
test "an id of 0 is an id" {
  assert_eq(single_feature(b"\x08\x00").id(0), Some(0UL))
}

///|
test "feature id, type and every value type" {
  let values : Array[@mvt.Value] = [
    String("東京"),
    Float(1.5),
    Double(-0.25),
    Int(-3L),
    UInt(18446744073709551615UL),
    SInt(-9007199254740993L),
    Bool(true),
    Null,
  ]
  let keys = ["s", "f", "d", "i", "u", "si", "b", "n"]
  let tags = []
  for i in 0..<keys.length() {
    tags.push(i)
    tags.push(i)
  }
  let l = single_feature(
    feature_bytes(id=7UL, geom_type=2, tags~),
    keys~,
    values~,
  )
  assert_eq(l.id(0), Some(7UL))
  assert_eq(l.geom_type(0), LineString)
  let props = l.properties(0)
  assert_eq(props.length(), keys.length())
  for i, k in keys {
    assert_eq(props[k], values[i])
  }
  let anon = single_feature(feature_bytes(geom_type=9))
  assert_eq(anon.id(0), None)
  assert_eq(anon.geom_type(0), Unknown)
  assert_eq(anon.properties(0).length(), 0)
}

///|
test "repeated keys keep the last value" {
  let l = single_feature(feature_bytes(tags=[0, 0, 0, 1]), keys=["k"], values=[
    Int(1L),
    Int(2L),
  ])
  assert_eq(l.properties(0)["k"], Int(2L))
}

///|
/// The tags of the first feature of a layer named with one byte start at offset 9.
test "bad tag indices and odd tag counts fail Tile::parse at the offending index" {
  let cases : Array[(Array[Int32], @mvt.MvtError)] = [
    ([1, 0], IndexOutOfRange(pos=9, 1)),
    ([0, 1], IndexOutOfRange(pos=10, 1)),
    ([0, 5], IndexOutOfRange(pos=10, 5)),
    ([5, 0, 0, 0], IndexOutOfRange(pos=9, 5)),
    ([0, 5, 0, 0], IndexOutOfRange(pos=10, 5)),
    ([3, 0, 3, 0], IndexOutOfRange(pos=9, 3)),
    ([0, 4, 0, 4], IndexOutOfRange(pos=10, 4)),
    ([7, 8], IndexOutOfRange(pos=9, 7)),
    ([-1, 0], IndexOutOfRange(pos=9, 2147483647)),
    ([0, -1], IndexOutOfRange(pos=10, 2147483647)),
    ([0, 0, 0], OddTagCount(pos=11)),
  ]
  for c in cases {
    let (tags, err) = c
    let tile = tile_bytes([
      layer_bytes("l", keys=["k"], values=[Bool(true)], features=[
        feature_bytes(tags~),
      ]),
    ])
    assert_eq(parse_error(tile), Some(err))
  }
}

///|
test "the first odd tag count of a layer is the one reported" {
  let tile = tile_bytes([
    layer_bytes("l", keys=["k"], values=[Bool(true)], features=[
      feature_bytes(tags=[0]),
      feature_bytes(tags=[0, 0, 0]),
    ]),
  ])
  assert_eq(parse_error(tile), Some(OddTagCount(pos=9)))
}

///|
test "points, lines and closed polygons decode like loadGeometry" {
  // MultiPoint: one ring per MoveTo point.
  let mp = single_feature(
    feature_bytes(geom_type=1, geometry=[cmd(1, 2), 5, 7, 3, 2]),
  )
  assert_eq(mp.load_geometry(0), [[(5, 7)], [(8, 9)]])
  let line = single_feature(
    feature_bytes(geom_type=2, geometry=[cmd(1, 1), 2, 2, cmd(2, 2), 0, 8, 8, 0]),
  )
  assert_eq(line.load_geometry(0), [[(2, 2), (2, 10), (10, 10)]])
  // Polygon with a hole; ClosePath repeats the first point of each ring.
  let poly = single_feature(
    feature_bytes(geometry=[
      cmd(1, 1),
      0,
      0,
      cmd(2, 2),
      10,
      0,
      0,
      10,
      cmd(7, 1),
      cmd(1, 1),
      -8,
      -2,
      cmd(2, 2),
      1,
      0,
      0,
      1,
      cmd(7, 1),
    ]),
  )
  assert_eq(poly.geom_type(0), Polygon)
  assert_eq(mp.geom_type(0), Point)
  assert_eq(poly.load_geometry(0), [
    [(0, 0), (10, 0), (10, 10), (0, 0)],
    [(2, 8), (3, 8), (3, 9), (2, 8)],
  ])
}

///|
test "parameters at the ends of the Int32 range decode exactly" {
  let line = single_feature(
    feature_bytes(geom_type=2, geometry=[
      cmd(1, 1),
      2147483647,
      -2147483648,
      cmd(2, 2),
      -2147483647,
      2147483647,
      -2147483648,
      0,
    ]),
  )
  assert_eq(line.load_geometry(0), [
    [(2147483647, -2147483648), (0, -1), (-2147483648, -1)],
  ])
}

///|
test "decode_geometry replaces the buffer contents on reuse" {
  let g = @mvt.Geometry::new()
  let a = single_feature(
    feature_bytes(geometry=[cmd(1, 1), 1, 1, cmd(2, 1), 1, 1]),
  )
  let b = single_feature(feature_bytes(geom_type=1, geometry=[cmd(1, 1), 4, 4]))
  assert_true(a.decode_geometry(0, g))
  assert_eq(
    (g.num_points(), g.num_rings(), g.ring_start(0), g.ring_ends[0]),
    (2, 1, 0, 2),
  )
  assert_true(b.decode_geometry(0, g))
  assert_eq(g.coords, [4, 4])
  assert_eq(g.ring_ends, [1])
  assert_true(single_feature(feature_bytes()).decode_geometry(0, g))
  assert_eq((g.num_points(), g.num_rings(), g.error()), (0, 0, None))
}

///|
fn geometry_error(l : @mvt.Layer) -> @mvt.MvtError? {
  try l.load_geometry(0) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
/// Parameters cut short fail the count bound before any read runs past the
/// end. The geometry of a feature holding nothing else starts at offset 11.
test "invalid command streams fail at the command without runaway loops" {
  let cases : Array[(String, Array[Int32], @mvt.MvtError)] = [
    ("unknown command", [cmd(3, 0)], InvalidCommand(pos=11, 3)),
    ("LineTo before MoveTo", [cmd(2, 1), 1, 1], InvalidCommand(pos=11, 10)),
    (
      "ClosePath count 2",
      [cmd(1, 1), 0, 0, cmd(7, 2)],
      InvalidCommand(pos=14, 23),
    ),
    (
      "ClosePath count far above 1",
      [cmd(1, 1), 0, 0, cmd(7, 100000000)],
      InvalidCommand(pos=14, 800000007),
    ),
    (
      "count larger than the remaining bytes",
      [cmd(1, 0x1fffffff), 1, 1],
      InvalidCommand(pos=11, -7),
    ),
    ("truncated parameters", [cmd(1, 1), 3], InvalidCommand(pos=11, 9)),
  ]
  let g = @mvt.Geometry::new()
  for c in cases {
    let (name, geometry, err) = c
    let l = single_feature(feature_bytes(geometry~))
    assert_false(l.decode_geometry(0, g), msg=name)
    assert_eq(g.error(), Some(err), msg=name)
    assert_eq(geometry_error(l), Some(err), msg=name)
  }
}

///|
test "a varint cut off inside the geometry is Malformed, and the next decode clears it" {
  let l = single_feature(b"\x18\x03\x22\x03\x09\x80\x80")
  let g = @mvt.Geometry::new()
  assert_false(l.decode_geometry(0, g))
  assert_eq(g.error(), Some(Malformed(UnexpectedEof(pos=14))))
  assert_eq(geometry_error(l), Some(Malformed(UnexpectedEof(pos=14))))
  let ok = single_feature(feature_bytes(geometry=[cmd(1, 1), 4, 4]))
  assert_true(ok.decode_geometry(0, g))
  assert_eq((g.coords, g.ring_ends, g.error()), ([4, 4], [1], None))
}

///|
test "ClosePath before any MoveTo adds nothing" {
  let l = single_feature(feature_bytes(geometry=[cmd(7, 1)]))
  assert_eq(l.load_geometry(0), [])
  let later = single_feature(
    feature_bytes(geometry=[cmd(7, 1), cmd(1, 1), 2, 3]),
  )
  assert_eq(later.load_geometry(0), [[(2, 3)]])
}

///|
test "malformed tile bytes are reported with the pbf error, not panicked on" {
  let cases : Array[(Bytes, @pbf.PbfError)] = [
    (b"\x1a\x7f\x00", LengthOutOfRange(pos=1, 127)),
    (b"\x1a\x02\x0f\x00", UnsupportedWireType(pos=2, 7)),
    (b"\x1a", UnexpectedEof(pos=1)),
    (b"\x1a\x02\x12\x05", LengthOutOfRange(pos=3, 5)),
  ]
  for c in cases {
    assert_eq(parse_error(c.0), Some(Malformed(c.1)))
  }
}

///|
test "a layer that fails to read is Malformed even if its tags were bad too" {
  let layer = layer_bytes("l", features=[feature_bytes(tags=[5, 0, 0])]) +
    b"\x1a\x05"
  assert_eq(
    parse_error(tile_bytes([layer])),
    Some(Malformed(LengthOutOfRange(pos=17, 5))),
  )
}

///|
test "key_index and property read single values without building a map" {
  let l = single_feature(
    feature_bytes(tags=[0, 0, 1, 1, 0, 2]),
    keys=["a", "b"],
    values=[Int(1L), String("x"), Int(3L)],
  )
  let a = l.key_index("a").unwrap()
  assert_eq(l.property(0, a), Some(Int(3L)))
  assert_eq(l.property(0, l.key_index("b").unwrap()), Some(String("x")))
  assert_eq(l.key_index("missing"), None)
  let other = single_feature(feature_bytes(tags=[1, 0]), keys=["a", "b"], values=[
    Int(1L),
    String("x"),
  ])
  assert_eq(other.property(0, 0), None)
  assert_eq(other.property(0, 1), Some(Int(1L)))
}

///|
test "MvtError::message names the problem and its position" {
  assert_eq(
    @mvt.Malformed(UnexpectedEof(pos=7)).message(),
    "malformed protobuf at 7: unexpected end",
  )
  assert_eq(
    @mvt.Malformed(VarintTooLong(pos=5)).message(),
    "malformed protobuf at 5: varint too long",
  )
  assert_eq(
    @mvt.Malformed(UnsupportedWireType(pos=6, 3)).message(),
    "malformed protobuf at 6: unsupported wire type",
  )
  assert_eq(
    @mvt.Malformed(LengthOutOfRange(pos=2, 99)).message(),
    "malformed protobuf at 2: length out of range",
  )
  assert_eq(
    @mvt.InvalidCommand(pos=4, 5).message(),
    "invalid geometry command 5 at 4",
  )
  assert_eq(
    @mvt.IndexOutOfRange(pos=1, 9).message(),
    "tag index 9 out of range at 1",
  )
  assert_eq(@mvt.OddTagCount(pos=3).message(), "odd tag count at 3")
}

///|
test "tag_count and tag list a feature's tags in order, repeats included" {
  let l = single_feature(
    feature_bytes(tags=[1, 0, 0, 1, 1, 1]),
    keys=["a", "b"],
    values=[Int(1L), String("x")],
  )
  assert_eq(l.tag_count(0), 3)
  assert_eq(l.tag(0, 0), ("b", Int(1L)))
  assert_eq(l.tag(0, 1), ("a", String("x")))
  assert_eq(l.tag(0, 2), ("b", String("x")))
}

///|
test "a layer extent below 1 reads as the default" {
  let tile = @mvt.Tile::parse(
    tile_bytes([
      layer_bytes("l", extent=0),
      layer_bytes("l", extent=1),
      layer_bytes("l", extent=-1),
    ]),
  )
  assert_eq(tile.layers.map(l => l.extent), [4096, 1, 4096])
}
