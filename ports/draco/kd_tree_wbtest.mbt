///|
/// The bytes of a direct bit decoder over `words` (its size, then each word little-endian).
fn direct_stream(words : Array[UInt32]) -> Array[Int32] {
  let out = []
  let size = 4 * words.length()
  out.append([size & 0xff, (size >> 8) & 0xff, 0, 0])
  for w in words {
    let v = w.reinterpret_as_int()
    out.append([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff])
  }
  out
}

///|
test "DirectBits: bits from the top of each word, across words, false past the end" {
  let d = DirectBits::start(
    buffer_of(direct_stream([0xa0000003U, 0xc0000000U])),
  ).unwrap()
  assert_true(d.bits(3))
  assert_eq(d.value, 5)
  assert_true(d.bits(28))
  assert_eq(d.value, 1)
  assert_true(d.bits(3))
  assert_eq(d.value, 0b111)
  assert_false(d.next_bit())
  assert_true(d.bits(29))
  assert_eq(d.value, 0)
  assert_false(d.bits(1))
  assert_eq(d.value, 0)
  assert_false(d.next_bit())
}

///|
test "DirectBits::start: sizes of zero, not a multiple of 4 or past the buffer fail" {
  assert_true(DirectBits::start(buffer_of([0, 0, 0, 0])) is None)
  assert_true(DirectBits::start(buffer_of([2, 0, 0, 0, 1, 2])) is None)
  assert_true(DirectBits::start(buffer_of([8, 0, 0, 0, 1, 2, 3, 4])) is None)
}

///|
test "KdOut::put: writes the points that fit, counts them all, stops collecting past the limit" {
  let bytes = FixedArray::make(4, b'\x00')
  let out = KdOut::to_attributes([
    {
      bytes,
      ints: [],
      portable: false,
      offset: 1,
      data_size: 2,
      nc: 1,
      size: 2,
    },
  ])
  assert_true(out.put([0U, 0x1234U], 5))
  assert_eq(out.count, 5)
  assert_eq(bytes, [b'\x34', b'\x12', b'\x34', b'\x12'])
  let collect = KdOut::collecting(2)
  assert_true(collect.put([1U, 2U, 3U], 2))
  assert_false(collect.put([1U, 2U, 3U], 1))
  assert_true(collect.over)
  assert_eq(collect.collected, [1U, 2U, 3U, 1U, 2U, 3U])
}

///|
test "decode_kd_points: a chain of single halves ends at the last level" {
  // 1023 points whose numbers are all ones split into nothing and themselves at every level, down
  // to 32 levels of each of 64 axes; then all are put at once.
  let words = Array::make(600, 0xffffffffU)
  let bytes = [32, 0, 0, 0, 0xff, 0x03, 0, 0]
  bytes.append(direct_stream(words))
  for _ in 0..<3 {
    bytes.append(direct_stream([0U]))
  }
  let out = KdOut::to_attributes([])
  assert_true(decode_kd_points(buffer_of(bytes), 0, 64, 0xffffffffU, out))
  assert_eq(out.count, 1023)
}

///|
/// A kd-tree's header and its four direct bit decoders of one zero word each.
fn kd_stream(bit_length : Int32, num_points : Int32) -> Array[Int32] {
  let bytes = [bit_length, 0, 0, 0, num_points, 0, 0, 0]
  for _ in 0..<4 {
    bytes.append(direct_stream([0U]))
  }
  bytes
}

///|
test "decode_kd_points: bit lengths to 32, points to max_points, 1 to MAX_KD_DIMENSIONS dimensions" {
  let count = fn(
    bytes : Array[Int32],
    dim : Int32,
    max_points : UInt32,
  ) -> Int64? {
    let out = KdOut::to_attributes([])
    if decode_kd_points(buffer_of(bytes), 0, dim, max_points, out) {
      Some(out.count)
    } else {
      None
    }
  }
  assert_eq(count(kd_stream(32, 1), 1, 1), Some(1))
  assert_true(count(kd_stream(33, 1), 1, 1) is None)
  assert_eq(count(kd_stream(0, 2), 1, 2), Some(2))
  assert_true(count(kd_stream(0, 2), 1, 1) is None)
  assert_true(count(kd_stream(0, 1), 0, 1) is None)
  assert_eq(count(kd_stream(0, 1), MAX_KD_DIMENSIONS, 1), Some(1))
  assert_true(count(kd_stream(0, 1), MAX_KD_DIMENSIONS + 1, 1) is None)
}

///|
test "decode_kd_points: no points need no decoders, any points all four" {
  let out = KdOut::to_attributes([])
  let decode = fn(bytes : Array[Int32]) {
    decode_kd_points(buffer_of(bytes), 0, 1, 1, out)
  }
  assert_true(decode([0, 0, 0, 0, 0, 0, 0, 0]))
  assert_eq(out.count, 0)
  let header = [0, 0, 0, 0, 1, 0, 0, 0]
  let one = direct_stream([0U])
  assert_false(decode(header))
  assert_false(decode(header + [0, 0, 0, 0] + one + one + one))
  assert_false(decode(header + one + one + one))
  assert_true(decode(header + one + one + one + one))
}

///|
fn direct_bits(word : UInt32) -> DirectBits {
  DirectBits::start(buffer_of(direct_stream([word]))).unwrap()
}

///|
test "KdTree::get_axis: the axes in turn, or the least split one under 64 points and four bits from there" {
  let tree = fn(select_axis : Bool) -> KdTree {
    {
      dim: 3,
      select_axis,
      bit_length: 8,
      numbers: Direct(direct_bits(0)),
      remaining: direct_bits(0),
      axis: direct_bits(0x21000000),
      half: direct_bits(0),
      bases: [],
      levels: [],
    }
  }
  let levels : FixedArray[Int32] = [5, 3, 3]
  let turns = tree(false)
  assert_eq(turns.get_axis(100, levels, 0), 1)
  assert_eq(turns.get_axis(100, levels, 2), 0)
  let chosen = tree(true)
  assert_eq(chosen.get_axis(63, levels, 0), 1)
  assert_eq(chosen.get_axis(64, levels, 0), 2)
  assert_eq(chosen.get_axis(1000, levels, 0), 1)
}

///|
test "signed_of_symbol: even symbols are positive, odd negative" {
  assert_eq(signed_of_symbol(0), 0)
  assert_eq(signed_of_symbol(1), -1)
  assert_eq(signed_of_symbol(4), 2)
  assert_eq(signed_of_symbol(-1), -0x80000000)
}
