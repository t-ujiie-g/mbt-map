///|
fn put32(b : FixedArray[Byte], at : Int32, v : Int32) -> Unit {
  for k in 0..<4 {
    b[at + k] = ((v >> (8 * k)) & 0xff).to_byte()
  }
}

///|
/// Writes the checksum the C++ encoder would over the blob's own size.
fn reseal(b : FixedArray[Byte]) -> FixedArray[Byte] {
  let size = i64_at(b, 16).to_int()
  put32(b, 12, fletcher32(b, 16, size - 16).reinterpret_as_int())
  b
}

///|
/// An intensity blob of `values` bytes after its 32-byte header.
fn intensity_blob(
  n : Int32,
  scale : Int32,
  bpp : Int32,
  payload : Array[Int32],
) -> FixedArray[Byte] {
  let b = FixedArray::make(32 + payload.length(), b'\x00')
  let key = "Intensity "
  for i in 0..<10 {
    b[i] = key.code_unit_at(i).to_int().to_byte()
  }
  b[10] = b'\x01'
  put32(b, 16, b.length())
  put32(b, 24, n)
  b[28] = (scale & 0xff).to_byte()
  b[29] = (scale >> 8).to_byte()
  b[30] = bpp.to_byte()
  for i, v in payload {
    b[32 + i] = v.to_byte()
  }
  reseal(b)
}

///|
let wb_xyz : String = "4c455043432020202020010049f5657882000000000000006666666666766140cdcccccccccc41400000000000002440ef1b5f7b6676614014799274cdcc4140000000000000284048afbc9af2d77a3e48afbc9af2d77a3e7b14ae47e17a843f03000000000000008001870200328101018102018001860300200380018703800c19"

///|
test "fletcher32 gives the C++ encoder's checksums, also for odd lengths and past 359 words" {
  let b = hex(wb_xyz)
  assert_eq(fletcher32(b, 16, b.length() - 16), 0x7865f549U)
  assert_eq(fletcher32(hex(rgb_const_blob), 16, 19), 0x63ce2966U)
  assert_eq(fletcher32(b, 0, 0), 0xffffffffU)
  assert_eq(fletcher32([b'\x01'], 0, 1), 0x01000100U)
  assert_eq(fletcher32([b'\x01', b'\x02'], 0, 2), 0x01020102U)
  // The blob Esri's encoder writes for the 1000 intensities i * 40503 mod 65536.
  let long = FixedArray::make(2032, b'\x00')
  put32(long, 16, 2032)
  put32(long, 24, 1000)
  long[28] = b'\x01'
  long[30] = b'\x10'
  for i in 0..<1000 {
    let v = (i * 40503) & 0xffff
    long[32 + 2 * i] = (v & 0xff).to_byte()
    long[33 + 2 * i] = (v >> 8).to_byte()
  }
  assert_eq(fletcher32(long, 16, 2016), 0x62324f68U)
}

///|
fn fixed(a : Array[Int32]) -> FixedArray[Byte] {
  FixedArray::makei(a.length(), fn(i) { a[i].to_byte() })
}

///|
fn cursor(a : Array[Int32]) -> Cursor {
  { data: fixed(a), pos: 0, end: a.length(), }
}

///|
test "Cursor::has counts the bytes up to its end and refuses a negative count" {
  let c = { data: FixedArray::make(4, b'\x00'), pos: 1, end: 3, }
  assert_eq(c.has(0L), true)
  assert_eq(c.has(2L), true)
  assert_eq(c.has(3L), false)
  assert_eq(c.has(-1L), false)
  c.pos = 3
  assert_eq(c.has(0L), true)
  assert_eq(c.has(1L), false)
}

