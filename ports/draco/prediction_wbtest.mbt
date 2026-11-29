///|
fn scheme_of(predictor : Int32, transform : Int32, table : Table?) -> Scheme {
  Scheme::new(
    predictor,
    Transform::new(transform),
    table,
    EncodingData::new(),
    [],
  )
}

///|
/// A started bit decoder whose state never changes: every bit is `bit`.
fn stuck_bits(bit : Bool) -> BitDecoder {
  let d = BitDecoder::new([])
  d.prob_zero = if bit { 1 } else { 0 }
  d
}

///|
test "Scheme::decode_orientations: a stuck decoder's bits are filled in, each zero bit turning the orientation" {
  let s = scheme_of(PREDICTION_TEX_COORDS_PORTABLE, TRANSFORM_WRAP, None)
  s.decode_orientations(stuck_bits(false), 5, 5)
  assert_eq(s.orientations, [false, true, false, true, false])
  s.decode_orientations(stuck_bits(true), 5, 5)
  assert_eq(s.orientations, [true, true, true, true, true])
}

///|
test "Scheme::decode_orientations: only the last `keep` are kept, popped from the last" {
  let s = scheme_of(PREDICTION_TEX_COORDS_PORTABLE, TRANSFORM_WRAP, None)
  s.decode_orientations(stuck_bits(false), 5, 2)
  assert_eq(s.orientations, [true, false])
  assert_eq(s.pop_orientation(), Some(false))
  assert_eq(s.pop_orientation(), Some(true))
  assert_true(s.pop_orientation() is None)
  assert_eq(s.orientations_left, 2)
}

///|
test "Scheme::decode_orientations: agrees with turning at every zero bit of a stream" {
  let b = buffer_of([0x80, 6, 0x9c, 0x3a, 0xf1, 0x12, 0x34, 0x85])
  let d = BitDecoder::new(b.data)
  let reference = BitDecoder::new(b.data)
  assert_true(d.start(b.copy()) && reference.start(b))
  let s = scheme_of(PREDICTION_TEX_COORDS_PORTABLE, TRANSFORM_WRAP, None)
  s.decode_orientations(d, 200, 200)
  let expected = FixedArray::make(200, false)
  let mut last = true
  let mut zeros = 0
  for i in 0..<200 {
    if !reference.bit() {
      last = !last
      zeros += 1
    }
    expected[i] = last
  }
  assert_eq(s.orientations, expected)
  assert_true(zeros > 0 && zeros < 200)
}

///|
test "Scheme::decode_data: no more crease flags than the table has corners" {
  let range = [0, 0, 0, 0, 9, 0, 0, 0]
  let constrained = fn(bytes : Array[Int32]) {
    let s = scheme_of(
      PREDICTION_CONSTRAINED_MULTI_PARALLELOGRAM,
      TRANSFORM_WRAP,
      Some(Main(CornerTable::new(1))),
    )
    if s.decode_data(buffer_of(bytes)) {
      Some(s.crease[1])
    } else {
      None
    }
  }
  assert_eq(
    constrained([0, 3, 1, 1, 0x00, 0, 0] + range),
    Some([true, true, true]),
  )
  assert_eq(
    constrained([0, 3, 0, 1, 0x00, 0, 0] + range),
    Some([false, false, false]),
  )
  assert_true(constrained([0, 4, 1, 1, 0x00, 0, 0] + range) is None)
  assert_true(constrained([0, 3, 1, 1, 0x00, 0, 0]) is None)
  let no_table = scheme_of(
    PREDICTION_CONSTRAINED_MULTI_PARALLELOGRAM,
    TRANSFORM_WRAP,
    None,
  )
  assert_false(
    no_table.decode_data(buffer_of([1, 0, 1, 0x00, 0, 0, 0] + range)),
  )
}

///|
test "Scheme::decode_data: the tex coords schemes refuse no, negative and more orientations than corners" {
  let range = [0, 0, 0, 0, 9, 0, 0, 0]
  let bits = [0, 1, 0x00]
  let decode = fn(predictor : Int32, bytes : Array[Int32]) {
    let table = Some(Main(CornerTable::new(1)))
    scheme_of(predictor, TRANSFORM_WRAP, table).decode_data(buffer_of(bytes))
  }
  assert_true(decode(PREDICTION_TEX_COORDS_DEPRECATED, [3] + bits + range))
  assert_false(decode(PREDICTION_TEX_COORDS_DEPRECATED, [4] + bits + range))
  assert_false(decode(PREDICTION_TEX_COORDS_DEPRECATED, [0] + bits + range))
  assert_true(
    decode(PREDICTION_TEX_COORDS_PORTABLE, [2, 0, 0, 0] + bits + range),
  )
  assert_false(
    decode(
      PREDICTION_TEX_COORDS_PORTABLE,
      [0xff, 0xff, 0xff, 0xff] + bits + range,
    ),
  )
  assert_false(decode(PREDICTION_TEX_COORDS_PORTABLE, [2, 0, 0, 0] + range))
}

///|
test "Scheme::decode_data: the geometric normal scheme's prediction mode of 0 or 1 before bitstream 2.2" {
  let mode = fn(bytes : Array[Int32], version : Int32) {
    let s = scheme_of(PREDICTION_GEOMETRIC_NORMAL, TRANSFORM_OCTAHEDRON, None)
    let b = buffer_of(bytes)
    b.version = version
    if s.decode_data(b) {
      Some(s.normal_mode)
    } else {
      None
    }
  }
  let old = bitstream(2, 1)
  assert_eq(
    mode([255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0x00], old),
    Some(0),
  )
  assert_eq(
    mode([255, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0x00], old),
    Some(1),
  )
  assert_true(
    mode([255, 0, 0, 0, 0, 0, 0, 0, 2, 0, 1, 0, 0, 0, 0x00], old) is None,
  )
  assert_eq(mode([255, 0, 0, 0, 0, 1, 0x00], bitstream(2, 2)), Some(1))
  assert_true(mode([255, 0, 0, 0], bitstream(2, 2)) is None)
}
