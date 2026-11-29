// Streams written by hand from the format (src/indexcodec.cpp); expected outputs checked with
// meshoptimizer 1.3.0's npm MeshoptDecoder.

///|
/// `head`, zeros up to `length` bytes in all, with `tail` as the last bytes.
fn stream(
  length : Int32,
  head : FixedArray[Byte],
  tail~ : FixedArray[Byte] = [],
) -> FixedArray[Byte] {
  let source = FixedArray::make(length, b'\x00')
  for i in 0..<head.length() {
    source[i] = head[i]
  }
  for i in 0..<tail.length() {
    source[length - tail.length() + i] = tail[i]
  }
  source
}

///|
/// A header, `codes` (one per triangle), `data`, then the 16-byte table starting with `table`.
fn triangles(
  header : Byte,
  codes : FixedArray[Byte],
  data~ : FixedArray[Byte] = [],
  table~ : FixedArray[Byte] = [],
) -> FixedArray[Byte] {
  let source = FixedArray::make(
    1 + codes.length() + data.length() + 16,
    b'\x00',
  )
  source[0] = header
  for i in 0..<codes.length() {
    source[1 + i] = codes[i]
  }
  for i in 0..<data.length() {
    source[1 + codes.length() + i] = data[i]
  }
  for i in 0..<table.length() {
    source[source.length() - 16 + i] = table[i]
  }
  source
}

///|
test "the shortest triangle stream is a header, a code per triangle and a 16-byte table" {
  let source = triangles(0xe1, [0xf0])
  assert_eq(source.length(), 18)
  assert_eq(decoded(3, 2, source, Triangles), Some([0, 0, 1, 0, 2, 0]))
  assert_eq(
    decoded(3, 4, source, Triangles),
    Some([0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0]),
  )
  assert_eq(decoded(0, 2, triangles(0xe1, []), Triangles), Some([]))
}

///|
test "triangle streams refuse data left over and counts beyond their codes" {
  assert_eq(decoded(3, 2, triangles(0xe1, [0xf0], data=[0]), Triangles), None)
  assert_eq(decoded(6, 2, triangles(0xe1, [0xf0]), Triangles), None)
  assert_eq(decoded(0, 2, triangles(0xe1, [0xf0]), Triangles), None)
}

///|
test "triangle indices never pushed read as -1" {
  assert_eq(
    decoded(3, 2, triangles(0xe1, [0xf0], table=[0x10]), Triangles),
    Some([0, 0, 255, 255, 1, 0]),
  )
  assert_eq(
    decoded(3, 2, triangles(0xe1, [0x00]), Triangles),
    Some([255, 255, 255, 255, 0, 0]),
  )
}

///|
test "a reused edge takes the next index or one of the last vertices" {
  assert_eq(
    decoded(12, 2, triangles(0xe1, [0xf0, 0x01, 0x00, 0x11]), Triangles),
    Some([
      0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 0, 0, 0, 1, 0, 3, 0, 3, 0, 1, 0, 2, 0,
    ]),
  )
}

///|
test "every triangle pushes its edges, a new one three and a reused edge two, in a ring of 16" {
  assert_eq(
    decoded(
      24,
      2,
      triangles(0xe1, [0xf0, 0xf0, 0x20, 0x60, 0x90, 0x90, 0x90, 0xa0]),
      Triangles,
    ),
    Some([
      0, 0, 1, 0, 2, 0, 3, 0, 4, 0, 5, 0, 4, 0, 3, 0, 6, 0, 2, 0, 1, 0, 7, 0, 1,
      0, 0, 0, 8, 0, 0, 0, 2, 0, 9, 0, 5, 0, 4, 0, 10, 0, 3, 0, 5, 0, 11, 0,
    ]),
  )
}

///|
test "edge codes 13 and 14 step the last free index in version 1 and read vertices in version 0" {
  let codes : FixedArray[Byte] = [0xf0, 0x0f, 0x0d, 0x0e, 0x0e]
  let data : FixedArray[Byte] = [0xc8, 0x01]
  assert_eq(
    decoded(15, 2, triangles(0xe1, codes, data~), Triangles),
    Some([
      0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 100, 0, 0, 0, 100, 0, 99, 0, 0, 0, 99, 0, 100,
      0, 0, 0, 100, 0, 101, 0,
    ]),
  )
  assert_eq(
    decoded(15, 2, triangles(0xe0, codes, data~), Triangles),
    Some([
      0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 100, 0, 0, 0, 100, 0, 255, 255, 0, 0, 255, 255,
      255, 255, 0, 0, 255, 255, 255, 255,
    ]),
  )
  assert_eq(
    decoded(9, 2, triangles(0xe1, [0xf0, 0x0f, 0x0c], data~), Triangles),
    Some([0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 100, 0, 0, 0, 100, 0, 255, 255]),
  )
}