///|
test "Cursor::uint reads 1, 2 or 4 little-endian bytes and no other size" {
  let c = cursor([0x34, 0x12, 0x78, 0xf6, 0x9a])
  assert_eq(c.uint(1), Some(0x34U))
  assert_eq(c.pos, 1)
  assert_eq(c.uint(2), Some(0x7812U))
  assert_eq(c.pos, 3)
  c.pos = 0
  assert_eq(c.uint(4), Some(0xf6781234U))
  assert_eq(c.pos, 4)
  assert_eq(c.uint(2), None)
  assert_eq(c.pos, 4)
  assert_eq(c.uint(1), Some(0x9aU))
  c.pos = 0
  assert_eq(c.uint(0), None)
  assert_eq(c.uint(3), None)
  assert_eq(c.uint(5), None)
  assert_eq(c.pos, 0)
}

///|
test "bit_count is the width of a value, 32 at most" {
  let cases = [
    (0U, 0),
    (1, 1),
    (2, 2),
    (3, 2),
    (254, 8),
    (255, 8),
    (256, 9),
    (0x80000000, 32),
    (0xffffffff, 32),
  ]
  for c in cases {
    assert_eq(bit_count(c.0), c.1)
  }
}

///|
test "tail_bytes_not_needed is the last word's bytes without a bit of the values" {
  let cases = [
    (1, 1, 3),
    (8, 1, 3),
    (9, 1, 2),
    (16, 1, 2),
    (17, 1, 1),
    (24, 1, 1),
    (25, 1, 0),
    (32, 1, 0),
    (4, 8, 0),
    (10, 7, 3),
    (3, 31, 0),
  ]
  for c in cases {
    assert_eq(tail_bytes_not_needed(c.0, c.1), c.2)
  }
}

///|
test "the bit stuffer unpacks values that end on a word boundary" {
  let bytes = [0x90, 4, 0xcd, 0xab, 0x34, 0x12, 0x0f, 0x0f, 0x01, 0x80, 0xff]
  let c = cursor(bytes)
  assert_eq(c.decode(MAX_POINTS), Some([0xabcdU, 0x1234, 0x0f0f, 0x8001]))
  assert_eq(c.pos, 10)
  assert_eq({ data: fixed(bytes), pos: 0, end: 9, }.decode(MAX_POINTS), None)
}

///|
test "the bit stuffer reads its count from 1, 2 or 4 bytes" {
  let one = cursor([0x84, 3, 0x21, 0x0f])
  assert_eq(one.decode(MAX_POINTS), Some([1U, 2, 15]))
  assert_eq(one.pos, 4)
  let two = cursor([0x44, 3, 0, 0x21, 0x0f])
  assert_eq(two.decode(MAX_POINTS), Some([1U, 2, 15]))
  assert_eq(two.pos, 5)
  let four = cursor([0x04, 3, 0, 0, 0, 0x21, 0x0f])
  assert_eq(four.decode(MAX_POINTS), Some([1U, 2, 15]))
  assert_eq(four.pos, 7)
}

///|
test "unstuff takes values of 1 to 31 bits and at least one of them" {
  let bytes = [0x01, 0x00, 0x00, 0xc0, 0xff, 0xff, 0xff, 0x3f]
  let c = cursor(bytes)
  assert_eq(c.unstuff(2, 31), Some([0x40000001U, 0x7fffffff]))
  assert_eq(c.pos, 8)
  assert_eq(cursor(bytes).unstuff(1, 32), None)
  assert_eq(cursor(bytes).unstuff(1, 0), None)
  assert_eq(cursor(bytes).unstuff(0, 1), None)
  assert_eq(cursor(bytes).unstuff(-1, 1), None)
}

///|
test "the bit stuffer unpacks MAX_POINTS values and refuses one more" {
  let data = FixedArray::make(5 + 0x80004, b'\xff')
  data[0] = b'\x01'
  put32(data, 1, 0x400000)
  let c = { data, pos: 0, end: data.length(), }
  guard c.decode(MAX_POINTS) is Some(out) else { fail("refused") }
  assert_eq(out.length(), 0x400000)
  assert_eq(out[0], 1U)
  assert_eq(out[0x3fffff], 1U)
  assert_eq(c.pos, 5 + 0x80000)
  put32(data, 1, 0x400001)
  assert_eq({ data, pos: 0, end: data.length(), }.decode(MAX_POINTS), None)
}

