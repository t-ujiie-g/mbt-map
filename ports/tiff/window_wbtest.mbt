///|
/// An image of `bits` per sample (unsigned unless `formats` says otherwise) in blocks.
fn image(
  width : Int32,
  height : Int32,
  block_width : Int32,
  block_height : Int32,
  tiled~ : Bool = true,
  bits~ : Array[Int32] = [8],
  formats~ : Array[Int32] = [],
  planar~ : Int32 = 1,
  predictor~ : Int32 = 1,
) -> Image {
  {
    width,
    height,
    tiled,
    block_width,
    block_height,
    samples: bits.length(),
    bits,
    formats: Array::makei(bits.length(), i => {
      if i < formats.length() {
        formats[i]
      } else {
        1
      }
    }),
    planar,
    compression: 1,
    predictor,
    photometric: -1,
    subfile: 0,
    old_subfile: 0,
    offsets: [],
    counts: [],
    pixel_scale: [],
    tiepoint: [],
    transform: [],
    epsg: 0,
    raster_type: 0,
    nodata: None,
    jpeg_tables: None,
  }
}

///|
let infinity : Double = 1.0 / 0.0

///|
let nan : Double = infinity - infinity

///|
fn band(w : Window, i : Int32) -> Array[Byte] {
  Array::makei(w.bands[i].length(), k => w.bands[i][k])
}

///|
fn message_of(f : () -> Unit raise TiffError) -> String {
  try f() catch {
    e => e.message()
  } noraise {
    _ => ""
  }
}

///|
/// The six 2 x 2 tiles of a 6 x 4 image whose pixel at `x`, `y` is `y * 6 + x`.
let six_tiles : Array[Bytes] = [
  b"\x00\x01\x06\x07", b"\x02\x03\x08\x09", b"\x04\x05\x0a\x0b", b"\x0c\x0d\x12\x13",
  b"\x0e\x0f\x14\x15", b"\x10\x11\x16\x17",
]

///|
test "Window places a tiled image's blocks by column, then row" {
  let img = image(6, 4, 2, 2)
  assert_eq((img.across(), img.down()), (3, 2))
  let w = Window::new(img, true, 0, 0, 6, 4, [0], 0)
  for i in [5, 3, 4, 0, 2, 1] {
    w.block(i, six_tiles[i], false)
  }
  assert_eq(band(w, 0), Array::makei(24, i => i.to_byte()))
  assert_eq(
    message_of(() => w.block(6, six_tiles[0], false)),
    "malformed TIFF at 0: invalid block index 6",
  )
  assert_eq(
    message_of(() => w.block(-1, six_tiles[0], false)),
    "malformed TIFF at 0: invalid block index -1",
  )
}

///|
test "Window copies only the pixels of a block inside it" {
  let img = image(6, 4, 2, 2)
  let inner = Window::new(img, true, 1, 1, 5, 3, [0], 0)
  for i, tile in six_tiles {
    inner.block(i, tile, false)
  }
  assert_eq(band(inner, 0), [7, 8, 9, 10, 13, 14, 15, 16])
  let outer = Window::new(img, true, -1, -1, 7, 5, [0], 99)
  for i, tile in six_tiles {
    outer.block(i, tile, false)
  }
  assert_eq(band(outer, 0), [
    99, 99, 99, 99, 99, 99, 99, 99, 99, 0, 1, 2, 3, 4, 5, 99, 99, 6, 7, 8, 9, 10,
    11, 99, 99, 12, 13, 14, 15, 16, 17, 99, 99, 18, 19, 20, 21, 22, 23, 99, 99, 99,
    99, 99, 99, 99, 99, 99,
  ])
  let corner = Window::new(img, true, 0, 0, 2, 2, [0], 0)
  corner.block(5, b"", false)
  assert_eq(band(corner, 0), [0, 0, 0, 0])
}

