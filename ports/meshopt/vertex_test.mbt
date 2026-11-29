// Streams written by hand from the format (src/vertexcodec.cpp); expected outputs checked with
// meshoptimizer 1.3.0's npm MeshoptDecoder.

///|
test "the shortest version 1 stream is a header, a control byte and a 24-byte tail" {
  assert_eq(
    decoded(1, 4, stream(26, [0xa1, 0xaa], tail=[1, 2, 3, 4, 0]), Attributes),
    Some([1, 2, 3, 4]),
  )
  assert_eq(
    decoded(1, 4, stream(25, [0xa1, 0xaa], tail=[1, 2, 3, 4, 0]), Attributes),
    None,
  )
  assert_eq(
    decoded(1, 4, stream(27, [0xa1, 0xaa], tail=[1, 2, 3, 4, 0]), Attributes),
    None,
  )
}

///|
test "byte groups without data may end exactly 24 bytes before the end" {
  assert_eq(
    decoded(1, 4, stream(30, [0xa1, 0x00], tail=[9, 8, 7, 6, 0]), Attributes),
    Some([9, 8, 7, 6]),
  )
}

///|
test "the tail is padded to 24 bytes in version 1 and to 32 in version 0" {
  assert_eq(decoded(0, 4, stream(25, [0xa1]), Attributes), Some([]))
  assert_eq(decoded(0, 4, stream(33, [0xa1]), Attributes), None)
  assert_eq(decoded(0, 4, stream(33, [0xa0]), Attributes), Some([]))
  assert_eq(decoded(0, 4, stream(25, [0xa0]), Attributes), None)
  assert_eq(decoded(0, 4, stream(34, [0xa0]), Attributes), None)
}

///|
test "a longer tail is the last vertex, and in version 1 a channel byte per 4 bytes" {
  assert_eq(decoded(0, 36, stream(37, [0xa0]), Attributes), Some([]))
  assert_eq(decoded(0, 36, stream(36, [0xa0]), Attributes), None)
  assert_eq(decoded(0, 36, stream(46, [0xa1]), Attributes), Some([]))
  assert_eq(decoded(0, 36, stream(37, [0xa1]), Attributes), None)
  let last : FixedArray[Byte] = [
    100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115,
    116, 117, 118, 119, 0, 0, 0, 0, 0,
  ]
  let control : FixedArray[Byte] = [0xa1, 0xaa, 0xaa, 0xaa, 0xaa, 0xaa]
  let out = decoded(1, 20, stream(31, control, tail=last), Attributes).unwrap()
  for i in 0..<20 {
    assert_eq(out[i], last[i])
  }
  assert_eq(decoded(1, 20, stream(32, control, tail=last), Attributes), None)
}

///|
test "a version 1 stream shorter than its tail is refused" {
  assert_eq(decoded(0, 256, stream(257, [0xa1]), Attributes), None)
  assert_eq(decoded(0, 256, stream(321, [0xa1]), Attributes), Some([]))
  assert_eq(decoded(0, 256, stream(257, [0xa0]), Attributes), Some([]))
  let inside = FixedArray::make(400, b'\x00')
  inside[40] = b'\xa1'
  assert_false(
    @meshopt.decode_gltf_buffer(
      [],
      0,
      256,
      inside,
      40,
      257,
      Attributes,
      NoFilter,
    ),
  )
  assert_true(
    @meshopt.decode_gltf_buffer(
      [],
      0,
      256,
      inside,
      40,
      321,
      Attributes,
      NoFilter,
    ),
  )
}

///|
test "version 1 groups under control 0 hold deltas of 0, 1, 2 and 4 bits" {
  let source = stream(53, [
    0xa1, 0x00, 0x00, 0x01, 0x05, 0x80, 2, 4, 6, 0x02, 0x6c, 0x01, 0xc0, 0x0b, 200,
    100, 50, 0x03, 0x12, 0x3f, 0xe0, 0x00, 0xf1, 0x00, 0x00, 0x0f, 33, 44, 55,
  ])
  assert_eq(
    decoded(16, 4, source, Attributes),
    Some([
      0, 1, 255, 255, 0, 1, 0, 0, 0, 3, 100, 254, 0, 3, 100, 237, 0, 3, 100, 244,
      0, 3, 100, 244, 0, 3, 100, 244, 0, 3, 99, 244, 0, 3, 149, 10, 0, 3, 149, 9,
      0, 3, 149, 9, 0, 3, 149, 9, 0, 3, 149, 9, 0, 3, 149, 9, 0, 3, 150, 9, 0, 6,
      175, 237,
    ]),
  )
}

