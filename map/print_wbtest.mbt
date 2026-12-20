///|
test "tile_affine reads a flat tile matrix as CSS px; compose and view_box undo it" {
  let m = FixedArray::make(16, 0.0)
  // 8192 units across 512 px of an 800 x 600 view, the tile's corner at (100, 50).
  m[0] = 512.0 / 8192.0 / 400.0
  m[5] = -512.0 / 8192.0 / 300.0
  m[12] = 100.0 / 400.0 - 1.0
  m[13] = 1.0 - 50.0 / 300.0
  m[15] = 1.0
  let t = tile_affine(m, 800.0, 600.0)
  let close = (a : FixedArray[Double], b : Array[Double]) => {
    let mut same = a.length() == b.length()
    for i, v in a {
      same = same && (v - b[i]).abs() < 1.0e-9
    }
    same
  }
  assert_true(close(t, [0.0625, 0, 0, 0.0625, 100, 50]))
  assert_true(
    close(compose([2.0, 0, 0, 3, 10, 20], t), [0.125, 0, 0, 0.1875, 210, 170]),
  )
  let (x0, y0, x1, y1) = view_box(t, 800.0, 600.0).unwrap()
  assert_true(close([x0, y0, x1, y1], [-1600.0, -800.0, 11200.0, 8800.0]))
  assert_eq(view_box([0.0, 0, 0, 0, 0, 0], 800.0, 600.0), None)
}