///|
test "Window leaves what a tile holds past the image's edge" {
  let img = image(3, 3, 2, 2)
  assert_eq((img.across(), img.down(), img.rows(1)), (2, 2, 2))
  let w = Window::new(img, true, 0, 0, 4, 4, [0], 238.0)
  w.block(0, b"\x01\x02\x04\x05", false)
  w.block(1, b"\x03\x77\x06\x77", false)
  w.block(2, b"\x07\x08\x77\x77", false)
  w.block(3, b"\x09\x77\x77\x77", false)
  assert_eq(band(w, 0), [
    1, 2, 3, 0xee, 4, 5, 6, 0xee, 7, 8, 9, 0xee, 0xee, 0xee, 0xee, 0xee,
  ])
}

///|
test "the last strip of an image holds the rows left over" {
  let img = image(3, 5, 3, 2, tiled=false)
  assert_eq((img.across(), img.down()), (1, 3))
  assert_eq((img.rows(0), img.rows(1), img.rows(2)), (2, 2, 1))
  assert_eq(image(3, 4, 3, 2, tiled=false).rows(1), 2)
  let w = Window::new(img, true, 0, 0, 3, 5, [0], 0)
  w.block(0, b"\x01\x02\x03\x04\x05\x06", false)
  w.block(1, b"\x07\x08\x09\x0a\x0b\x0c", false)
  w.block(2, b"\x0d\x0e\x0f", false)
  assert_eq(band(w, 0), Array::makei(15, i => (i + 1).to_byte()))
}

///|
test "across and down round a partial block up and count an exact fit once" {
  let partial = image(5, 3, 4, 2)
  assert_eq((partial.across(), partial.down()), (2, 2))
  let exact = image(8, 4, 4, 2)
  assert_eq((exact.across(), exact.down()), (2, 2))
}

///|
test "sample_bytes rounds bits up to whole bytes" {
  let img = image(1, 1, 1, 1, bits=[1, 8, 9, 16, 17, 64])
  assert_eq(Array::makei(6, i => img.sample_bytes(i)), [1, 1, 2, 2, 3, 8])
}

///|
test "pixel_bytes sums the samples of a pixel, or takes one sample's with planar 2" {
  let chunky = image(1, 1, 1, 1, bits=[8, 16])
  assert_eq((chunky.pixel_bytes(0), chunky.pixel_bytes(1)), (3, 3))
  let planes = image(1, 1, 1, 1, bits=[8, 16], planar=2)
  assert_eq((planes.pixel_bytes(0), planes.pixel_bytes(1)), (1, 2))
}

///|
test "Window splits a pixel's samples into bands in the order asked" {
  let img = image(2, 1, 2, 1, bits=[8, 16])
  let data = b"\x11\x22\x33\x44\x55\x66"
  let le = Window::new(img, true, 0, 0, 2, 1, [1, 0], 0)
  le.block(0, data, false)
  assert_eq(band(le, 0), [0x22, 0x33, 0x55, 0x66])
  assert_eq(band(le, 1), [0x11, 0x44])
  assert_eq(
    message_of(() => le.block(1, data, false)),
    "malformed TIFF at 0: invalid block index 1",
  )
  let be = Window::new(img, false, 0, 0, 2, 1, [1, 0], 0)
  be.block(0, data, false)
  assert_eq(band(be, 0), [0x33, 0x22, 0x66, 0x55])
  assert_eq(band(be, 1), [0x11, 0x44])
  let third = Window::new(
    image(1, 1, 1, 1, bits=[8, 16, 8]),
    true,
    0,
    0,
    1,
    1,
    [2],
    0,
  )
  third.block(0, b"\x01\x02\x03\x04", false)
  assert_eq(band(third, 0), [4])
}

///|
test "Window gives big-endian 32-bit samples as little-endian" {
  let w = Window::new(image(1, 1, 1, 1, bits=[32]), false, 0, 0, 1, 1, [0], 0)
  w.block(0, b"\x01\x02\x03\x04", false)
  assert_eq(band(w, 0), [4, 3, 2, 1])
}

