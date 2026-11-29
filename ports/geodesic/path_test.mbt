// Expected values computed with geographiclib-geodesic 2.2.0's polygons,
// inverse lines and direct problem (MIT License, Copyright (c) Charles Karney).

///|
fn expect_all(
  at : String,
  got : ArrayView[Double],
  want : ArrayView[Double],
  tol : Double,
) -> Unit raise {
  assert_eq(got.length(), want.length())
  for i, w in want {
    expect("\{at}[\{i}]", got[i], w, tol)
  }
}

///|
test "measure_path of a triangle and of a ring across the antimeridian" {
  let g = @geodesic.Geodesic::wgs84()
  let tri : FixedArray[Double] = [1.0, 2.0, 2.0, 1.0, 3.0, 3.0]
  expect_all(
    "closed triangle",
    g.measure_path(tri, true),
    [
      652827.2021630231, 18454562325.451195, 0.0, 156876.14940188668, 404431.721083237,
    ],
    0.5,
  )
  expect_all(
    "open triangle",
    g.measure_path(tri, false),
    [404431.721083237, nan, 0.0, 156876.14940188668, 404431.721083237],
    1.0e-7,
  )
  let quad : FixedArray[Double] = [
    170.0, 10.0, -170.0, 20.0, -150.0, -5.0, 175.0, -20.0,
  ]
  expect_all(
    "closed ring",
    g.measure_path(quad, true),
    [
      13441608.634571303, -11482423500653.715, 0.0, 2415318.018257704, 5941977.230615615,
      10078444.416751025,
    ],
    0.5,
  )
  expect_all(
    "open ring",
    g.measure_path(quad, false),
    [
      10078444.416751025, nan, 0.0, 2415318.018257704, 5941977.230615615, 10078444.416751025,
    ],
    1.0e-7,
  )
}

///|
test "measure_path of fewer than three vertices has no area" {
  let g = @geodesic.Geodesic::wgs84()
  expect_all(
    "two",
    g.measure_path(view([1.0, 2.0, 2.0, 1.0]), true),
    [313752.29880377336, 0.0, 0.0, 156876.14940188668],
    1.0e-7,
  )
  expect_all("one", g.measure_path(view([1, 2]), true), [0.0, 0.0, 0.0], 0)
  expect_all("none", g.measure_path(view([]), true), [0.0, 0.0], 0)
  expect_all("none, open", g.measure_path(view([]), false), [0.0, nan], 0)
  expect_all(
    "odd trailing value",
    g.measure_path(view([1, 2, 3]), true),
    [0.0, 0.0, 0.0],
    0,
  )
}

///|
test "densify follows each edge's geodesic, carrying the unrolled longitude on" {
  let g = @geodesic.Geodesic::wgs84()
  expect_all(
    "bent",
    g
    .densify(view([170.0, 10.0, -170.0, 20.0, -150.0, -5.0]), 500000, 100)
    .unwrap(),
    [
      170.0, 10.0, 173.85840276956804, 12.131530752329004, 177.77798953467786, 14.208283200020446,
      181.7687738019219, 16.219449848223245, 185.84002282591666, 18.153863521351848,
      190.0, 19.999999999999996, 192.68509911741063, 16.949281290630257, 195.28417544624557,
      13.8637775164817, 197.81494138546327, 10.750879062489155, 200.29398908534336,
      7.61736820405366, 202.7370479039762, 4.469576824182367, 205.15924058765626,
      1.3135287217998641, 207.57533615254664, -1.8449288653441243, 210.00000000000003,
      -4.999999999999999,
    ],
    1.0e-12,
  )
  expect_all(
    "far",
    g
    .densify(
      view([10.0, 10.0, 20.0, 30.0, 20.0, 30.0, -5.0, 40.0]),
      1000000,
      100,
    )
    .unwrap(),
    [
      10.0, 10.0, 13.068174715135411, 16.727975175538827, 16.360163132113428, 23.40418699752464,
      19.999999999999993, 30.000000000000004, 20.0, 29.999999999999996, 12.351642719985708,
      33.89173612650774, 4.025897753185276, 37.264485960348765, -5.000000000000014,
      39.99999999999999,
    ],
    1.0e-12,
  )
  expect_all(
    "one step",
    g
    .densify(view([170.0, 10.0, -170.0, 20.0, -150.0, -5.0]), 1.0e8, 100)
    .unwrap(),
    [
      170.0, 10.0, 190.0, 19.999999999999996, 210.00000000000003, -4.999999999999999,
    ],
    1.0e-12,
  )
}

///|
test "densify counts the points against max_points" {
  let g = @geodesic.Geodesic::wgs84()
  let bent : FixedArray[Double] = [170.0, 10.0, -170.0, 20.0, -150.0, -5.0]
  assert_eq(g.densify(bent, 500000, 14).unwrap().length(), 28)
  assert_true(g.densify(bent, 500000, 13) is None)
  assert_eq(g.densify(view([0, 0, 0, 0]), 10, 2).unwrap(), [0, 0, 0, 0])
  assert_true(g.densify(view([0, 0, 0, 0]), 10, 1) is None)
  assert_true(g.densify(view([0, 0, 1, 0]), -1, 1000) is None)
  assert_eq(g.densify(view([5, 6]), 10, 1).unwrap(), [5, 6])
  let repeated = view([0, 0, 10, 0, 10, 0])
  assert_eq(g.densify(repeated, 600000, 4).unwrap().length(), 8)
  assert_true(g.densify(repeated, 600000, 3) is None)
}

///|
test "circle around a point by the antimeridian and around a pole" {
  let g = @geodesic.Geodesic::wgs84()
  expect_all(
    "antimeridian",
    g.circle(179.9, 10, 50000, 4),
    [
      179.9, 10.452041614205204, -179.64395970291315, 9.999687605741055, 179.9, 9.547946134615449,
      179.44395970291316, 9.999687605741055, 179.9, 10.452041614205204,
    ],
    1.0e-13,
  )
  expect_all(
    "pole",
    g.circle(20, 90, 1000000, 3),
    [
      -160.0, 81.04623281595062, 80.0, 81.04623281595062, -39.99999999999999, 81.04623281595062,
      -160.0, 81.04623281595062,
    ],
    1.0e-13,
  )
  expect_all(
    "one point",
    g.circle(20, 30, 1000, 1),
    [20.0, 30.0090209948622, 20.0, 30.0090209948622],
    1.0e-13,
  )
}
