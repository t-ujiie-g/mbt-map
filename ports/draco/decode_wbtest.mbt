///|
fn buffer_of(bytes : Array[Int32]) -> Buffer {
  let b = Buffer::new(
    FixedArray::makei(bytes.length(), i => bytes[i].to_byte()),
    0,
    bytes.length(),
  )
  b.version = bitstream(2, 2)
  b
}

///|
test "Buffer::varint: at most five bytes, mod 2^32" {
  assert_eq(buffer_of([0xac, 0x02]).varint(), 300)
  assert_eq(buffer_of([0xff, 0xff, 0xff, 0xff, 0x7f]).varint(), -1)
  let long = buffer_of([0x80, 0x80, 0x80, 0x80, 0x80, 0x01])
  let _ = long.varint()
  assert_true(long.failed)
  let short = buffer_of([0x80])
  let _ = short.varint()
  assert_true(short.failed)
  assert_eq(
    buffer_of([0x81, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x01]).varint64(),
    0x8000000000000001UL,
  )
}

///|
test "Buffer: reads fail without moving, bits past the end read as 0" {
  let b = buffer_of([1, 2, 3])
  assert_eq(b.u16(), 0x201)
  let _ = b.u32()
  assert_true(b.failed)
  assert_eq(b.pos, 2)
  let _ = b.start_bits(false)
  assert_eq(b.bits(8), 3)
  assert_eq(b.bits(4), 0)
  b.end_bits()
  assert_eq(b.pos, 3)
}

///|
test "decode_symbols: unknown schemes, empty tables, bad streams and bit lengths outside 1 to 18 fail" {
  let out = FixedArray::make(4, 0)
  assert_true(decode_symbols(0, 1, buffer_of([]), out))
  assert_false(decode_symbols(1, 1, buffer_of([2]), out))
  assert_false(decode_symbols(1, 1, buffer_of([1]), out))
  assert_false(decode_symbols(1, 1, buffer_of([1, 19]), out))
  assert_false(decode_symbols(1, 1, buffer_of([1, 0, 1, 1, 0x40, 1, 0]), out))
  assert_true(decode_symbols(1, 1, buffer_of([1, 1, 1, 1, 0x40, 1, 0]), out))
  assert_true(
    decode_symbols(1, 1, buffer_of([1, 18, 1, 2, 0, 0x40, 1, 0]), out),
  )
  assert_false(decode_symbols(1, 1, buffer_of([1, 1, 0]), out))
  assert_false(decode_symbols(1, 1, buffer_of([1, 1, 1, 1, 0x40, 0]), out))
  assert_false(decode_symbols(1, 1, buffer_of([0, 0]), out))
}

///|
test "SymbolDecoder: a one-symbol table decodes that symbol" {
  let b = buffer_of([1, 1, 0x40, 1, 0x00])
  let d = SymbolDecoder::new(b.data, 2)
  assert_true(d.create(b))
  assert_eq(d.num_symbols, 1)
  assert_true(d.start(b))
  assert_eq(d.symbol(), 0)
}

///|
test "BitDecoder::start: sizes past the buffer and bad state bytes fail" {
  let d = BitDecoder::new([])
  assert_false(d.start(buffer_of([0, 5, 0])))
  assert_false(d.start(buffer_of([0, 1, 0xc0])))
  assert_false(d.start(buffer_of([0, 0])))
  assert_true(d.start(buffer_of([128, 1, 0x00])))
}

///|
test "int_sqrt: floor of the square root" {
  assert_eq(int_sqrt(0), 0)
  assert_eq(int_sqrt(1), 1)
  assert_eq(int_sqrt(3), 1)
  assert_eq(int_sqrt(15), 3)
  assert_eq(int_sqrt(16), 4)
  assert_eq(int_sqrt(0xffffffffffffffffUL), 0xffffffffUL)
}

///|
test "Toolbox::set_bits: 2 to 30 bits" {
  let tb = Toolbox::new()
  assert_false(tb.set_bits(1))
  assert_false(tb.set_bits(31))
  assert_true(tb.set_bits(2))
  assert_true(tb.set_bits(30))
  assert_eq(tb.max_quantized, 0x3fffffff)
  assert_true(tb.set_bits(8))
  assert_eq((tb.max_quantized, tb.max_value, tb.center), (255, 254, 127))
}

