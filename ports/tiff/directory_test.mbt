///|
/// `values` as integers of `size` bytes each, in the byte order asked.
fn ints(little : Bool, size : Int32, values : Array[Int32]) -> Array[Byte] {
  let a = []
  for v in values {
    for k in 0..<size {
      let shift = (if little { k } else { size - 1 - k }) * 8
      a.push(if shift < 32 { (v >> shift).to_byte() } else { b'\x00' })
    }
  }
  a
}

///|
/// `values` as IEEE doubles in the byte order asked.
fn doubles(little : Bool, values : Array[Double]) -> Array[Byte] {
  let a = []
  for v in values {
    let bits = v.reinterpret_as_int64()
    for k in 0..<8 {
      let shift = (if little { k } else { 7 - k }) * 8
      a.push((bits >> shift).to_byte())
    }
  }
  a
}

///|
/// An IFD entry of tag, field type, count and the bytes of its values.
type Field = (Int32, Int32, Int32, Array[Byte])

///|
/// The entry of `tag` holding `values` as BYTE (1), SHORT (3), LONG (4) or LONG8 (16).
fn field(
  little : Bool,
  tag : Int32,
  ty : Int32,
  values : Array[Int32],
) -> Field {
  let size = match ty {
    1 => 1
    3 => 2
    4 => 4
    _ => 8
  }
  (tag, ty, values.length(), ints(little, size, values))
}

///|
/// A TIFF (a BigTIFF with `big`) in the byte order asked: its IFDs one after another from
/// the header on, each followed by the values that do not fit in its entries.
fn tiff_file(little : Bool, big : Bool, ifds : Array[Array[Field]]) -> Bytes {
  let word = if big { 8 } else { 4 }
  let count_size = if big { 8 } else { 2 }
  let a : Array[Byte] = if little { [b'I', b'I'] } else { [b'M', b'M'] }
  a.append(ints(little, 2, [if big { 43 } else { 42 }]))
  if big {
    a.append(ints(little, 2, [8, 0]))
  }
  a.append(ints(little, word, [a.length() + word]))
  for i, entries in ifds {
    let after = a.length() +
      count_size +
      entries.length() * (4 + 2 * word) +
      word
    let tail = []
    a.append(ints(little, count_size, [entries.length()]))
    for e in entries {
      a.append(ints(little, 2, [e.0, e.1]))
      a.append(ints(little, word, [e.2]))
      if e.3.length() <= word {
        a.append(e.3)
        for _ in e.3.length()..<word {
          a.push(b'\x00')
        }
      } else {
        a.append(ints(little, word, [after + tail.length()]))
        tail.append(e.3)
      }
    }
    let next = if i + 1 < ifds.length() { after + tail.length() } else { 0 }
    a.append(ints(little, word, [next]))
    a.append(tail)
  }
  Bytes::from_array(a)
}

///|
/// What `read_tiff` says it needs of `b`, 0 when it reads it and -1 for another error.
fn needed(b : BytesView) -> Double {
  try @tiff.read_tiff(b) catch {
    Truncated(n) => n
    Invalid(_, _) => -1
  } noraise {
    _ => 0
  }
}

///|
test "read_tiff reads the same directory in both byte orders, TIFF and BigTIFF" {
  for little in [true, false] {
    for big in [false, true] {
      let (images, order) = @tiff.read_tiff(
        tiff_file(little, big, [
          [
            field(little, 256, 3, [5]),
            field(little, 257, 4, [3]),
            field(little, 258, 3, [8, 16]),
            field(little, 259, 3, [5]),
            field(little, 277, 3, [2]),
            field(little, 322, 3, [4]),
            field(little, 323, 4, [2]),
            field(little, 324, 4, [100, 200, 300, 70000]),
            field(little, 325, 4, [10, 20, 30, 40]),
          ],
        ]),
      )
      assert_eq((order, images.length()), (little, 1))
      let img = images[0]
      assert_eq(
        (img.width, img.height, img.tiled, img.block_width, img.block_height),
        (5, 3, true, 4, 2),
      )
      assert_eq((img.samples, img.bits, img.compression), (2, [8, 16], 5))
      assert_eq(
        (img.offsets, img.counts),
        ([100, 200, 300, 70000], [10, 20, 30, 40]),
      )
    }
  }
}