///|
test "the bit stuffer takes at most `max` values, none for a negative `max`" {
  assert_eq(cursor([0x80, 0]).decode(0), Some([]))
  assert_eq(cursor([0x80, 0]).decode(-1), None)
  assert_eq(cursor([0x80, 3]).decode(3), Some([0U, 0, 0]))
  assert_eq(cursor([0x80, 3]).decode(2), None)
}

///|
test "segments adds each section's minimum to its values" {
  let c = cursor([0x83, 3, 0xc5, 0x01, 0x81, 2, 0x02, 0x80, 1, 0x82, 1, 3])
  assert_eq(c.segments(), Some([5U, 6, 0, 10]))
  assert_eq(c.pos, 12)
  let tight = cursor([0x80, 3, 0x80, 1, 0x80, 1, 0x80, 1])
  assert_eq(tight.segments(), Some([0U, 0, 0]))
  assert_eq(cursor([0x80, 4, 0x80, 1, 0x80, 1, 0x80, 1]).segments(), None)
  assert_eq(cursor([0x80]).segments(), None)
}

///|
test "segments refuses sections of more than MAX_POINTS values in all" {
  let full = [0x80, 2, 0x00, 0, 0, 0x40, 0, 0x80, 1]
  assert_eq(cursor(full).segments(), None)
  full[8] = 0
  guard cursor(full).segments() is Some(out) else { fail("refused") }
  assert_eq(out.length(), 0x400000)
}

///|
test "the bit stuffer unpacks values across word boundaries" {
  // Ten 7-bit values 0, 13, 26, ... packed from the low bits.
  let values = Array::makei(10, fn(i) { (i * 13).reinterpret_as_uint() })
  let words = FixedArray::make(3, 0U)
  for i, v in values {
    let bit = i * 7
    words[bit / 32] = words[bit / 32] | (v << (bit % 32))
    if bit % 32 + 7 > 32 {
      words[bit / 32 + 1] = words[bit / 32 + 1] | (v >> (32 - bit % 32))
    }
  }
  let data = FixedArray::make(2 + 9, b'\x00')
  data[0] = (7 | (2 << 6)).to_byte()
  data[1] = b'\x0a'
  for k in 0..<9 {
    data[2 + k] = ((words[k / 4] >> (8 * (k % 4))) & 0xffU)
      .reinterpret_as_int()
      .to_byte()
  }
  let c = { data, pos: 0, end: data.length(), }
  guard c.decode(MAX_POINTS) is Some(out) else { fail("refused") }
  assert_eq(Array::makei(10, fn(i) { out[i] }), values)
  assert_eq(c.pos, 11)
  let short = { data, pos: 0, end: 10, }
  assert_true(short.decode(MAX_POINTS) is None)
}

///|
test "the bit stuffer's table mode maps indexes through the table and its 0" {
  // Table [0, 9, 300] (9 bits each, the 0 left out), indexes 2 bits: 1 0 2 2 1.
  let data = [
    (9 | 32 | (2 << 6)).to_byte(),
    b'\x05',
    b'\x03',
    (9 & 0xff).to_byte(),
    ((300 << 1) & 0xff).to_byte(),
    ((300 >> 7) & 0xff).to_byte(),
    (1 | (0 << 2) | (2 << 4) | (2 << 6)).to_byte(),
    b'\x01',
  ]
  let fixed = FixedArray::from_array(data)
  let c = { data: fixed, pos: 0, end: fixed.length(), }
  guard c.decode(MAX_POINTS) is Some(out) else { fail("refused") }
  assert_eq(out, [9U, 0, 300, 300, 9])
  // An index past the table is refused.
  fixed[6] = (3 | (0 << 2)).to_byte()
  assert_true(
    { data: fixed, pos: 0, end: fixed.length(), }.decode(MAX_POINTS) is None,
  )
  // A table size byte of 0 or 1 holds no values.
  fixed[2] = b'\x01'
  assert_true(
    { data: fixed, pos: 0, end: fixed.length(), }.decode(MAX_POINTS) is None,
  )
  fixed[2] = b'\x00'
  assert_true(
    { data: fixed, pos: 0, end: fixed.length(), }.decode(MAX_POINTS) is None,
  )
  assert_eq(cursor([9 | 32 | (2 << 6), 5]).decode(MAX_POINTS), None)
  // Table values of no bits.
  assert_eq(cursor([32 | (2 << 6), 2, 3, 0x02, 0x00]).decode(MAX_POINTS), None)
}