///|
test "version 1 groups under control 1 hold deltas of 1, 2, 4 and 8 bits" {
  let source = stream(69, [
    0xa1, 0x55, 0x00, 0x05, 0x80, 2, 4, 6, 0x01, 0x6c, 0x01, 0xc0, 0x0b, 200, 100,
    50, 0x02, 0x12, 0x3f, 0xe0, 0x00, 0xf1, 0x00, 0x00, 0x0f, 33, 44, 55, 0x03, 3,
    20, 37, 54, 71, 88, 105, 122, 139, 156, 173, 190, 207, 224, 241, 2,
  ])
  assert_eq(
    decoded(16, 4, source, Attributes),
    Some([
      1, 255, 255, 254, 1, 0, 0, 8, 3, 100, 254, 245, 3, 100, 237, 16, 3, 100, 244,
      236, 3, 100, 244, 24, 3, 100, 244, 227, 3, 99, 244, 32, 3, 149, 10, 218, 3,
      149, 9, 40, 3, 149, 9, 209, 3, 149, 9, 48, 3, 149, 9, 200, 3, 149, 9, 56, 3,
      150, 9, 191, 6, 175, 237, 192,
    ]),
  )
}

///|
test "version 0 groups hold deltas of 0, 2, 4 and 8 bits" {
  let source = stream(71, [
    0xa0, 0x00, 0x01, 0x6c, 0x01, 0xc0, 0x0b, 200, 100, 50, 0x02, 0x12, 0x3f, 0xe0,
    0x00, 0xf1, 0x00, 0x00, 0x0f, 33, 44, 55, 0x03, 3, 20, 37, 54, 71, 88, 105, 122,
    139, 156, 173, 190, 207, 224, 241, 2,
  ])
  assert_eq(
    decoded(16, 4, source, Attributes),
    Some([
      0, 255, 255, 254, 0, 0, 0, 8, 0, 100, 254, 245, 0, 100, 237, 16, 0, 100, 244,
      236, 0, 100, 244, 24, 0, 100, 244, 227, 0, 99, 244, 32, 0, 149, 10, 218, 0,
      149, 9, 40, 0, 149, 9, 209, 0, 149, 9, 48, 0, 149, 9, 200, 0, 149, 9, 56, 0,
      150, 9, 191, 0, 175, 237, 192,
    ]),
  )
}

///|
test "byte deltas are zigzag steps from the previous vertex, wrapping at 8 bits" {
  let source = stream(
    42,
    [
      0xa1, 0xff, 1, 2, 0xff, 0xfe, 12, 12, 12, 12, 0, 1, 0, 1, 0xfe, 0xfe, 0xfe,
      0xfe,
    ],
    tail=[250, 3, 7, 0, 0],
  )
  assert_eq(
    decoded(4, 4, source, Attributes),
    Some([249, 9, 7, 127, 250, 15, 6, 254, 122, 21, 6, 125, 249, 27, 5, 252]),
  )
}

///|
test "16-bit deltas are zigzag steps of little-endian pairs, wrapping at 16 bits" {
  let source = stream(
    38,
    [0xa1, 0xff, 2, 1, 0xfe, 0, 0, 1, 2, 4, 0xff, 1, 0, 0xff],
    tail=[0xff, 0xff, 0x00, 0x80, 1],
  )
  assert_eq(
    decoded(3, 4, source, Attributes),
    Some([0, 0, 129, 128, 255, 255, 131, 128, 254, 0, 131, 0]),
  )
}

///|
test "XOR deltas rotate each word left by 32 minus the channel's high 4 bits" {
  let source = stream(
    38,
    [
      0xa1, 0xff, 0x01, 0x80, 0xf0, 0x02, 0x40, 0x0f, 0x03, 0x20, 0xaa, 0x84, 0x10,
      0x55,
    ],
    tail=[0x11, 0x22, 0x33, 0x44, 0x52],
  )
  assert_eq(
    decoded(3, 4, source, Attributes),
    Some([1, 58, 19, 72, 5, 56, 146, 72, 122, 104, 63, 202]),
  )
  let word : FixedArray[Byte] = [0xa1, 0xff, 0x01, 0x00, 0x00, 0x80]
  assert_eq(
    decoded(1, 4, stream(30, word, tail=[0x02]), Attributes),
    Some([1, 0, 0, 128]),
  )
  assert_eq(
    decoded(1, 4, stream(30, word, tail=[0x12]), Attributes),
    Some([0, 0, 0, 192]),
  )
  assert_eq(
    decoded(1, 4, stream(30, word, tail=[0x82]), Attributes),
    Some([0, 0, 128, 1]),
  )
  assert_eq(
    decoded(1, 4, stream(30, word, tail=[0xf2]), Attributes),
    Some([0, 0, 3, 0]),
  )
}

///|
test "a channel is picked by its low 2 bits" {
  assert_eq(
    decoded(1, 4, stream(26, [0xa1, 0xaa], tail=[1, 2, 3, 4, 0xf0]), Attributes),
    Some([1, 2, 3, 4]),
  )
  assert_eq(
    decoded(
      1,
      4,
      stream(30, [0xa1, 0xff, 1, 0, 0, 0x80], tail=[0x0e]),
      Attributes,
    ),
    Some([1, 0, 0, 128]),
  )
  assert_eq(
    decoded(1, 4, stream(26, [0xa1, 0xaa], tail=[1, 2, 3, 4, 0x03]), Attributes),
    None,
  )
}