///|
test "a BigTIFF entry holds eight bytes of values, its offsets 64 bits" {
  for little in [true, false] {
    let high = ints(little, 4, [1])
    let low = ints(little, 4, [16])
    let offset = if little { low + high } else { high + low }
    let (images, _) = @tiff.read_tiff(
      tiff_file(little, true, [
        [
          field(little, 256, 3, [1]),
          field(little, 257, 3, [1]),
          field(little, 258, 3, [8, 16, 32, 64]),
          field(little, 277, 3, [4]),
          field(little, 322, 3, [1]),
          field(little, 323, 3, [1]),
          (324, 16, 1, offset),
          field(little, 325, 16, [5]),
          field(little, 339, 3, [1, 2, 3, 3, 9]),
        ],
      ]),
    )
    let img = images[0]
    assert_eq((img.bits, img.formats), ([8, 16, 32, 64], [1, 2, 3, 3]))
    assert_eq((img.offsets, img.counts), ([4294967312], [5]))
  }
}

///|
test "read_tiff reads each tag it takes by its number" {
  let le = (tag : Int32, ty : Int32, values : Array[Int32]) => {
    field(true, tag, ty, values)
  }
  let transform = Array::makei(16, i => i.to_double() + 0.5)
  let (images, _) = @tiff.read_tiff(
    tiff_file(true, false, [
      [
        le(254, 4, [1]),
        le(255, 3, [3]),
        le(256, 3, [1]),
        le(257, 3, [1]),
        le(258, 3, [8]),
        le(259, 3, [7]),
        le(262, 3, [2]),
        le(277, 3, [1]),
        le(284, 3, [2]),
        le(317, 3, [2]),
        le(322, 3, [16]),
        le(323, 3, [32]),
        le(324, 4, [1234]),
        le(325, 4, [56]),
        le(339, 3, [2]),
        (347, 7, 6, [b'\xff', b'\xd8', b'\x01', b'\x02', b'\xff', b'\xd9']),
        (33550, 12, 3, doubles(true, [0.5, 0.25, 0])),
        (33922, 12, 6, doubles(true, [0, 0, 0, 139.5, 35.25, 0])),
        (34264, 12, 16, doubles(true, transform)),
        le(34735, 3, [1, 1, 0, 2, 1025, 0, 1, 2, 3072, 0, 1, 6677]),
        (42113, 2, 6, [b'-', b'9', b'9', b'9', b'9', b'\x00']),
      ],
    ]),
  )
  let img = images[0]
  assert_eq((img.subfile, img.old_subfile), (1, 3))
  assert_eq((img.compression, img.photometric), (7, 2))
  assert_eq((img.planar, img.predictor, img.formats), (2, 2, [2]))
  assert_eq((img.tiled, img.block_width, img.block_height), (true, 16, 32))
  assert_eq((img.offsets, img.counts), ([1234], [56]))
  assert_eq(img.jpeg_tables, Some(b"\xff\xd8\x01\x02\xff\xd9"))
  assert_eq(img.pixel_scale, [0.5, 0.25, 0])
  assert_eq(img.tiepoint, [0, 0, 0, 139.5, 35.25, 0])
  assert_eq(img.transform, transform)
  assert_eq((img.epsg, img.raster_type), (6677, 2))
  assert_eq(img.nodata, Some("-9999\u{0}"))
}

///|
test "read_tiff gives geotiff's defaults for the tags a directory lacks" {
  let (images, _) = @tiff.read_tiff(
    tiff_file(true, false, [
      [
        field(true, 256, 3, [3]),
        field(true, 257, 3, [2]),
        field(true, 273, 4, [8]),
        field(true, 279, 4, [6]),
      ],
    ]),
  )
  let img = images[0]
  assert_eq((img.tiled, img.block_width, img.block_height), (false, 3, 2))
  assert_eq((img.samples, img.bits, img.formats, img.planar), (1, [0], [1], 1))
  assert_eq((img.compression, img.predictor, img.photometric), (1, 1, -1))
  assert_eq((img.subfile, img.old_subfile), (0, 0))
  assert_eq((img.pixel_scale, img.tiepoint, img.transform), ([], [], []))
  assert_eq((img.epsg, img.raster_type), (0, 0))
  assert_eq((img.nodata, img.jpeg_tables), (None, None))
}

///|
test "read_tiff reads a short ASCII no-data value from its entry" {
  let entries = tile_fields(1, 1, 1, 1)
  entries.push((42113, 2, 2, [b'7', b'\x00']))
  let img = @tiff.read_tiff(tiff_file(true, false, [entries])).0[0]
  assert_eq(img.nodata, Some("7\u{0}"))
}