///|
test "the bit stuffer refuses counts past MAX_POINTS and a count size of 0" {
  let big = [b'\x00', b'\x01', b'\x00', b'\x40', b'\x00']
  let c = { data: FixedArray::from_array(big), pos: 0, end: 5, }
  assert_true(c.decode(MAX_POINTS) is None)
  let empty = FixedArray::from_array([(3 << 6).to_byte(), b'\x00'])
  assert_true({ data: empty, pos: 0, end: 2, }.decode(MAX_POINTS) is None)
  let zeros = FixedArray::from_array([(2 << 6).to_byte(), b'\x04'])
  guard { data: zeros, pos: 0, end: 2, }.decode(MAX_POINTS) is Some(out) else {
    fail("refused")
  }
  assert_eq(out, [0U, 0, 0, 0])
  let none = FixedArray::from_array([(1 | (2 << 6)).to_byte(), b'\x00'])
  assert_true({ data: none, pos: 0, end: 2, }.decode(MAX_POINTS) is None)
}

///|
test "decode_intensity decodes a table-mode array and refuses bad headers" {
  // Three values through table [0, 5]: 1 bit indexes 1 0 1, upscaled by 3.
  let lut = [3 | 32 | (2 << 6), 3, 2, 5, 5]
  let b = intensity_blob(3, 3, 3, lut)
  guard decode_intensity(b, 0, b.length()) is Some(values) else {
    fail("refused")
  }
  assert_eq(values, [15, 0, 15])
  assert_true(
    decode_intensity(intensity_blob(3, 0, 8, [1, 2, 3]), 0, 35) is None,
  )
  let stuffed = [1 | (2 << 6), 3, 5]
  assert_eq(
    decode_intensity(intensity_blob(3, 1, 1, stuffed), 0, 35),
    Some([1, 0, 1]),
  )
  assert_eq(decode_intensity(intensity_blob(3, 1, 17, stuffed), 0, 35), None)
  assert_true(decode_intensity(intensity_blob(0, 1, 8, [1]), 0, 33) is None)
  assert_true(
    decode_intensity(intensity_blob(4, 1, 8, [1, 2, 3]), 0, 35) is None,
  )
  let b = intensity_blob(3, 300, 8, [1, 2, 255])
  guard decode_intensity(b, 0, b.length()) is Some(values) else {
    fail("refused")
  }
  assert_eq(values, [300, 600, (255 * 300) & 0xffff])
  // A bit-stuffed array of another length than the header's count.
  let two = [1 | (2 << 6), 2, 3]
  assert_true(decode_intensity(intensity_blob(3, 1, 1, two), 0, 35) is None)
}

///|
test "decode_xyz refuses resealed blobs with inconsistent counts or sizes" {
  let b = hex(wb_xyz)
  let n = b.length()
  // More points in the header than the rows hold.
  let more = b.copy()
  put32(more, 96, 4)
  assert_true(decode_xyz(reseal(more), 0, n) is None)
  // Fewer.
  let fewer = b.copy()
  put32(fewer, 96, 2)
  assert_true(decode_xyz(reseal(fewer), 0, n) is None)
  // Past MAX_POINTS, and none.
  let huge = b.copy()
  put32(huge, 96, MAX_POINTS + 1)
  assert_true(decode_xyz(reseal(huge), 0, n) is None)
  let zero = b.copy()
  put32(zero, 96, 0)
  assert_true(decode_xyz(reseal(zero), 0, n) is None)
  // A blob size below the headers, or past the buffer.
  let small = b.copy()
  put32(small, 16, 50)
  assert_true(decode_xyz(small, 0, n) is None)
  let past = b.copy()
  put32(past, 16, n + 1)
  assert_true(decode_xyz(past, 0, n) is None)
  // A newer version.
  let newer = b.copy()
  newer[10] = b'\x02'
  assert_true(decode_xyz(newer, 0, n) is None)
  // Clean after all that: the original still decodes.
  assert_true(decode_xyz(b, 0, n) is Some(_))
}

