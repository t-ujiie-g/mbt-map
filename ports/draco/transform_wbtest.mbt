///|
/// A toolbox of 8 bits: values 0 to 254 around the center 127.
fn toolbox8() -> Toolbox {
  let tb = Toolbox::new()
  let _ = tb.set_bits(8)
  tb
}

///|
test "Toolbox::canonicalize_coords: the corners become the far corner, each edge's second half its first" {
  let tb = toolbox8()
  let canonical = fn(s : Int32, t : Int32) {
    let out = FixedArray::make(2, 0)
    tb.canonicalize_coords(s, t, out)
    (out[0], out[1])
  }
  assert_eq(canonical(0, 0), (254, 254))
  assert_eq(canonical(0, 254), (254, 254))
  assert_eq(canonical(254, 0), (254, 254))
  assert_eq(canonical(0, 200), (0, 54))
  assert_eq(canonical(254, 50), (254, 204))
  assert_eq(canonical(50, 254), (204, 254))
  assert_eq(canonical(200, 0), (54, 0))
  assert_eq(canonical(0, 100), (0, 100))
  assert_eq(canonical(254, 200), (254, 200))
  assert_eq(canonical(10, 20), (10, 20))
}

///|
test "Toolbox::vector_to_coords: the right hemisphere around the center, the left towards the corners" {
  let tb = toolbox8()
  let coords = fn(v : FixedArray[Int32]) {
    let out = FixedArray::make(2, 0)
    tb.vector_to_coords(v, out)
    (out[0], out[1])
  }
  assert_eq(coords([0, 3, -5]), (130, 122))
  assert_eq(coords([100, 20, 7]), (147, 134))
  assert_eq(coords([-10, -3, 5]), (5, 251))
  assert_eq(coords([-10, 3, -5]), (249, 3))
}

///|
test "Toolbox::invert_diamond: mirrors a point in its quadrant's edge of the diamond" {
  let tb = toolbox8()
  let inverted = fn(s : Int32, t : Int32) {
    let v : FixedArray[Int32] = [s, t]
    tb.invert_diamond(v, 0)
    (v[0], v[1])
  }
  assert_eq(inverted(100, 100), (27, 27))
  assert_eq(inverted(-100, -100), (-27, -27))
  assert_eq(inverted(100, -100), (27, -27))
  assert_eq(inverted(-100, 100), (-27, 27))
  assert_eq(inverted(0, 100), (27, 127))
  assert_eq(inverted(100, 0), (127, 27))
  assert_eq(inverted(0, -100), (-27, -127))
  assert_eq(inverted(27, 27), (100, 100))
}

///|
/// What an octahedron or canonicalized transform of 8 bits makes of a prediction and a correction.
fn octahedral(
  kind : Int32,
  pred : (Int32, Int32),
  corr : (Int32, Int32),
) -> (Int32, Int32) {
  let t = Transform::new(kind)
  let _ = t.set_max_quantized(255)
  let out = FixedArray::make(2, 0)
  t.compute([pred.0, pred.1], 0, [corr.0, corr.1], 0, out, 0)
  (out[0], out[1])
}

///|
test "Transform::compute: an octahedron correction is added around the center, mod the quantized range" {
  assert_eq(octahedral(TRANSFORM_OCTAHEDRON, (130, 120), (5, 9)), (135, 129))
  assert_eq(octahedral(TRANSFORM_OCTAHEDRON, (227, 127), (100, 0)), (72, 127))
  assert_eq(octahedral(TRANSFORM_OCTAHEDRON, (27, 127), (-100, 0)), (182, 127))
}

///|
test "Transform::compute: a prediction outside the diamond is corrected mirrored" {
  assert_eq(octahedral(TRANSFORM_OCTAHEDRON, (227, 227), (1, 2)), (225, 226))
}

///|
test "Transform::compute: a canonicalized correction is in the frame that turns the prediction to the bottom left" {
  let canonicalized = fn(pred : (Int32, Int32)) {
    octahedral(TRANSFORM_CANONICALIZED, pred, (3, 4))
  }
  assert_eq(canonicalized((127, 127)), (130, 131))
  assert_eq(canonicalized((122, 122)), (125, 126))
  assert_eq(canonicalized((122, 127)), (125, 131))
  assert_eq(canonicalized((127, 128)), (131, 125))
  assert_eq(canonicalized((122, 128)), (126, 125))
  assert_eq(canonicalized((127, 122)), (123, 125))
  assert_eq(canonicalized((132, 122)), (128, 125))
  assert_eq(canonicalized((128, 127)), (125, 123))
  assert_eq(canonicalized((132, 132)), (129, 128))
}

///|
test "Transform::decode_data: a wrap transform's range of less than 2^31 - 1 values, its ends in order" {
  let wrap = fn(bytes : Array[Int32]) {
    let t = Transform::new(TRANSFORM_WRAP)
    if t.decode_data(buffer_of(bytes)) {
      Some((t.min_value, t.max_value, t.max_dif))
    } else {
      None
    }
  }
  assert_eq(wrap([0xfe, 0xff, 0xff, 0xff, 5, 0, 0, 0]), Some((-2, 5, 8)))
  assert_eq(wrap([4, 0, 0, 0, 4, 0, 0, 0]), Some((4, 4, 1)))
  assert_true(wrap([5, 0, 0, 0, 4, 0, 0, 0]) is None)
  assert_true(wrap([]) is None)
  assert_true(wrap([0, 0, 0, 0, 5, 0, 0]) is None)
  assert_eq(
    wrap([0, 0, 0, 0, 0xfe, 0xff, 0xff, 0x7f]),
    Some((0, 0x7ffffffe, 0x7fffffff)),
  )
  assert_true(wrap([0, 0, 0, 0, 0xff, 0xff, 0xff, 0x7f]) is None)
}

///|
test "Transform::decode_data: an octahedron transform's quantized maximum, with a center before bitstream 2.2" {
  let t = Transform::new(TRANSFORM_OCTAHEDRON)
  let b = buffer_of([0xff, 0, 0, 0, 9])
  assert_true(t.decode_data(b))
  assert_eq((t.bits(), b.pos), (8, 4))
  let old = buffer_of([0xff, 0x03, 0, 0, 0, 0, 0, 0, 9])
  old.version = bitstream(2, 1)
  assert_true(t.decode_data(old))
  assert_eq((t.bits(), old.pos), (10, 8))
  assert_false(t.decode_data(buffer_of([0xfe, 0, 0, 0])))
  assert_false(t.decode_data(buffer_of([0xff, 0, 0])))
  let cut = buffer_of([0xff, 0, 0, 0, 0, 0, 0])
  cut.version = bitstream(2, 1)
  assert_false(t.decode_data(cut))
}
