///|
test "band_bytes follows geotiff's typed arrays" {
  assert_eq(
    [
      (1, 1),
      (1, 8),
      (1, 12),
      (1, 16),
      (1, 24),
      (1, 32),
      (2, 8),
      (2, 12),
      (2, 32),
      (3, 16),
      (3, 32),
      (3, 64),
      (3, 8),
      (4, 8),
      (1, 9),
      (1, 17),
      (1, 33),
      (1, 64),
      (2, 16),
      (2, 17),
      (2, 64),
      (3, 17),
      (0, 8),
    ].map(p => band_bytes(p.0, p.1)),
    [1, 1, 2, 2, 0, 4, 1, 0, 4, 4, 4, 8, 0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 0],
  )
}

///|
test "row_bytes rounds a row's bits up to whole bytes" {
  assert_eq(
    [(3L, 1), (8L, 1), (9L, 1), (3L, 12), (2L, 16), (0L, 8)].map(p => {
      row_bytes(p.0, p.1)
    }),
    [1L, 1L, 2L, 5L, 4L, 0L],
  )
}

///|
test "half_to_float keeps zeros, normals, subnormals, infinities and NaN" {
  assert_eq(
    [
      0x0000, 0x8000, 0x3c00, 0xc000, 0x7bff, 0x0400, 0x03ff, 0x0001, 0x8001, 0x7c00,
      0xfc00, 0x7e00,
    ].map(half_to_float),
    [
      0x00000000, 0x80000000, 0x3f800000, 0xc0000000, 0x477fe000, 0x38800000, 0x387fc000,
      0x33800000, 0xb3800000, 0x7f800000, 0xff800000, 0x7fc00000,
    ],
  )
}
