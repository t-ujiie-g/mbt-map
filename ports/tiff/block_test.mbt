///|
/// The bits of `codes` (each a code and its width), most significant first, in bytes.
fn code_bits(codes : Array[(Int32, Int32)]) -> Bytes {
  let bits = []
  for c in codes {
    for k in 0..<c.1 {
      bits.push((c.0 >> (c.1 - 1 - k)) & 1)
    }
  }
  while bits.length() % 8 != 0 {
    bits.push(0)
  }
  Bytes::makei(bits.length() / 8, i => {
    let mut v = 0
    for k in 0..<8 {
      v = (v << 1) | bits[i * 8 + k]
    }
    v.to_byte()
  })
}

///|
fn fixed(b : Bytes) -> FixedArray[Byte] {
  FixedArray::makei(b.length(), i => b[i])
}

///|
test "lzw decodes a code naming the entry it is about to add" {
  let data = nine_bit_codes([256, 97, 258, 257])
  assert_eq(arr(@tiff.lzw(data, 10)), [b'a', b'a', b'a'])
  assert_eq(arr(@tiff.lzw(data, 2)), [b'a', b'a'])
}

///|
test "lzw adds an entry after a literal zero" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 0, 65, 258, 257]), 10)), [
    0, 65, 0, 65,
  ])
}

///|
test "lzw ends with its data when no end code comes, missing bits read as zeros" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 1, 2, 3, 4, 5, 6, 7]), 10)), [
    1, 2, 3, 4, 5, 6, 7,
  ])
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 97]), 10)), [97, 0])
}

///|
test "lzw starts its table again at a clear code and ends at an end code after one" {
  assert_eq(
    arr(@tiff.lzw(nine_bit_codes([256, 97, 98, 256, 99, 100, 258, 257]), 10)),
    [97, 98, 99, 100, 99, 100],
  )
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 257, 97]), 10)), [])
}

///|
test "lzw takes data that starts without a clear code, adding no entry for its first code" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([97, 98, 258, 257]), 10)), [
    97, 98, 97, 98,
  ])
  assert_eq(arr(@tiff.lzw(nine_bit_codes([97, 98, 259, 257]), 10)), [
    97, 98, 98, 98,
  ])
}

///|
/// A clear code and then literal codes `k * 7 % 256` that fill the table: 254 of 9 bits,
/// 512 of 10, 1024 of 11 and 2048 of 12, and `more` of 12 bits after those.
fn filling_codes(more : Int32) -> Array[(Int32, Int32)] {
  let codes = [(256, 9)]
  for k in 1..<=(254 + 512 + 1024 + 2048 + more) {
    let width = if k <= 254 {
      9
    } else if k <= 254 + 512 {
      10
    } else if k <= 254 + 512 + 1024 {
      11
    } else {
      12
    }
    codes.push((k * 7 % 256, width))
  }
  codes
}

///|
test "lzw widens its codes at 511, 1023 and 2047 entries and stays at 12 bits" {
  let codes = filling_codes(3)
  let literals = codes.length() - 1
  codes.append([(300, 12), (4000, 12), (257, 12)])
  let out = arr(@tiff.lzw(code_bits(codes), 5000))
  assert_eq(out.length(), literals + 4)
  assert_eq(
    out[:literals].to_owned(),
    Array::makei(literals, i => ((i + 1) * 7).to_byte()),
  )
  assert_eq(out[literals:].to_owned(), [45, 52, 89, 96])
}

///|
test "lzw adds no entry to a full table" {
  let codes = filling_codes(0)
  codes.push((4095, 12))
  assert_eq(
    error_of(() => @tiff.lzw(code_bits(codes), 5000) |> ignore),
    "malformed TIFF at 5408: invalid LZW code 4095",
  )
}

///|
test "lzw repeats a literal zero for a code naming the entry it is about to add" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 0, 258, 257]), 10)), [0, 0, 0])
}

///|
test "lzw reads a whole byte of bits past its data as zeros" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 1, 2, 3, 4, 5, 6]), 10)), [
    1, 2, 3, 4, 5, 6, 0,
  ])
}

///|
test "lzw reads no code once it has the size asked" {
  assert_eq(arr(@tiff.lzw(nine_bit_codes([256, 97, 98, 256, 300]), 2)), [
    b'a', b'b',
  ])
}