///|
test "Transform::set_max_quantized: odd values only" {
  let t = Transform::new(TRANSFORM_OCTAHEDRON)
  assert_false(t.set_max_quantized(256))
  assert_false(t.set_max_quantized(-1))
  assert_true(t.set_max_quantized(255))
  assert_eq(t.bits(), 8)
}

///|
test "to_int_or_min: NaN and out of range give INT_MIN" {
  assert_eq(to_int_or_min(0.0 / 0.0), -2147483648)
  assert_eq(to_int_or_min(3.0e9), -2147483648)
  assert_eq(to_int_or_min(2147483648.0), -2147483648)
  assert_eq(to_int_or_min(2147483647.0), 2147483647)
  assert_eq(to_int_or_min(-2147483649.0), -2147483648)
  assert_eq(to_int_or_min(-7.0), -7)
}

///|
test "Names::add: one name per parent" {
  let data : FixedArray[Byte] = [b'a', b'b', b'a']
  let names : Names = {
    parent: [],
    start: [],
    len: [],
    slots: FixedArray::make(2, -1),
  }
  assert_true(names.add(data, 0, 0, 1))
  assert_true(names.add(data, 0, 1, 1))
  assert_false(names.add(data, 0, 2, 1))
  assert_true(names.add(data, 1, 2, 1))
}

///|
test "bitstream: the major version above the minor's eight bits" {
  assert_eq(bitstream(2, 3), 0x203)
}

///|
test "Buffer::has: no bytes fit at an empty buffer's end, nothing a negative count or size" {
  let empty = buffer_of([])
  assert_true(empty.has(0))
  assert_false(empty.failed)
  assert_false(empty.has(1))
  assert_true(empty.failed)
  assert_false(Buffer::new([], 0, -1).has(0))
  assert_false(buffer_of([1, 2]).has(-1))
}

///|
test "DracoMesh::attribute: the first attribute of a unique id" {
  let attribute = fn(
    unique_id : Int32,
    attribute_type : Int32,
  ) -> DracoAttribute {
    {
      unique_id,
      attribute_type,
      data_type: DT_UINT8,
      num_components: 1,
      normalized: false,
      data: [],
    }
  }
  let mesh : DracoMesh = {
    indices: [],
    num_points: 0,
    attributes: [attribute(4, 0), attribute(7, 1), attribute(7, 2)],
  }
  assert_eq(mesh.attribute(7).map(a => a.attribute_type), Some(1))
  assert_eq(mesh.attribute(4).map(a => a.attribute_type), Some(0))
  assert_true(mesh.attribute(5) is None)
}

///|
test "decode_metadata: skips entries and sub-metadata to the end" {
  let b = buffer_of([0, 1, 1, 97, 1, 7, 1, 1, 115, 0, 0, 9])
  assert_true(decode_metadata(b))
  assert_eq(b.pos, 11)
  let with_attribute = buffer_of([1, 5, 0, 0, 0, 0, 9])
  assert_true(decode_metadata(with_attribute))
  assert_eq(with_attribute.pos, 6)
}

///|
test "decode_metadata: refuses empty values, and names, values and sub-metadata counts past the end" {
  assert_false(decode_metadata(buffer_of([0, 1, 1, 97, 0, 0])))
  assert_false(decode_metadata(buffer_of([0, 1, 1, 97, 2, 7])))
  assert_false(decode_metadata(buffer_of([0, 1, 5, 97, 1, 7, 0])))
  assert_false(decode_metadata(buffer_of([0, 0, 3, 0, 0])))
  assert_false(decode_metadata(buffer_of([1, 5, 0, 0])))
}

///|
test "decode_metadata: refuses a sub-metadata name twice under one parent" {
  assert_false(decode_metadata(buffer_of([0, 0, 2, 1, 97, 0, 0, 1, 97, 0, 0])))
  assert_true(decode_metadata(buffer_of([0, 0, 2, 1, 97, 0, 0, 1, 98, 0, 0])))
  assert_true(decode_metadata(buffer_of([0, 0, 1, 1, 97, 0, 1, 1, 97, 0, 0])))
}