///|
test "with planar 2 a block holds one sample, the samples' blocks in turn" {
  let img = image(2, 1, 2, 1, bits=[8, 16], planar=2)
  let w = Window::new(img, true, 0, 0, 2, 1, [0, 1], 0)
  w.block(1, b"\x22\x33\x55\x66", false)
  assert_eq(band(w, 0), [0, 0])
  assert_eq(band(w, 1), [0x22, 0x33, 0x55, 0x66])
  w.block(0, b"\x11\x44", false)
  assert_eq(band(w, 0), [0x11, 0x44])
  assert_eq(band(w, 1), [0x22, 0x33, 0x55, 0x66])
  assert_eq(
    message_of(() => w.block(2, b"\x11\x44", false)),
    "malformed TIFF at 0: invalid block index 2",
  )
}

///|
test "predictor 2 differences each sample from the pixel before" {
  let chunky = image(3, 1, 3, 1, bits=[8, 8], predictor=2)
  let w = Window::new(chunky, true, 0, 0, 3, 1, [0, 1], 0)
  w.block(0, b"\x01\x0a\x01\x01\x01\x01", false)
  assert_eq(band(w, 0), [1, 2, 3])
  assert_eq(band(w, 1), [10, 11, 12])
  let planes = image(3, 1, 3, 1, bits=[8, 8], planar=2, predictor=2)
  let p = Window::new(planes, true, 0, 0, 3, 1, [0, 1], 0)
  p.block(1, b"\x0a\x01\x01", false)
  assert_eq(band(p, 1), [10, 11, 12])
}

///|
test "predictor 3 gives little-endian floats whatever the file's byte order" {
  let single = image(2, 1, 2, 1, bits=[32], formats=[3], predictor=3)
  let w = Window::new(single, false, 0, 0, 2, 1, [0], 0)
  w.block(0, b"\x3f\x01\x40\x80\x00\x00\x00\x00", false)
  assert_eq(band(w, 0), [0, 0, 0x80, 0x3f, 0, 0, 0, 0x40])
  let double = image(1, 1, 1, 1, bits=[64], formats=[3], predictor=3)
  let d = Window::new(double, true, 0, 0, 1, 1, [0], 0)
  d.block(0, b"\x3f\xb9\x08\x00\x00\x00\x00\x00", false)
  assert_eq(band(d, 0), [0, 0, 0, 0, 0, 0, 0xf8, 0x3f])
}

///|
test "a predictor is refused for samples of different sizes, an unknown one ignored" {
  let mixed = (predictor : Int32) => {
    let img = image(1, 1, 1, 1, bits=[8, 16], predictor~)
    let w = Window::new(img, true, 0, 0, 1, 1, [0], 0)
    message_of(() => w.block(0, b"\x01\x02\x03", false))
  }
  let refused = "malformed TIFF at 0: a predictor needs samples of whole bytes, all of one size"
  assert_eq(mixed(2), refused)
  assert_eq(mixed(3), refused)
  assert_eq(mixed(1), "")
  let w = Window::new(image(3, 1, 3, 1, predictor=4), true, 0, 0, 3, 1, [0], 0)
  w.block(0, b"\x01\x01\x01", false)
  assert_eq(band(w, 0), [1, 1, 1])
}

///|
test "Window unpacks samples narrower than a byte, a short last strip too" {
  let img = image(3, 3, 3, 2, tiled=false, bits=[1])
  let w = Window::new(img, true, 0, 0, 3, 3, [0], 0)
  w.block(0, b"\xa0\x40", false)
  w.block(1, b"\xe0", false)
  assert_eq(band(w, 0), [1, 0, 1, 0, 1, 0, 1, 1, 1])
}

///|
test "Window gives 12-bit samples of a big-endian file as little-endian" {
  let w = Window::new(image(2, 1, 2, 1, bits=[12]), false, 0, 0, 2, 1, [0], 0)
  w.block(0, b"\xab\xcd\xef", false)
  assert_eq(band(w, 0), [0xbc, 0x0a, 0xef, 0x0d])
}

///|
test "Window unpacks every sample of a pixel, or one sample's block with planar 2" {
  let chunky = Window::new(
    image(2, 1, 2, 1, bits=[4, 4]),
    true,
    0,
    0,
    2,
    1,
    [0, 1],
    0,
  )
  chunky.block(0, b"\xab\xcd", false)
  assert_eq(band(chunky, 0), [0x0a, 0x0c])
  assert_eq(band(chunky, 1), [0x0b, 0x0d])
  let planes = Window::new(
    image(3, 1, 3, 1, bits=[4, 4], planar=2),
    true,
    0,
    0,
    3,
    1,
    [0, 1],
    0,
  )
  planes.block(1, b"\xab\xc0", false)
  assert_eq(band(planes, 1), [0x0a, 0x0b, 0x0c])
}