///|
test "decode_rgb refuses resealed blobs with indexes past the colormap" {
  let b = hex(
    "436c757374657252474201001d35963730000000000000000a00000002000100faf0e60a141e00010100010100010100",
  )
  b[40] = b'\x02'
  assert_true(decode_rgb(reseal(b), 0, b.length()) is None)
  b[40] = b'\x01'
  b[31] = b'\x02'
  assert_true(decode_rgb(reseal(b), 0, b.length()) is None)
  b[31] = b'\x00'
  assert_true(decode_rgb(reseal(b), 0, b.length()) is Some(_))
  put32(b, 24, 11)
  assert_true(decode_rgb(reseal(b), 0, b.length()) is None)
}

///|
test "a short blob claiming millions of values is refused before they are made" {
  let claim = [b'\x00', b'\x00', b'\x00', b'\x40', b'\x00']
  let c = { data: FixedArray::from_array(claim), pos: 0, end: 5, }
  assert_true(c.decode(2) is None)
  let b = hex(wb_xyz)
  let blob = FixedArray::make(XYZ_HEADER_SIZE + 5, b'\x00')
  for i in 0..<XYZ_HEADER_SIZE {
    blob[i] = b[i]
  }
  for i in 0..<5 {
    blob[XYZ_HEADER_SIZE + i] = claim[i]
  }
  put32(blob, 16, blob.length())
  put32(blob, 20, 0)
  assert_true(decode_xyz(reseal(blob), 0, blob.length()) is None)
}

///|
test "corrupted and resealed copies never trap" {
  let blobs = [
    (Xyz, hex(wb_xyz)),
    (
      Rgb,
      hex(
        "436c757374657252474201001d35963730000000000000000a00000002000100faf0e60a141e00010100010100010100",
      ),
    ),
    (Intensity, intensity_blob(3, 3, 3, [3 | 32 | (2 << 6), 3, 2, 5, 5])),
  ]
  for blob in blobs {
    let (kind, src) = blob
    for i in 0..<src.length() {
      for bit in [0, 3, 7] {
        let copy = src.copy()
        copy[i] = (copy[i].to_int() ^ (1 << bit)).to_byte()
        // The blob size (bytes 16 to 23) must stay in the buffer for the checksum.
        let resealed = if i < 16 || i >= 24 { reseal(copy) } else { copy }
        let _ = decode(kind, resealed, 0, resealed.length())
      }
    }
  }
}

///|
/// An RGB blob of `payload` bytes after its 32-byte header.
fn rgb_blob(
  n : Int32,
  colors : Int32,
  compression : Int32,
  payload : Array[Int32],
) -> FixedArray[Byte] {
  let b = FixedArray::make(32 + payload.length(), b'\x00')
  let key = "ClusterRGB"
  for i in 0..<10 {
    b[i] = key.code_unit_at(i).to_int().to_byte()
  }
  b[10] = b'\x01'
  put32(b, 16, b.length())
  put32(b, 24, n)
  b[28] = (colors & 0xff).to_byte()
  b[29] = (colors >> 8).to_byte()
  b[31] = compression.to_byte()
  for i, v in payload {
    b[32 + i] = v.to_byte()
  }
  reseal(b)
}