///|
test "packbits copies 1 to 128 literal bytes and repeats a byte 2 to 128 times" {
  assert_eq(arr(@tiff.packbits(b"\x00a", 10)), [b'a'])
  let literals = Array::makei(128, i => i.to_byte())
  assert_eq(
    arr(@tiff.packbits(Bytes::from_array([b'\x7f'] + literals), 200)),
    literals,
  )
  assert_eq(arr(@tiff.packbits(b"\xffz\x00q", 10)), [b'z', b'z', b'q'])
  assert_eq(arr(@tiff.packbits(b"\x81z", 200)), Array::make(128, b'z'))
}

///|
test "packbits stops at the end of truncated data and at the size asked" {
  assert_eq(arr(@tiff.packbits(b"", 10)), [])
  assert_eq(arr(@tiff.packbits(b"\x02ab", 10)), [b'a', b'b'])
  assert_eq(arr(@tiff.packbits(b"\x00a\xfd", 10)), [b'a'])
  assert_eq(arr(@tiff.packbits(b"\x02abc", 2)), [b'a', b'b'])
  assert_eq(arr(@tiff.packbits(b"\x00a\x00b\x00c", 2)), [b'a', b'b'])
  assert_eq(arr(@tiff.packbits(b"\x02abc", 0)), [])
}

///|
test "unpredict adds whole samples of each byte order, carrying between their bytes" {
  let le = fixed(b"\xff\x00\x01\x00\x01\x00\x01\x00")
  @tiff.unpredict(le, 2, 2, 1, 2, 2, true)
  assert_eq(arr(le), [0xff, 0x00, 0x01, 0x00, 0x00, 0x01, 0x02, 0x00])
  let be = fixed(b"\x00\xff\x00\x01\x00\x01\x00\x01")
  @tiff.unpredict(be, 2, 2, 1, 2, 2, false)
  assert_eq(arr(be), [0x00, 0xff, 0x00, 0x01, 0x01, 0x00, 0x00, 0x02])
  let long = fixed(b"\x00\x00\xff\xff\x00\x00\x00\x01")
  @tiff.unpredict(long, 2, 2, 1, 1, 4, false)
  assert_eq(arr(long), [0x00, 0x00, 0xff, 0xff, 0x00, 0x01, 0x00, 0x00])
  let wrap = fixed(b"\xff\x02\x01")
  @tiff.unpredict(wrap, 2, 3, 1, 1, 1, true)
  assert_eq(arr(wrap), [0xff, 0x01, 0x02])
}

///|
test "unpredict adds each sample to the same sample of the pixel before" {
  let rgb = fixed(b"\x01\x0a\x64\x01\x01\x01\x05\x32\x96\x01\x01\x01")
  @tiff.unpredict(rgb, 2, 2, 2, 3, 1, true)
  assert_eq(arr(rgb), [1, 10, 100, 2, 11, 101, 5, 50, 150, 6, 51, 151])
}

///|
test "unpredict takes a block of fewer rows than its height, or of none" {
  let one = fixed(b"\x01\x01\x01")
  @tiff.unpredict(one, 2, 3, 2, 1, 1, true)
  assert_eq(arr(one), [1, 2, 3])
  let none : FixedArray[Byte] = []
  @tiff.unpredict(none, 2, 3, 2, 1, 1, true)
  assert_eq(arr(none), [])
}

///|
test "unpredict gives each row of 32-bit floats from its byte planes" {
  let f = fixed(
    b"\x3f\x01\x40\x80\x00\x00\x00\x00\xc0\x7f\x61\x20\x40\x00\x00\x00",
  )
  @tiff.unpredict(f, 3, 2, 2, 1, 4, false)
  assert_eq(arr(f), [
    0, 0, 0x80, 0x3f, 0, 0, 0, 0x40, 0, 0, 0xa0, 0xc0, 0, 0, 0xc0, 0x3f,
  ])
}