///|
/// A geometry metadata whose sub-metadata nest `depth` deep.
fn nested_metadata(depth : Int32) -> Buffer {
  let bytes = [0, 0]
  for _ in 0..<depth {
    bytes.append([1, 1, 97, 0])
  }
  bytes.push(0)
  buffer_of(bytes)
}

///|
test "decode_metadata: sub-metadata nest 1001 deep at most" {
  assert_true(decode_metadata(nested_metadata(1001)))
  assert_false(decode_metadata(nested_metadata(1002)))
}

///|
fn decoder_of(bytes : Array[Int32]) -> Decoder {
  {
    b: buffer_of(bytes),
    faces: [],
    num_points: 0,
    attributes: [],
    decoders: [],
    att_to_decoder: [],
    eb: None,
    kd: false,
  }
}

///|
test "Decoder::decode_sequential: compressed indices are differences with their sign in the low bit" {
  let d = decoder_of([2, 6, 0, 1, 1, 3, 7, 1, 0x40, 1, 0x00])
  assert_true(d.decode_sequential())
  assert_eq(d.faces, [1, 2, 3, 4, 5, 6])
  assert_eq(d.num_points, 6)
  assert_false(
    decoder_of([2, 6, 0, 1, 1, 4, 11, 1, 0x40, 1, 0x00]).decode_sequential(),
  )
}

///|
/// The faces of a sequential connectivity that is read to its last byte.
fn sequential_faces(
  bytes : Array[Int32],
  version~ : Int32 = bitstream(2, 2),
) -> FixedArray[Int32]? {
  let d = decoder_of(bytes)
  d.b.version = version
  if d.decode_sequential() && d.b.remaining() == 0 {
    Some(d.faces)
  } else {
    None
  }
}

///|
test "Decoder::decode_sequential: raw indices take one, two or four bytes, or a varint, by the number of points" {
  assert_eq(
    sequential_faces([1, 0xff, 0x01, 1, 0xfe, 0x01, 0x02]),
    Some([254, 1, 2]),
  )
  assert_eq(
    sequential_faces([1, 0x80, 0x02, 1, 0x34, 0x12, 1, 0, 2, 0]),
    Some([0x1234, 1, 2]),
  )
  assert_eq(
    sequential_faces([1, 0x80, 0x80, 0x04, 1, 0xac, 0x02, 1, 2]),
    Some([300, 1, 2]),
  )
  assert_eq(
    sequential_faces([
      1, 0x80, 0x80, 0x80, 0x01, 1, 0x80, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0,
    ]),
    Some([128, 1, 2]),
  )
  assert_eq(
    sequential_faces(
      [1, 0, 0, 0, 0, 0, 1, 0, 1, 0xac, 0x02, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0],
      version=bitstream(2, 1),
    ),
    Some([0x2ac, 1, 2]),
  )
}

///|
test "Decoder::decode_sequential: refuses more faces than the bytes left hold and points past MAX_POINTS" {
  assert_true(sequential_faces([2, 3, 1, 0, 1, 2, 0]) is None)
  let indices = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  assert_eq(
    sequential_faces([1, 0x80, 0x80, 0x80, 0x02] + indices),
    Some([0, 0, 0]),
  )
  assert_true(sequential_faces([1, 0x81, 0x80, 0x80, 0x02] + indices) is None)
}

///|
fn attribute_of(data_type : Int32, num_components : Int32) -> Attribute {
  {
    att_type: ATTRIBUTE_POSITION,
    data_type,
    num_components,
    normalized: false,
    unique_id: 0,
    values: [],
    size: 0,
    map: Some([]),
    portable: None,
    portable_components: 0,
  }
}

///|
test "Attribute::reset: zero to MAX_POINTS entries, with the identity mapping" {
  let a = attribute_of(DT_INT16, 2)
  assert_true(a.reset(3))
  assert_eq((a.size, a.values.length()), (3, 12))
  assert_true(a.map is None)
  assert_true(a.reset(0))
  assert_eq((a.size, a.values.length()), (0, 0))
  assert_false(a.reset(-1))
  let bytes = attribute_of(DT_UINT8, 1)
  assert_true(bytes.reset(MAX_POINTS.to_int64()))
  assert_eq(bytes.size, MAX_POINTS)
  assert_false(bytes.reset(MAX_POINTS.to_int64() + 1))
}