///|
/// Lower corner (1, 2, 3), upper (1.75, 3, 4), max errors (0.125, 0.25, 0.5); rows of 2 and 1
/// points at y steps 1 and 3, x steps 1, 3 and 5, z steps 0, 2 and 1.
/// Esri's C API decodes it to the values expected below.
let hand_xyz : String = "4c4550434320202020200100f299485f7e00000000000000000000000000f03f00000000000000400000000000000840000000000000fc3f00000000000008400000000000001040000000000000c03f000000000000d03f000000000000e03f030000000000000080018202098001820206810101830308018001820318"

///|
/// `hand_xyz`'s header over `n` points and another payload.
fn hand_xyz_with(n : Int32, payload : Array[Int32]) -> FixedArray[Byte] {
  let src = hex(hand_xyz)
  let b = FixedArray::make(XYZ_HEADER_SIZE + payload.length(), b'\x00')
  for i in 0..<XYZ_HEADER_SIZE {
    b[i] = src[i]
  }
  put32(b, 16, b.length())
  put32(b, 96, n)
  for i, v in payload {
    b[XYZ_HEADER_SIZE + i] = v.to_byte()
  }
  reseal(b)
}

///|
test "has_key matches each kind's 10 bytes at the start offset" {
  let keys = [
    (Xyz, "004c455043432020202020"),
    (Rgb, "00436c7573746572524742"),
    (Intensity, "00496e74656e7369747920"),
    (FlagBytes, "00466c6167427974657320"),
  ]
  for k in keys {
    for other in keys {
      assert_eq(has_key(hex(other.1), 1, k.0), k.0 == other.0)
    }
    for i in 1..<11 {
      let b = hex(k.1)
      b[i] = (b[i].to_int() ^ 1).to_byte()
      assert_eq(has_key(b, 1, k.0), false)
    }
  }
}