///|
test "a control 2 lane is zeros whatever the lanes before it left" {
  let source = stream(35, [0xa1, 0xff, 0xaa, 5, 6, 7, 8, 9, 10, 11, 12], tail=[
    1, 2, 3, 4, 50, 60, 70, 80, 0, 0,
  ])
  assert_eq(
    decoded(2, 8, source, Attributes),
    Some([254, 254, 254, 254, 50, 60, 70, 80, 1, 2, 3, 4, 50, 60, 70, 80]),
  )
}

///|
test "a literal lane needs its count rounded up to 16 bytes left" {
  assert_eq(decoded(32, 4, stream(26, [0xa1, 0xff]), Attributes), None)
  assert_eq(decoded(17, 4, stream(33, [0xa1, 0xff]), Attributes), None)
}

///|
test "vertices come in blocks of 8192 bytes rounded down to 16 vertices, each with its control bytes" {
  let two = FixedArray::make(64, b'\x00')
  let one = FixedArray::make(55, b'\x00')
  two[0] = b'\xa1'
  one[0] = b'\xa1'
  for i in 0..<18 {
    two[1 + i] = b'\xaa'
  }
  for i in 0..<9 {
    one[1 + i] = b'\xaa'
  }
  for i in 0..<36 {
    two[19 + i] = (i + 1).to_byte()
    one[10 + i] = (i + 1).to_byte()
  }
  let repeats_the_tail = (out : FixedArray[Byte]?, count : Int32) => {
    let out = out.unwrap()
    for i in 0..<(count * 36) {
      assert_eq(out[i].to_int(), i % 36 + 1)
    }
  }
  repeats_the_tail(decoded(225, 36, two, Attributes), 225)
  repeats_the_tail(decoded(224, 36, one, Attributes), 224)
  assert_eq(decoded(224, 36, two, Attributes), None)
  assert_eq(decoded(225, 36, one, Attributes), None)
}

///|
test "a zero-bit group is zeros whatever the lanes before it left" {
  let source = stream(39, [0xa1, 0xff, 0x00, 5, 6, 7, 8, 9, 10, 11, 12], tail=[
    1, 2, 3, 4, 50, 60, 70, 80, 0, 0,
  ])
  assert_eq(
    decoded(2, 8, source, Attributes),
    Some([254, 254, 254, 254, 50, 60, 70, 80, 1, 2, 3, 4, 50, 60, 70, 80]),
  )
}

///|
test "an 8-bit group has no sentinel" {
  let source = stream(
    43,
    [
      0xa1, 0xa9, 0x03, 0xff, 2, 0xff, 0xff, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff,
    ],
    tail=[100, 0, 0, 0, 0],
  )
  let out = decoded(16, 4, source, Attributes).unwrap()
  let lane = FixedArray::makei(16, i => out[i * 4])
  assert_eq(lane, [
    228, 229, 101, 229, 228, 228, 228, 228, 228, 228, 228, 228, 228, 228, 228, 100,
  ])
}

///|
test "every group needs 24 bytes left, the most one can read" {
  assert_true(
    decoded(16, 4, stream(43, [0xa1, 0xa9, 0x03]), Attributes) is Some(_),
  )
  assert_eq(decoded(16, 4, stream(42, [0xa1, 0xa9, 0x03]), Attributes), None)
  assert_eq(decoded(32, 4, stream(27, [0xa1, 0xa9, 0x0f]), Attributes), None)
}

///|
test "group headers are 2 bits each, 4 to a byte, and each block starts from the last vertex of the one before" {
  let source = stream(
    94,
    [
      0xa1, 0x68, 0x01, 0x04, 0x00, 0x40, 0x01, 0x00, 0x02, 0x00, 0x80, 0x04, 0x02,
      0x00, 0x01, 0x00, 0x00, 0x00, 0xc0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0x02, 0x2a,
    ],
    tail=[10, 20, 30, 40, 0],
  )
  let out = decoded(512, 4, source, Attributes).unwrap()
  for i in 0..<512 {
    let x : Byte = if i < 95 { 11 } else if i < 241 { 13 } else { 12 }
    let w : Byte = if i < 255 { 40 } else { 41 }
    assert_eq(
      (out[i * 4], out[i * 4 + 1], out[i * 4 + 2], out[i * 4 + 3]),
      (x, 20, 30, w),
    )
  }
  assert_eq(decoded(513, 4, source, Attributes), None)
}

///|
test "a block that fails stops the decoding" {
  let source = FixedArray::make(64, b'\x00')
  source[0] = b'\xa1'
  for i in 0..<18 {
    source[1 + i] = b'\xaa'
  }
  assert_true(decoded(225, 36, source, Attributes) is Some(_))
  source[55] = b'\x03'
  assert_eq(decoded(225, 36, source, Attributes), None)
}

///|
test "a block needs its control bytes inside the stream" {
  let source = FixedArray::make(234, b'\x00')
  source[0] = b'\xa1'
  for i in 0..<8 {
    source[1 + i] = b'\xaa'
  }
  source[9] = b'\xea'
  assert_eq(decoded(225, 36, source, Attributes), None)
}