///|
/// The entries of a little-endian image of 8-bit samples in tiles, one block offset given.
fn tile_fields(
  width : Int32,
  height : Int32,
  tile_width : Int32,
  tile_height : Int32,
) -> Array[Field] {
  [
    field(true, 256, 4, [width]),
    field(true, 257, 4, [height]),
    field(true, 258, 3, [8]),
    field(true, 322, 4, [tile_width]),
    field(true, 323, 4, [tile_height]),
    field(true, 324, 4, [8]),
    field(true, 325, 4, [1]),
  ]
}

///|
/// The image of `tile_fields(1, 1, 1, 1)` and `extra` entries.
fn with_fields(extra : Array[Field]) -> @tiff.Image raise @tiff.TiffError {
  @tiff.read_tiff(tiff_file(true, false, [tile_fields(1, 1, 1, 1) + extra])).0[0]
}

///|
test "read_tiff passes over entries of no values, unknown types and tags it does not take" {
  let img = with_fields([
    (259, 3, 0, ints(true, 2, [5])),
    (262, 14, 1, ints(true, 2, [3])),
    (270, 2, 1000, ints(true, 4, [0x7fffff00])),
    (317, 0, 0x7fffffff, ints(true, 2, [2])),
    (33550, 12, 0, []),
  ])
  assert_eq((img.compression, img.photometric, img.predictor), (1, -1, 1))
  assert_eq(img.pixel_scale, [])
}

///|
test "read_tiff takes 16777216 values of a tag and refuses one more" {
  assert_eq(@tiff.MAX_VALUES, 16777216)
  assert_eq(
    needed(
      tiff_file(true, false, [[(33550, 12, 16777216, ints(true, 4, [0]))]]),
    ),
    134217728,
  )
  assert_eq(
    read_error(
      tiff_file(true, false, [[(33550, 12, 16777217, ints(true, 4, [0]))]]),
    ),
    "malformed TIFF at 10: too many values",
  )
}

///|
test "read_tiff names the byte it needs past a truncated header or directory" {
  assert_eq(needed(b"II\x2a\x00\x08\x00\x00"), 16)
  assert_eq(needed(b"II\x2a\x00\x64\x00\x00\x00"), 102)
  assert_eq(needed(b"II\x2a\x00\x08\x00\x00\x00\x00\x10"), 49166)
  assert_eq(
    needed(b"II\x2b\x00\x08\x00\x00\x00\x10\x00\x00\x00\x00\x00\x00"),
    16,
  )
  let big = tiff_file(true, true, [[field(true, 256, 3, [1])]])
  assert_eq(big.length(), 52)
  assert_eq(needed(big[:16]), 24)
  assert_eq(needed(big[:24]), 52)
  assert_eq(needed(big[:51]), 52)
  assert_eq(read_error(big), "malformed TIFF at 16: invalid image size")
  let classic = tiff_file(true, false, [tile_fields(1, 1, 1, 1)])
  assert_eq(classic.length(), 98)
  assert_eq(needed(classic[:97]), 98)
  assert_eq(needed(classic), 0)
}

///|
test "read_tiff names the end of a tag's values past the bytes it has" {
  let entries = tile_fields(1, 1, 1, 1)
  entries.push((33550, 12, 3, ints(true, 4, [1000])))
  assert_eq(needed(tiff_file(true, false, [entries])), 1024)
  let held = tile_fields(1, 1, 1, 1)
  held.push((33550, 12, 3, doubles(true, [1, 2, 3])))
  let file = tiff_file(true, false, [held])
  assert_eq(needed(file), 0)
  assert_eq(needed(file[:file.length() - 1]), file.length().to_double())
}

///|
test "read_tiff refuses a BigTIFF header of other offset sizes or too many entries" {
  let header = (size : Int32, reserved : Int32, entries : Int32) => {
    let a = b"II\x2b\x00".to_array()
    a.append(ints(true, 2, [size, reserved]))
    a.append(ints(true, 8, [16]))
    a.append(ints(true, 8, [entries]))
    Bytes::from_array(a)
  }
  assert_eq(
    read_error(header(8, 1, 0)),
    "malformed TIFF at 4: unsupported BigTIFF offset size",
  )
  assert_eq(
    read_error(header(9, 0, 0)),
    "malformed TIFF at 4: unsupported BigTIFF offset size",
  )
  assert_eq(
    read_error(header(8, 0, 4097)),
    "malformed TIFF at 16: too many entries",
  )
  assert_eq(needed(header(8, 0, 4096)), 81952)
}