///|
test "unpack_bits gives samples of 9 to 16 bits two bytes and wider ones four" {
  let nine = @tiff.unpack_bits(fixed(b"\xff\xc0\x40"), 9, 2, 1, 1)
  assert_eq(arr(nine), [0xff, 0x01, 0x01, 0x01])
  let seventeen = @tiff.unpack_bits(fixed(b"\x80\x00\x80"), 17, 1, 1, 1)
  assert_eq(arr(seventeen), [0x01, 0x00, 0x01, 0x00])
  assert_eq(arr(@tiff.unpack_bits(fixed(b"\xab"), 8, 1, 1, 1)), [0xab])
  assert_eq(arr(@tiff.unpack_bits(fixed(b"\x12\x34"), 16, 1, 1, 1)), [
    0x34, 0x12,
  ])
}

///|
test "unpack_bits reads each row's samples of every pixel from a byte boundary" {
  let pairs = @tiff.unpack_bits(fixed(b"\x1b\xe4"), 2, 2, 2, 2)
  assert_eq(arr(pairs), [0, 1, 2, 3, 3, 2, 1, 0])
  let nibbles = @tiff.unpack_bits(fixed(b"\x12\x30\x45\x60"), 4, 3, 2, 1)
  assert_eq(arr(nibbles), [1, 2, 3, 4, 5, 6])
}

///|
test "unpack_bits names the byte of the first sample a short block lacks" {
  assert_eq(
    error_of(() => {
      @tiff.unpack_bits(fixed(b"\xab\xcd\xef\x01"), 12, 2, 2, 1) |> ignore
    }),
    "malformed TIFF at 3: a block shorter than its rows",
  )
}

///|
/// The band of the 3 x 2 image of `strip_tiff(extra)` after its block is read from `data`.
fn strip_band(
  extra : Array[(Int32, Int32, Int32, Int32)],
  data : Bytes,
  decoded : Bool,
  sample~ : Int32 = 0,
) -> Array[Byte] raise @tiff.TiffError {
  let (images, little) = @tiff.read_tiff(strip_tiff(extra))
  let w = @tiff.Window::new(images[0], little, 0, 0, 3, 2, [sample], 0)
  w.block(0, data, decoded)
  arr(w.bands[0])
}

///|
test "Window decodes LZW (5) and PackBits (32773) blocks, not ones the host decoded" {
  let lzw = nine_bit_codes([256, 97, 98, 258, 258, 257])
  assert_eq(strip_band([(259, 3, 1, 5)], lzw, false), [
    b'a', b'b', b'a', b'b', b'a', b'b',
  ])
  assert_eq(strip_band([(259, 3, 1, 32773)], b"\xfb\x07", false), [
    7, 7, 7, 7, 7, 7,
  ])
  for compression in [5, 8, 32773] {
    assert_eq(
      strip_band([(259, 3, 1, compression)], b"\xfb\x07\x01\x02\x03\x04", true),
      [0xfb, 7, 1, 2, 3, 4],
    )
  }
}

///|
test "Window decodes a block to the bytes of every sample of its pixels" {
  let two = [(258, 3, 2, 0x00080008), (277, 3, 1, 2), (259, 3, 1, 32773)]
  let data = b"\x0b\x01\x0a\x02\x0b\x03\x0c\x04\x0d\x05\x0e\x06\x0f"
  assert_eq(strip_band(two, data, false), [1, 2, 3, 4, 5, 6])
  assert_eq(strip_band(two, data, false, sample=1), [10, 11, 12, 13, 14, 15])
}

///|
test "Window decodes no more than the bytes of its block, one sample's with planar 2" {
  let codes = nine_bit_codes([256, 97, 98, 258, 258, 256, 300])
  assert_eq(strip_band([(259, 3, 1, 5)], codes, false), [
    b'a', b'b', b'a', b'b', b'a', b'b',
  ])
  let (images, little) = @tiff.read_tiff(
    tiff_file(true, false, [
      [
        field(true, 256, 3, [3]),
        field(true, 257, 3, [2]),
        field(true, 258, 3, [8, 8]),
        field(true, 259, 3, [5]),
        field(true, 273, 4, [8, 8]),
        field(true, 277, 3, [2]),
        field(true, 279, 4, [1, 1]),
        field(true, 284, 3, [2]),
      ],
    ]),
  )
  let w = @tiff.Window::new(images[0], little, 0, 0, 3, 2, [1], 0)
  w.block(1, codes, false)
  assert_eq(arr(w.bands[0]), [b'a', b'b', b'a', b'b', b'a', b'b'])
}