///|
test "Window widens half floats of either byte order" {
  let img = image(2, 1, 2, 1, bits=[16], formats=[3])
  let be = Window::new(img, false, 0, 0, 2, 1, [0], 0)
  be.block(0, b"\x3c\x00\xc0\x00", false)
  assert_eq(band(be, 0), [0, 0, 0x80, 0x3f, 0, 0, 0, 0xc0])
  let le = Window::new(img, true, 0, 0, 2, 1, [0], 0.1)
  assert_eq(band(le, 0), [0xcd, 0xcc, 0xcc, 0x3d, 0xcd, 0xcc, 0xcc, 0x3d])
  le.block(0, b"\x00\x3c\x00\xc0", false)
  assert_eq(band(le, 0), [0, 0, 0x80, 0x3f, 0, 0, 0, 0xc0])
}

///|
test "Window names the first pixel a short block lacks" {
  let w = Window::new(image(2, 1, 2, 1, bits=[16]), true, 0, 0, 2, 1, [0], 0)
  assert_eq(
    message_of(() => w.block(0, b"\x01\x02\x03", false)),
    "malformed TIFF at 2: a block shorter than its pixels",
  )
  w.block(0, b"\x01\x02\x03\x04", false)
  assert_eq(band(w, 0), [1, 2, 3, 4])
}

///|
test "Window::new takes an empty window and refuses one turned inside out" {
  let img = image(2, 2, 2, 2)
  assert_eq(Window::new(img, true, 1, 0, 1, 1, [0], 0).bands[0].length(), 0)
  assert_eq(Window::new(img, true, 0, 1, 1, 1, [0], 0).bands[0].length(), 0)
  assert_eq(
    message_of(() => Window::new(img, true, 0, 2, 1, 1, [0], 0) |> ignore),
    "malformed TIFF at 0: invalid window",
  )
  assert_eq(
    message_of(() => Window::new(img, true, 0, 0, 1, 1, [-1], 0) |> ignore),
    "malformed TIFF at 0: invalid sample index -1",
  )
}

///|
test "Window::new takes sides up to 268435456 pixels" {
  let img = image(2, 2, 2, 2)
  let large = "malformed TIFF at 0: a window too large"
  assert_eq(
    Window::new(img, true, 0, 0, 268435456, 0, [0], 0).bands[0].length(),
    0,
  )
  assert_eq(
    message_of(() => {
      Window::new(img, true, 0, 0, 268435457, 0, [0], 0) |> ignore
    }),
    large,
  )
  assert_eq(
    Window::new(img, true, 0, 0, 0, 268435456, [0], 0).bands[0].length(),
    0,
  )
  assert_eq(
    message_of(() => {
      Window::new(img, true, 0, 0, 0, 268435457, [0], 0) |> ignore
    }),
    large,
  )
}

///|
test "Window::new fills bands with a value in the samples' format, zero for NaN" {
  let wide = Window::new(
    image(2, 1, 2, 1, bits=[16]),
    true,
    0,
    0,
    2,
    1,
    [0],
    300,
  )
  assert_eq(band(wide, 0), [0x2c, 0x01, 0x2c, 0x01])
  let signed = image(1, 1, 1, 1, formats=[2])
  assert_eq(band(Window::new(signed, true, 0, 0, 1, 1, [0], -1), 0), [0xff])
  let float = image(1, 1, 1, 1, bits=[32], formats=[3])
  assert_eq(band(Window::new(float, true, 0, 0, 1, 1, [0], 1.5), 0), [
    0, 0, 0xc0, 0x3f,
  ])
  assert_eq(band(Window::new(float, true, 0, 0, 1, 1, [0], nan), 0), [
    0, 0, 0, 0,
  ])
}