///|
test "read_tiff refuses mixed byte order marks and a big-endian file of another version" {
  assert_eq(
    read_error(b"IM\x2a\x00\x08\x00\x00\x00"),
    "malformed TIFF at 0: not a TIFF file",
  )
  assert_eq(
    read_error(b"MI\x00\x2a\x00\x00\x00\x08"),
    "malformed TIFF at 0: not a TIFF file",
  )
  assert_eq(
    read_error(b"MM\x2a\x00\x00\x00\x00\x08"),
    "malformed TIFF at 2: not a TIFF file",
  )
  assert_eq(
    read_error(b"MM\x00\x2a\x00\x00\x00\x00"),
    "malformed TIFF at 4: no image directory",
  )
}

///|
test "read_tiff reads 256 directories in file order and refuses one more" {
  let directories = (n : Int32) => {
    tiff_file(
      true,
      false,
      Array::makei(n, i => tile_fields(i + 1, 1, i + 1, 1)),
    )
  }
  let (images, _) = @tiff.read_tiff(directories(256))
  assert_eq(images.length(), 256)
  assert_eq((images[0].width, images[1].width, images[255].width), (1, 2, 256))
  assert_eq(
    read_error(directories(257)),
    "malformed TIFF at 0: too many image directories, or a loop of them",
  )
}

///|
test "read_tiff refuses a width or height of zero, below it or of 2^31" {
  let size = (ty : Int32, width : Int32, height : Int32) => {
    let entries = tile_fields(
      1,
      1,
      if width == 1 {
        1
      } else {
        1 << 25
      },
      if height == 1 {
        1
      } else {
        1 << 25
      },
    )
    entries[0] = (256, ty, 1, ints(true, 4, [width]))
    entries[1] = (257, ty, 1, ints(true, 4, [height]))
    entries[5] = field(true, 324, 1, Array::make(64, 0))
    entries[6] = field(true, 325, 1, Array::make(64, 0))
    read_error(tiff_file(true, false, [entries]))
  }
  let invalid = "malformed TIFF at 8: invalid image size"
  assert_eq(size(4, 0, 1), invalid)
  assert_eq(size(4, 1, 0), invalid)
  assert_eq(size(9, -1, 1), invalid)
  assert_eq(size(9, 1, -1), invalid)
  assert_eq(size(4, -2147483648, 1), invalid)
  assert_eq(size(4, 1, -2147483648), invalid)
  assert_eq(size(4, 0x7fffffff, 1), "")
  assert_eq(size(4, 1, 0x7fffffff), "")
}

///|
test "read_tiff takes 1 to 64 samples per pixel" {
  let samples = "malformed TIFF at 8: invalid samples per pixel"
  assert_eq(
    error_of(() => with_fields([field(true, 277, 3, [0])]) |> ignore),
    samples,
  )
  assert_eq(
    error_of(() => with_fields([(277, 8, 1, ints(true, 2, [-1]))]) |> ignore),
    samples,
  )
  assert_eq(
    error_of(() => with_fields([field(true, 277, 3, [65])]) |> ignore),
    samples,
  )
  let img = with_fields([field(true, 277, 3, [64])])
  assert_eq(
    (img.samples, img.bits.length(), img.bits[0], img.bits[63]),
    (64, 64, 8, 0),
  )
}

///|
test "read_tiff gives each sample its bits and format, checking only the samples there are" {
  let img = with_fields([
    field(true, 258, 3, [8, 16]),
    field(true, 277, 3, [3]),
    field(true, 339, 3, [2]),
  ])
  assert_eq((img.bits, img.formats), ([8, 16, 0], [2, 1, 1]))
  let more = with_fields([
    field(true, 258, 3, [1, 64, 99]),
    field(true, 277, 3, [2]),
    field(true, 339, 3, [1, 3, 7]),
  ])
  assert_eq((more.bits, more.formats), ([1, 64], [1, 3]))
  assert_eq(
    error_of(() => {
      with_fields([field(true, 258, 3, [8, 65]), field(true, 277, 3, [2])])
      |> ignore
    }),
    "malformed TIFF at 8: invalid bits per sample",
  )
}

///|
test "read_tiff takes planar configurations 1 and 2, a block per sample with 2" {
  let planar = (config : Int32, offsets : Int32, counts : Int32) => {
    error_of(() => {
      with_fields([
        field(true, 277, 3, [2]),
        field(true, 284, 3, [config]),
        field(true, 324, 4, Array::make(offsets, 8)),
        field(true, 325, 4, Array::make(counts, 1)),
      ])
      |> ignore
    })
  }
  let fewer = "malformed TIFF at 8: fewer block offsets than blocks"
  assert_eq(
    planar(0, 2, 2),
    "malformed TIFF at 8: invalid planar configuration",
  )
  assert_eq(planar(1, 1, 1), "")
  assert_eq(planar(2, 2, 2), "")
  assert_eq(planar(2, 1, 2), fewer)
  assert_eq(planar(2, 2, 1), fewer)
  assert_eq(planar(2, 3, 3), "")
}