///|
/// What `decode_integer_values` gives for `points` points of a `SEQUENTIAL_INTEGER` attribute of
/// one int32 component read from `bytes`; None when it fails.
fn integer_values(bytes : Array[Int32], points : Int32) -> FixedArray[Int32]? {
  let d = decoder_of(bytes)
  d.attributes.push(attribute_of(DT_INT32, 1))
  let sd : SequentialDecoder = {
    kind: SEQUENTIAL_INTEGER,
    att: 0,
    min_values: [],
    range: 0.0,
    bits: -1,
  }
  if d.decode_integer_values(sd, Array::makei(points, i => i)) {
    d.attributes[0].portable
  } else {
    None
  }
}

///|
test "Decoder::decode_integer_values: raw values of up to four bytes, their sign in the low bit" {
  assert_eq(
    integer_values([0xfe, 0, 2, 5, 0, 4, 0, 1, 2], 3),
    Some([-3, 2, -257]),
  )
  assert_eq(
    integer_values([0xfe, 0, 4, 0xfe, 0xff, 0xff, 0xff], 1),
    Some([0x7fffffff]),
  )
  assert_true(integer_values([0xfe, 0, 5, 2, 0, 0, 0, 0], 1) is None)
  assert_true(integer_values([0xfe, 0, 2, 5, 0, 4], 2) is None)
  assert_true(integer_values([0xfe, 0, 1], 0) is None)
}

///|
test "Decoder::decode_integer_values: prediction methods -2 to 6, transforms -1 to 3" {
  let range = [0, 0, 0, 0, 9, 0, 0, 0]
  assert_eq(integer_values([6, 1, 0, 1, 2] + range, 1), Some([1]))
  assert_true(integer_values([7, 1, 0, 1, 2] + range, 1) is None)
  assert_true(integer_values([0xfd, 1, 0, 1, 2] + range, 1) is None)
  assert_eq(integer_values([0, 3, 0, 1, 2], 1), Some([1]))
  assert_true(integer_values([0, 4, 0, 1, 2], 1) is None)
  assert_eq(integer_values([0, 0xff, 0, 1, 2], 1), Some([1]))
  assert_true(integer_values([0, 0xfe, 0, 1, 2], 1) is None)
}

///|
test "Decoder::decode_integer_values: differences from the entry before, wrapped into the transform's range" {
  assert_eq(
    integer_values([0, 1, 0, 1, 6, 6, 5, 0, 0, 0, 0, 4, 0, 0, 0], 3),
    Some([3, 1, 3]),
  )
}

///|
test "Parent::position: a point's three values through the mapping, false outside either" {
  let parent : Parent = {
    values: [1, 2, 3, 4, 5, 6],
    map: Some([1, 0, 2, -1]),
  }
  let out = FixedArray::make(3, 0L)
  assert_true(parent.position(0, out))
  assert_eq(out, [4, 5, 6])
  assert_true(parent.position(1, out))
  assert_eq(out, [1, 2, 3])
  assert_false(parent.position(2, out))
  assert_false(parent.position(3, out))
  assert_false(parent.position(4, out))
  assert_false(parent.position(-1, out))
  let identity : Parent = { values: [1, 2, 3, 4, 5, 6], map: None, }
  assert_true(identity.position(1, out))
  assert_eq(out, [4, 5, 6])
  assert_false(identity.position(2, out))
  assert_false(identity.position(-1, out))
}

///|
test "sat_abs_sum: the sum of the absolute values, INT64_MAX past it" {
  assert_eq(sat_abs_sum(-3, 4, -5), 12)
  assert_eq(sat_abs_sum(0x7fffffffffffffff, -1, 0), 0x7fffffffffffffff)
  assert_eq(sat_abs_sum(0x7ffffffffffffffe, 1, 0), 0x7fffffffffffffff)
}