///|
test "check_blob returns the blob's size, or -1 for a bad range, key, version, size or checksum" {
  let b = hex(wb_xyz)
  let n = b.length()
  assert_eq(n, 130)
  assert_eq(check_blob(b, 0, n, Xyz, XYZ_HEADER_SIZE), 130)
  assert_eq(check_blob(b, 0, n + 1, Xyz, XYZ_HEADER_SIZE), -1)
  assert_eq(check_blob(b, -1, n, Xyz, XYZ_HEADER_SIZE), -1)
  assert_eq(check_blob(b, 0, n, Rgb, RGB_HEADER_SIZE), -1)
  let padded = FixedArray::make(n + 9, b'\x00')
  for i, v in b {
    padded[5 + i] = v
  }
  assert_eq(check_blob(padded, 5, n + 4, Xyz, XYZ_HEADER_SIZE), 130)
  assert_eq(check_blob(padded, 5, n + 5, Xyz, XYZ_HEADER_SIZE), -1)
  assert_eq(check_blob(padded, 5, n - 1, Xyz, XYZ_HEADER_SIZE), -1)
  for i in 0..<10 {
    let key = b.copy()
    key[i] = (key[i].to_int() ^ 1).to_byte()
    assert_eq(check_blob(key, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  }
  let version = b.copy()
  version[10] = b'\x00'
  assert_eq(check_blob(version, 0, n, Xyz, XYZ_HEADER_SIZE), 130)
  version[10] = b'\x02'
  assert_eq(check_blob(version, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  version[10] = b'\x00'
  version[11] = b'\x01'
  assert_eq(check_blob(version, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  let size = b.copy()
  put32(size, 16, n + 1)
  assert_eq(check_blob(size, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  put32(size, 16, XYZ_HEADER_SIZE - 1)
  assert_eq(check_blob(size, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  put32(size, 16, n)
  put32(size, 20, 1)
  assert_eq(check_blob(size, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  put32(size, 20, -1)
  assert_eq(check_blob(size, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  for at in [12, 24, n - 1] {
    let sum = b.copy()
    sum[at] = (sum[at].to_int() ^ 0x80).to_byte()
    assert_eq(check_blob(sum, 0, n, Xyz, XYZ_HEADER_SIZE), -1)
  }
  let header = hand_xyz_with(1, [])
  assert_eq(check_blob(header, 0, XYZ_HEADER_SIZE, Xyz, XYZ_HEADER_SIZE), -1)
}

///|
test "decode_xyz scales the steps by twice the max errors and stops at the upper corner" {
  let b = hex(hand_xyz)
  assert_eq(
    decode_xyz(b, 0, b.length()),
    Some([1.25, 2.5, 3.0, 1.75, 2.5, 4.0, 1.75, 3.0, 4.0]),
  )
  let one = [
    0x80, 1, 0x80, 1, 0x80, 1, 0x81, 1, 1, 0x80, 1, 0x80, 1, 0x80, 1, 0x80, 1,
  ]
  let b = hand_xyz_with(1, one)
  assert_eq(decode_xyz(b, 0, b.length()), Some([1.0, 2.0, 3.0]))
}

///|
test "decode_xyz refuses no points and arrays shorter than its rows" {
  let ys = [0x80, 1, 0x82, 2, 0x09]
  let rows = [0x80, 1, 0x82, 2, 0x06]
  let xs = [0x81, 1, 0x01, 0x83, 3, 0x08, 0x01]
  let zs = [0x80, 1, 0x82, 3, 0x18]
  assert_eq(hand_xyz_with(3, [..ys, ..rows, ..xs, ..zs]), hex(hand_xyz))
  let none = [0x80, 0]
  let b = hand_xyz_with(0, [..none, ..none, ..none, ..none])
  assert_eq(decode_xyz(b, 0, b.length()), None)
  let two_xs = [0x81, 1, 0x01, 0x83, 2, 0x08]
  let b = hand_xyz_with(3, [..ys, ..rows, ..two_xs, ..zs])
  assert_eq(decode_xyz(b, 0, b.length()), None)
  let two_zs = [0x80, 1, 0x82, 2, 0x08]
  let b = hand_xyz_with(3, [..ys, ..rows, ..xs, ..two_zs])
  assert_eq(decode_xyz(b, 0, b.length()), None)
  let one_row = [0x80, 1, 0x82, 1, 0x02]
  let b = hand_xyz_with(3, [..ys, ..one_row, ..xs, ..zs])
  assert_eq(decode_xyz(b, 0, b.length()), None)
  let b = hand_xyz_with(3, [..ys, ..rows, ..xs, ..zs, 0])
  assert_eq(decode_xyz(b, 0, b.length()), None)
}

///|
test "decode_rgb reads one raw color, the first color of a constant map and indexes" {
  let raw = hex(
    "436c757374657252474201000834117d23000000000000000100000000000000090807",
  )
  assert_eq(raw, rgb_blob(1, 0, 0, [9, 8, 7]))
  guard decode_rgb(raw, 0, raw.length()) is Some(rgb) else { fail("refused") }
  assert_eq(bytes_of(rgb), [9, 8, 7])
  let same = hex(
    "436c757374657252474201000d3c22e526000000000000000200000002000001090807010203",
  )
  guard decode_rgb(same, 0, same.length()) is Some(rgb) else { fail("refused") }
  assert_eq(bytes_of(rgb), [9, 8, 7, 9, 8, 7])
  let map = hex(
    "436c757374657252474201000c42379029000000000000000300000002000000090807010203010001",
  )
  guard decode_rgb(map, 0, map.length()) is Some(rgb) else { fail("refused") }
  assert_eq(bytes_of(rgb), [1, 2, 3, 9, 8, 7, 1, 2, 3])
}

///|
test "decode_rgb refuses no points, short or long payloads and Huffman-coded indexes" {
  let refused = [
    rgb_blob(0, 1, 1, [9, 8, 7]),
    rgb_blob(4, 0, 0, [1, 2, 3, 4, 5, 6, 7, 8, 9]),
    rgb_blob(1, 0, 0, [9, 8, 7, 6]),
    rgb_blob(1, 1, 1, [9]),
    rgb_blob(1, 1, 1, [9, 8, 7, 6]),
    rgb_blob(3, 2, 0, [9, 8, 7, 1, 2, 3, 1, 0]),
    rgb_blob(3, 2, 0, [9, 8, 7, 1, 2, 3, 1, 0, 1, 0]),
    rgb_blob(3, 2, 2, [9, 8, 7, 1, 2, 3, 1, 0, 1]),
  ]
  for b in refused {
    assert_eq(decode_rgb(b, 0, b.length()), None)
  }
}

///|
test "decode_rgb reads MAX_POINTS colors and refuses one more" {
  let b = rgb_blob(MAX_POINTS, 1, 1, [9, 8, 7])
  guard decode_rgb(b, 0, b.length()) is Some(rgb) else { fail("refused") }
  assert_eq(rgb.length(), 3 * 0x400000)
  assert_eq(rgb[3 * 0x400000 - 1], b'\x07')
  let b = rgb_blob(MAX_POINTS + 1, 1, 1, [9, 8, 7])
  assert_eq(decode_rgb(b, 0, b.length()), None)
}

///|
test "decode_intensity reads one value or MAX_POINTS, and refuses none or a count past 2^31" {
  let b = intensity_blob(1, 1, 8, [7])
  assert_eq(decode_intensity(b, 0, b.length()), Some([7]))
  let b = intensity_blob(0, 1, 0, [0x80, 0])
  assert_eq(decode_intensity(b, 0, b.length()), None)
  let b = intensity_blob(0x400000, 1, 0, [0x00, 0, 0, 0x40, 0])
  guard decode_intensity(b, 0, b.length()) is Some(values) else {
    fail("refused")
  }
  assert_eq(values.length(), 0x400000)
  let b = intensity_blob(-0x7fffffff, 1, 16, [1, 2])
  assert_eq(decode_intensity(b, 0, b.length()), None)
}

///|
test "decode_intensity leaves 16-bit values unscaled" {
  let b = intensity_blob(3, 7, 16, [0x34, 0x12, 0x78, 0x56, 0xbc, 0x9a])
  assert_eq(decode_intensity(b, 0, b.length()), Some([0x1234, 0x5678, 0x9abc]))
}

///|
test "store_u32 writes 4 little-endian bytes" {
  let out = FixedArray::make(6, b'\xee')
  store_u32(out, 1, 0x12345678)
  assert_eq(bytes_of(out), [0xee, 0x78, 0x56, 0x34, 0x12, 0xee])
  store_u32(out, 2, -2)
  assert_eq(bytes_of(out), [0xee, 0x78, 0xfe, 0xff, 0xff, 0xff])
}

///|
test "decode writes every double and 16-bit value in little-endian order, at any start" {
  let b = hex(hand_xyz)
  guard decode(Xyz, b, 0, b.length()) is Some(out) else { fail("refused") }
  assert_eq(
    out,
    hex(
      "0300000000000000000000000000f43f00000000000004400000000000000840000000000000fc3f00000000000004400000000000001040000000000000fc3f00000000000008400000000000001040",
    ),
  )
  let i = intensity_blob(3, 1, 16, [0x34, 0x12, 0x78, 0x56, 0xbc, 0x9a])
  let want = [3, 0, 0, 0, 0, 0, 0, 0, 0x34, 0x12, 0x78, 0x56, 0xbc, 0x9a]
  guard decode(Intensity, i, 0, i.length()) is Some(out) else {
    fail("refused")
  }
  assert_eq(bytes_of(out), want)
  let padded = FixedArray::make(i.length() + 9, b'\xff')
  for k, v in i {
    padded[5 + k] = v
  }
  guard decode(Intensity, padded, 5, i.length() + 4) is Some(out) else {
    fail("refused")
  }
  assert_eq(bytes_of(out), want)
  let r = rgb_blob(3, 2, 0, [9, 8, 7, 1, 2, 3, 1, 0, 1])
  let padded = FixedArray::make(r.length() + 9, b'\xff')
  for k, v in r {
    padded[5 + k] = v
  }
  guard decode(Rgb, padded, 5, r.length() + 4) is Some(out) else {
    fail("refused")
  }
  assert_eq(bytes_of(out), [3, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 9, 8, 7, 1, 2, 3])
}