///|
test "read_tiff refuses tiles of no size or more than 4096 pixels past the image" {
  let tile = (width : Int32, height : Int32) => {
    read_error(tiff_file(true, false, [tile_fields(1, 1, width, height)]))
  }
  let invalid = "malformed TIFF at 8: invalid tile size"
  assert_eq(tile(0, 1), invalid)
  assert_eq(tile(1, 0), invalid)
  assert_eq(tile(4097, 4097), "")
  assert_eq(tile(4098, 1), invalid)
  assert_eq(tile(1, 4098), invalid)
  let untiled = tile_fields(1, 1, 1, 1)
  untiled.remove(3) |> ignore
  assert_eq(read_error(tiff_file(true, false, [untiled])), invalid)
  let flat = tile_fields(1, 1, 1, 1)
  flat.remove(4) |> ignore
  assert_eq(read_error(tiff_file(true, false, [flat])), invalid)
}

///|
test "read_tiff takes blocks of 2^26 pixels and 2^28 bytes and refuses larger" {
  let block = (width : Int32, height : Int32, extra : Array[Field]) => {
    let entries = tile_fields(width, height, width, height)
    entries.remove(2) |> ignore
    read_error(tiff_file(true, false, [entries + extra]))
  }
  assert_eq(block(8192, 8192, [field(true, 258, 3, [8])]), "")
  assert_eq(
    block(8192, 8193, [field(true, 258, 3, [8])]),
    "malformed TIFF at 8: invalid tile size",
  )
  assert_eq(block(8192, 8192, [field(true, 258, 3, [32])]), "")
  assert_eq(
    block(7327, 7328, [field(true, 258, 3, [40])]),
    "malformed TIFF at 8: a block too large",
  )
  let planes = [
    field(true, 258, 3, Array::make(8, 32)),
    field(true, 277, 3, [8]),
    field(true, 284, 3, [2]),
    field(true, 324, 4, Array::make(8, 8)),
    field(true, 325, 4, Array::make(8, 1)),
  ]
  assert_eq(block(8192, 8192, planes), "")
}

///|
test "a strip is as wide as its image and no taller, the whole image without RowsPerStrip" {
  let strips = (extra : Array[Field]) => {
    let entries = [
      field(true, 256, 3, [3]),
      field(true, 257, 3, [5]),
      field(true, 273, 4, [8, 8, 8, 8, 8]),
      field(true, 279, 4, [1, 1, 1, 1, 1]),
      field(true, 322, 3, [64]),
      field(true, 323, 3, [64]),
      field(true, 324, 4, [77]),
    ]
    let img = @tiff.read_tiff(tiff_file(true, false, [entries + extra])).0[0]
    (img.tiled, img.block_width, img.block_height, img.offsets.length())
  }
  assert_eq(strips([]), (false, 3, 5, 5))
  assert_eq(strips([field(true, 278, 3, [0])]), (false, 3, 5, 5))
  assert_eq(strips([field(true, 278, 3, [2])]), (false, 3, 2, 5))
  assert_eq(strips([field(true, 278, 4, [100000])]), (false, 3, 5, 5))
}

///|
test "read_tiff refuses fewer offsets or byte counts than blocks" {
  let blocks = (offsets : Int32, counts : Int32) => {
    read_error(
      tiff_file(true, false, [
        [
          field(true, 256, 3, [3]),
          field(true, 257, 3, [5]),
          field(true, 273, 4, Array::make(offsets, 8)),
          field(true, 278, 3, [2]),
          field(true, 279, 4, Array::make(counts, 1)),
        ],
      ]),
    )
  }
  let fewer = "malformed TIFF at 8: fewer block offsets than blocks"
  assert_eq(blocks(3, 3), "")
  assert_eq(blocks(2, 3), fewer)
  assert_eq(blocks(3, 2), fewer)
}

///|
test "read_tiff refuses a directory without a width or a height" {
  for tag in [0, 1] {
    let entries = tile_fields(1, 1, 1, 1)
    entries.remove(tag) |> ignore
    assert_eq(
      read_error(tiff_file(true, false, [entries])),
      "malformed TIFF at 8: invalid image size",
    )
  }
}