///|
test "codes 0xf0 to 0xfd take their second and third vertices from the table" {
  assert_eq(
    decoded(
      12,
      2,
      triangles(0xe1, [0xf0, 0xf1, 0xf2, 0xf3], table=[0x00, 0x12, 0x10, 0x21]),
      Triangles,
    ),
    Some([
      0, 0, 1, 0, 2, 0, 3, 0, 2, 0, 1, 0, 4, 0, 3, 0, 5, 0, 6, 0, 4, 0, 5, 0,
    ]),
  )
  assert_eq(
    decoded(
      6,
      2,
      triangles(0xe1, [0xf0, 0xfd], table=[
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x21,
      ]),
      Triangles,
    ),
    Some([0, 0, 1, 0, 2, 0, 3, 0, 1, 0, 2, 0]),
  )
}

///|
test "codes 0xfe and 0xff read their vertex codes and free indices from the data" {
  assert_eq(
    decoded(
      12,
      2,
      triangles(0xe1, [0xf0, 0xfe, 0xfe, 0xff], data=[
        0x12, 0x10, 0x1f, 0xc8, 0x01, 0x01,
      ]),
      Triangles,
    ),
    Some([
      0, 0, 1, 0, 2, 0, 3, 0, 2, 0, 1, 0, 4, 0, 3, 0, 5, 0, 100, 0, 5, 0, 99, 0,
    ]),
  )
  assert_eq(
    decoded(
      9,
      2,
      triangles(0xe1, [0xf0, 0xff, 0x10], data=[0xf1, 0x14, 0x06]),
      Triangles,
    ),
    Some([0, 0, 1, 0, 2, 0, 10, 0, 13, 0, 2, 0, 2, 0, 13, 0, 3, 0]),
  )
}

///|
test "code 0xfe restarts the next index only on a vertex code byte of 0" {
  assert_eq(
    decoded(6, 2, triangles(0xe1, [0xf0, 0xfe], data=[0x00]), Triangles),
    Some([0, 0, 1, 0, 2, 0, 0, 0, 1, 0, 2, 0]),
  )
  assert_eq(
    decoded(6, 2, triangles(0xe1, [0xf0, 0xfe], data=[0x01]), Triangles),
    Some([0, 0, 1, 0, 2, 0, 3, 0, 4, 0, 2, 0]),
  )
}

///|
test "code 0xfe advances the next index once for each vertex code of 0" {
  let after = (codeaux : Byte) => {
    decoded(
      9,
      2,
      triangles(0xe1, [0xf0, 0xfe, 0x00], data=[codeaux]),
      Triangles,
    )
  }
  assert_eq(
    after(0x10),
    Some([0, 0, 1, 0, 2, 0, 3, 0, 2, 0, 4, 0, 3, 0, 4, 0, 5, 0]),
  )
  assert_eq(
    after(0x01),
    Some([0, 0, 1, 0, 2, 0, 3, 0, 4, 0, 2, 0, 3, 0, 2, 0, 5, 0]),
  )
  assert_eq(
    after(0x12),
    Some([0, 0, 1, 0, 2, 0, 3, 0, 2, 0, 1, 0, 3, 0, 1, 0, 4, 0]),
  )
}

///|
test "free indices are zigzag varint steps from the last one, cut to the index width" {
  assert_eq(
    decoded(
      6,
      4,
      triangles(0xe1, [0xf0, 0x0f], data=[0xfe, 0xff, 0xff, 0xff, 0x0f]),
      Triangles,
    ),
    Some([
      0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 255, 255, 255,
      127,
    ]),
  )
  let wide = triangles(0xe1, [0xf0, 0x0f], data=[0x80, 0x88, 0x91, 0x1a])
  assert_eq(
    decoded(6, 4, wide, Triangles),
    Some([
      0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 34, 162, 1,
    ]),
  )
  assert_eq(
    decoded(6, 2, wide, Triangles),
    Some([0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 0, 34]),
  )
}