///|
test "Window::empty fills one block's pixels, with zero for NaN" {
  let w = Window::new(image(4, 2, 2, 2), true, 0, 0, 4, 2, [0], 0)
  w.empty(1, 7)
  assert_eq(band(w, 0), [0, 0, 7, 7, 0, 0, 7, 7])
  assert_eq(
    message_of(() => w.empty(2, 7)),
    "malformed TIFF at 0: invalid block index 2",
  )
  let float = image(1, 1, 1, 1, bits=[32], formats=[3])
  let f = Window::new(float, true, 0, 0, 1, 1, [0], 1.5)
  f.empty(0, nan)
  assert_eq(band(f, 0), [0, 0, 0, 0])
  f.empty(0, -2.5)
  assert_eq(band(f, 0), [0, 0, 0x20, 0xc0])
}

///|
/// The bytes `store` writes for value 1 of a band of two values, each `size` bytes.
fn stored(format : Int32, size : Int32, v : Double) -> Array[Byte] raise {
  let b = FixedArray::make(size * 2, b'\xee')
  store(b, 1, format, size, v)
  for k in 0..<size {
    assert_eq(b[k], b'\xee')
  }
  Array::makei(size, k => b[size + k])
}

///|
test "store truncates toward zero and wraps integers as a typed array does" {
  assert_eq(stored(1, 1, 1.5), [1])
  assert_eq(stored(2, 1, -1.5), [0xff])
  assert_eq(stored(1, 1, 300), [0x2c])
  assert_eq(stored(1, 2, 70000), [0x70, 0x11])
  assert_eq(stored(1, 4, 4294967301), [5, 0, 0, 0])
  assert_eq(stored(1, 4, 305419896), [0x78, 0x56, 0x34, 0x12])
  assert_eq(stored(2, 4, -2), [0xfe, 0xff, 0xff, 0xff])
  assert_eq(stored(2, 2, -65537), [0xff, 0xff])
}

///|
test "store writes zero for integers that are not finite" {
  assert_eq(stored(1, 1, nan), [0])
  assert_eq(stored(1, 2, infinity), [0, 0])
  assert_eq(stored(2, 2, -infinity), [0, 0])
}

///|
test "store writes floats by their bits, rounded to float32 in four bytes" {
  assert_eq(stored(3, 4, 1.5), [0, 0, 0xc0, 0x3f])
  assert_eq(stored(3, 4, 0.1), [0xcd, 0xcc, 0xcc, 0x3d])
  assert_eq(stored(3, 4, infinity), [0, 0, 0x80, 0x7f])
  assert_eq(stored(3, 8, 0.1), [0x9a, 0x99, 0x99, 0x99, 0x99, 0x99, 0xb9, 0x3f])
  assert_eq(stored(3, 8, -infinity), [0, 0, 0, 0, 0, 0, 0xf0, 0xff])
}

///|
test "with planar 2 the blocks of a sample follow all those of the sample before" {
  let img = image(4, 1, 2, 1, bits=[8, 8], planar=2)
  let w = Window::new(img, true, 0, 0, 4, 1, [0, 1], 0)
  w.block(3, b"\x07\x08", false)
  w.block(1, b"\x03\x04", false)
  assert_eq(band(w, 0), [0, 0, 3, 4])
  assert_eq(band(w, 1), [0, 0, 7, 8])
  assert_eq(
    message_of(() => w.block(4, b"\x07\x08", false)),
    "malformed TIFF at 0: invalid block index 4",
  )
}

///|
test "predictor 2 adds the samples of a big-endian file in its byte order" {
  let img = image(2, 1, 2, 1, bits=[16], predictor=2)
  let w = Window::new(img, false, 0, 0, 2, 1, [0], 0)
  w.block(0, b"\x00\xff\x00\x01", false)
  assert_eq(band(w, 0), [0xff, 0x00, 0x00, 0x01])
}

///|
test "Window::new counts the bytes of its samples against the limit" {
  let img = image(2, 2, 2, 2, bits=[16])
  assert_eq(
    message_of(() => {
      Window::new(img, true, 0, 0, 20000, 10000, [0], 0) |> ignore
    }),
    "malformed TIFF at 0: a window too large",
  )
}