///|
test "triangle streams refuse free indices read past the data" {
  let ones = FixedArray::make(19, b'\xff')
  ones[0] = b'\xe1'
  assert_eq(decoded(6, 2, ones, Triangles), None)
  let edges = FixedArray::make(21, b'\xff')
  let head : FixedArray[Byte] = [0xe1, 0x0f, 0x0f, 0x0f, 0x0f]
  for i in 0..<head.length() {
    edges[i] = head[i]
  }
  assert_eq(decoded(12, 2, edges, Triangles), None)
}

///|
test "the shortest index sequence is a header, a byte per index and a 4-byte tail" {
  assert_eq(decoded(1, 2, [0xd1, 0x04, 0, 0, 0, 0], Indices), Some([1, 0]))
  assert_eq(decoded(1, 2, [0xd1, 0x04, 9, 9, 9, 9], Indices), Some([1, 0]))
  assert_eq(decoded(0, 2, [0xd1, 0, 0, 0, 0], Indices), Some([]))
  assert_eq(
    decoded(1, 2, [0xd1, 0x84, 0x00, 0, 0, 0, 0], Indices),
    Some([1, 0]),
  )
}

///|
test "index sequences refuse padding and an index that starts in the tail" {
  assert_eq(decoded(1, 2, [0xd1, 0x04, 0, 0, 0, 0, 0], Indices), None)
  assert_eq(decoded(0, 2, [0xd1, 0x04, 0, 0, 0, 0], Indices), None)
  assert_eq(
    decoded(2, 2, [0xd1, 0x80, 0x00, 0xff, 0xff, 0xff, 0xff], Indices),
    None,
  )
}

///|
test "sequence indices are varints of at most 5 groups: a baseline bit, then a zigzag step" {
  assert_eq(
    decoded(1, 4, [0xd1, 0x7f, 0, 0, 0, 0], Indices),
    Some([224, 255, 255, 255]),
  )
  assert_eq(
    decoded(1, 4, [0xd1, 0x80, 0x01, 0, 0, 0, 0], Indices),
    Some([32, 0, 0, 0]),
  )
  assert_eq(
    decoded(1, 4, [0xd1, 0x80, 0x80, 0x01, 0, 0, 0, 0], Indices),
    Some([0, 16, 0, 0]),
  )
  assert_eq(
    decoded(1, 4, [0xd1, 0xff, 0xff, 0xff, 0xff, 0x0f, 0, 0, 0, 0], Indices),
    Some([0, 0, 0, 192]),
  )
  assert_eq(
    decoded(1, 4, [0xd1, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0], Indices),
    Some([0, 0, 0, 192]),
  )
}

///|
test "sequence indices are cut to the index width" {
  let source : FixedArray[Byte] = [0xd1, 0x80, 0x90, 0xa2, 0x34, 0, 0, 0, 0]
  assert_eq(decoded(1, 4, source, Indices), Some([0, 34, 162, 1]))
  assert_eq(decoded(1, 2, source, Indices), Some([0, 34]))
}

///|
test "index sequences step two baselines, picked by each index's low bit" {
  assert_eq(
    decoded(
      6,
      2,
      [0xd1, 0x14, 0x15, 0x04, 0x05, 0x02, 0x03, 0, 0, 0, 0],
      Indices,
    ),
    Some([5, 0, 5, 0, 6, 0, 6, 0, 5, 0, 5, 0]),
  )
}

///|
test "decode_gltf_buffer reads triangles and sequences from a slice of a larger buffer" {
  let tri = triangles(0xe1, [0xf0, 0x0f], data=[0xc8, 0x01])
  let seq : FixedArray[Byte] = [0xd1, 0x14, 0x04, 0, 0, 0, 0]
  let source = FixedArray::make(5 + tri.length() + seq.length() + 3, b'\xff')
  for i in 0..<tri.length() {
    source[5 + i] = tri[i]
  }
  for i in 0..<seq.length() {
    source[5 + tri.length() + i] = seq[i]
  }
  let target = FixedArray::make(12, b'\x00')
  assert_true(
    @meshopt.decode_gltf_buffer(
      target,
      6,
      2,
      source,
      5,
      tri.length(),
      Triangles,
      NoFilter,
    ),
  )
  assert_eq(target, [0, 0, 1, 0, 2, 0, 0, 0, 2, 0, 100, 0])
  let target = FixedArray::make(4, b'\x00')
  assert_true(
    @meshopt.decode_gltf_buffer(
      target,
      2,
      2,
      source,
      5 + tri.length(),
      seq.length(),
      Indices,
      NoFilter,
    ),
  )
  assert_eq(target, [5, 0, 6, 0])
}
