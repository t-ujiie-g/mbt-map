// Expected values computed with geographiclib-geodesic 2.2.0 (MIT License,
// Copyright (c) Charles Karney); inputs partly from its test/geodesictest.js.

///|
/// `r` must be `want` (lat2, lon2, azi2, s12, a12), `loose` times less closely
/// where the library's own tests allow more.
fn expect_position(
  at : String,
  r : @geodesic.Position,
  want : (Double, Double, Double, Double, Double),
  loose~ : Double = 1,
) -> Unit raise {
  expect("\{at} lat2", r.lat2, want.0, 1.0e-13 * loose)
  expect("\{at} lon2", r.lon2, want.1, 1.0e-13 * loose)
  expect("\{at} azi2", r.azi2, want.2, 1.0e-13 * loose)
  expect("\{at} s12", r.s12, want.3, 1.0e-8 * loose)
  expect("\{at} a12", r.a12, want.4, 1.0e-13 * loose)
}

///|
test "direct along the equator or a meridian stays on it" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(0.0, 0.0, 90.0, 1000000.0)",
    g.direct(0.0, 0.0, 90.0, 1000000.0),
    (0.0, 8.983152841195215, 90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(0.0, 0.0, -90.0, 1000000.0)",
    g.direct(0.0, 0.0, -90.0, 1000000.0),
    (0.0, -8.983152841195215, -90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(0.0, 0.0, 0.0, 1000000.0)",
    g.direct(0.0, 0.0, 0.0, 1000000.0),
    (9.042944436341475, 0.0, 0.0, 1000000.0, 9.01312368903118),
  )
  expect_position(
    "direct(0.0, 0.0, 180.0, 1000000.0)",
    g.direct(0.0, 0.0, 180.0, 1000000.0),
    (-9.042944436341475, 0.0, 180.0, 1000000.0, 9.01312368903118),
  )
  expect_position(
    "direct(0.0, 0.0, -180.0, 1000000.0)",
    g.direct(0.0, 0.0, -180.0, 1000000.0),
    (-9.042944436341475, 0.0, -180.0, 1000000.0, 9.01312368903118),
  )
  expect_position(
    "direct(50.0, 20.0, 180.0, 4434992.208449777)",
    g.direct(50.0, 20.0, 180.0, 4434992.208449777),
    (10.00000000000001, 20.0, 180.0, 4434992.208449777, 39.938076566635274),
  )
}

///|
test "direct takes azimuths and longitudes beyond one turn" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(0.0, 0.0, 270.0, 1000000.0)",
    g.direct(0.0, 0.0, 270.0, 1000000.0),
    (0.0, -8.983152841195215, -90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(0.0, 0.0, 450.0, 1000000.0)",
    g.direct(0.0, 0.0, 450.0, 1000000.0),
    (0.0, 8.983152841195215, 90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(0.0, 0.0, -630.0, 1000000.0)",
    g.direct(0.0, 0.0, -630.0, 1000000.0),
    (0.0, 8.983152841195215, 90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(60.0, 725.0, 30.0, 1000000.0)",
    g.direct(60.0, 725.0, 30.0, 1000000.0),
    (
      67.36225831236155, 16.669144789785165, 40.488173846974874, 1000000.0, 8.989093834199586,
    ),
  )
  expect_position(
    "direct(0.0, 179.0, 90.0, 1000000.0)",
    g.direct(0.0, 179.0, 90.0, 1000000.0),
    (0.0, -172.01684715880478, 90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(0.0, -179.0, -90.0, 1000000.0)",
    g.direct(0.0, -179.0, -90.0, 1000000.0),
    (0.0, 172.01684715880478, -90.0, 1000000.0, 9.013372974228556),
  )
  expect_position(
    "direct(10.0, -190.0, 45.0, 500000.0)",
    g.direct(10.0, -190.0, 45.0, 500000.0),
    (
      13.178676456668079, 173.2597725288983, 45.65529790999025, 500000.0, 4.50607375881658,
    ),
  )
}

///|
test "direct at azimuths of 30 and 45 degrees, where the sine and cosine are exact" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(0.0, 0.0, 45.0, 1000000.0)",
    g.direct(0.0, 0.0, 45.0, 1000000.0),
    (
      6.381348569778494, 6.37831185522787, 45.35593301973774, 1000000.0, 9.013248324927734,
    ),
  )
  expect_position(
    "direct(0.0, 0.0, 30.0, 1000000.0)",
    g.direct(0.0, 0.0, 30.0, 1000000.0),
    (
      7.823449370952087, 4.51953712241688, 30.309204148263362, 1000000.0, 9.013186005304114,
    ),
  )
  expect_position(
    "direct(0.0, 0.0, 60.0, 1000000.0)",
    g.direct(0.0, 0.0, 60.0, 1000000.0),
    (
      4.507744672041613, 7.795662143149352, 60.307297803503374, 1000000.0, 9.013310647902424,
    ),
  )
  expect_position(
    "direct(20.0, 5.0, -135.0, 3000000.0)",
    g.direct(20.0, 5.0, -135.0, 3000000.0),
    (
      0.09117149320759566, -13.68863369325068, -138.33883116086844, 3000000.0, 27.036462244255894,
    ),
  )
  expect_position(
    "direct(20.0, 5.0, 150.0, 3000000.0)",
    g.direct(20.0, 5.0, 150.0, 3000000.0),
    (
      -3.8160434010480837, 18.12409835054921, 151.8963656701892, 3000000.0, 27.037065676116256,
    ),
  )
  expect_position(
    "direct(20.0, 5.0, -120.0, 3000000.0)",
    g.direct(20.0, 5.0, -120.0, 3000000.0),
    (
      5.186496808172287, -18.207738376610397, -125.17055123299826, 3000000.0, 27.035242671427586,
    ),
  )
  expect_position(
    "direct(30.0, 0.0, 90.0, 1000000.0)",
    g.direct(30.0, 0.0, 90.0, 1000000.0),
    (
      29.59369977446077, 10.336182885653647, 95.1469180069355, 1000000.0, 9.005889205465278,
    ),
  )
  expect_position(
    "direct(-45.0, 0.0, 0.0, 1000000.0)",
    g.direct(-45.0, 0.0, 0.0, 1000000.0),
    (-35.99460798410296, 0.0, 0.0, 1000000.0, 9.000629987188928),
  )
}

///|
test "direct over zero, negative and more than half-way-round distances" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(0.0, 0.0, 0.0, 0.0)",
    g.direct(0.0, 0.0, 0.0, 0.0),
    (0.0, 0.0, 0.0, 0.0, 0.0),
  )
  expect_position(
    "direct(10.0, 20.0, 30.0, 0.0)",
    g.direct(10.0, 20.0, 30.0, 0.0),
    (10.000000000000002, 20.0, 29.999999999999996, 0.0, -6.212020862233431e-18),
  )
  expect_position(
    "direct(40.63972222, -73.77888889, 53.5, 5850000.0)",
    g.direct(40.63972222, -73.77888889, 53.5, 5850000.0),
    (
      49.014668928886515, 2.5610622586080893, 111.62946705296926, 5850000.0, 52.62675727337341,
    ),
  )
  expect_position(
    "direct(40.0, -75.0, -10.0, 20000000.0)",
    g.direct(40.0, -75.0, -10.0, 20000000.0),
    (
      -39.970412314864255, 105.08710533973971, -170.004357165337, 20000000.0, 179.96997381013315,
    ),
  )
  expect_position(
    "direct(-30.0, 10.0, 45.0, 15000000.0)",
    g.direct(-30.0, 10.0, 45.0, 15000000.0),
    (
      51.899558904402845, 135.87210548039005, 97.60543014069209, 15000000.0, 135.08188030528024,
    ),
  )
  expect_position(
    "direct(30.0, 10.0, 135.0, 35000000.0)",
    g.direct(30.0, 10.0, 135.0, 35000000.0),
    (
      51.88916568675758, -44.37259017446259, 97.70378193496771, 35000000.0, 315.15996889717945,
    ),
  )
  expect_position(
    "direct(30.0, 10.0, 135.0, -35000000.0)",
    g.direct(30.0, 10.0, 135.0, -35000000.0),
    (
      -4.564829930217314, 40.6929504227062, 142.0609553589063, -35000000.0, -315.1013383430979,
    ),
  )
  expect_position(
    "direct(-60.0, -100.0, -80.0, 95000000.0)",
    g.direct(-60.0, -100.0, -80.0, 95000000.0),
    (
      42.593337731815545, 151.59425723639217, -42.03032702624135, 95000000.0, 855.2245910707868,
    ),
  )
}

///|
test "direct from and through a pole" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(90.0, 10.0, 180.0, -1000000.0)",
    g.direct(90.0, 10.0, 180.0, -1000000.0),
    (81.04623281595062, -170.0, 0.0, -1000000.0, -8.983398035802884),
  )
  expect_position(
    "direct(-90.0, 10.0, 0.0, 1000000.0)",
    g.direct(-90.0, 10.0, 0.0, 1000000.0),
    (-81.04623281595062, 10.0, 0.0, 1000000.0, 8.983398035802884),
  )
  expect_position(
    "direct(90.0, 10.0, 0.0, 1000000.0)",
    g.direct(90.0, 10.0, 0.0, 1000000.0),
    (81.04623281595062, -170.0, 180.0, 1000000.0, 8.983398035802884),
  )
  expect_position(
    "direct(90.0, 10.0, 77.0, 1000000.0)",
    g.direct(90.0, 10.0, 77.0, 1000000.0),
    (81.04623281595062, 113.0, 180.0, 1000000.0, 8.983398035802884),
  )
  expect_position(
    "direct(0.0, 0.0, 0.0, 10001965.729312724)",
    g.direct(0.0, 0.0, 0.0, 10001965.729312724),
    (89.99999999999999, 180.0, 180.0, 10001965.729312724, 90.00000000000001),
  )
  expect_position(
    "direct(0.01777745589997, 30.0, 0.0, 10000000.0)",
    g.direct(0.01777745589997, 30.0, 0.0, 10000000.0),
    (90.0, -150.0, 180.0, 10000000.0, 89.98228214853997),
  )
  expect_position(
    "direct(45.0, 0.0, -3.0e-18, 10000000.0)",
    g.direct(45.0, 0.0, -3.0e-18, 10000000.0),
    (45.306319097990404, -180.0, -180.0, 10000000.0, 89.88610143063056),
  )
  expect_position(
    "direct(10.0, 0.0, 0.0, 15000000.0)",
    g.direct(10.0, 0.0, 0.0, 15000000.0),
    (35.21167470245527, 180.0, 180.0, 15000000.0, 134.91177952753836),
  )
}

///|
test "direct is NaN for a latitude out of range or a non-finite input, but for the longitude alone" {
  let g = @geodesic.Geodesic::wgs84()
  expect_position(
    "direct(0.0, 0.0, 90.0, inf)",
    g.direct(0.0, 0.0, 90.0, inf),
    (nan, nan, nan, inf, nan),
  )
  expect_position(
    "direct(0.0, 0.0, 90.0, nan)",
    g.direct(0.0, 0.0, 90.0, nan),
    (nan, nan, nan, nan, nan),
  )
  expect_position(
    "direct(0.0, 0.0, inf, 1000.0)",
    g.direct(0.0, 0.0, inf, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
  expect_position(
    "direct(0.0, 0.0, nan, 1000.0)",
    g.direct(0.0, 0.0, nan, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
  expect_position(
    "direct(0.0, inf, 90.0, 1000.0)",
    g.direct(0.0, inf, 90.0, 1000.0),
    (0.0, nan, 90.0, 1000.0, 0.009013372974228554),
  )
  expect_position(
    "direct(0.0, nan, 90.0, 1000.0)",
    g.direct(0.0, nan, 90.0, 1000.0),
    (0.0, nan, 90.0, 1000.0, 0.009013372974228554),
  )
  expect_position(
    "direct(inf, 0.0, 90.0, 1000.0)",
    g.direct(inf, 0.0, 90.0, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
  expect_position(
    "direct(nan, 0.0, 90.0, 1000.0)",
    g.direct(nan, 0.0, 90.0, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
  expect_position(
    "direct(91.0, 0.0, 90.0, 1000.0)",
    g.direct(91.0, 0.0, 90.0, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
  expect_position(
    "direct(-90.5, 0.0, 90.0, 1000.0)",
    g.direct(-90.5, 0.0, 90.0, 1000.0),
    (nan, nan, nan, 1000.0, nan),
  )
}

///|
test "direct on a sphere and on strongly flattened and prolate ellipsoids" {
  let sphere = @geodesic.Geodesic::new(6400000.0, 0.0).unwrap()
  let flat = @geodesic.Geodesic::new(6400000.0, 0.1).unwrap()
  let prolate = @geodesic.Geodesic::new(6400000.0, -0.1).unwrap()
  let g3 = @geodesic.Geodesic::new(6400000.0, -0.006666666666666667).unwrap()
  expect_position(
    "direct(1.0, 2.0, 10.0, 5000000.0)",
    sphere.direct(1.0, 2.0, 10.0, 5000000.0),
    (
      44.89063684339455, 11.938862244736535, 14.186022196888505, 5000000.0, 44.76232774459557,
    ),
  )
  expect_position(
    "direct(-40.0, 10.0, 35.0, 13000000.0)",
    sphere.direct(-40.0, 10.0, 35.0, 13000000.0),
    (
      57.97083814184758, 85.66536882371364, 55.942910204504265, 13000000.0, 116.38205213594847,
    ),
  )
  expect_position(
    "direct(1.0, 2.0, 10.0, 5000000.0)",
    flat.direct(1.0, 2.0, 10.0, 5000000.0),
    (
      51.434124142195124, 12.486884576686396, 15.178966424439388, 5000000.0, 48.5557069036816,
    ),
  )
  expect_position(
    "direct(-40.0, 10.0, 35.0, 13000000.0)",
    flat.direct(-40.0, 10.0, 35.0, 13000000.0),
    (
      64.28558376685451, 101.40704815310337, 75.97076512283888, 13000000.0, 125.28267281748224,
    ),
  )
  expect_position(
    "direct(30.0, 0.0, 90.0, -25000000.0)",
    flat.direct(30.0, 0.0, 90.0, -25000000.0),
    (
      -12.269296180359873, 133.76449858760677, 115.28510820472215, -25000000.0, -245.3806564184586,
    ),
  )
  expect_position(
    "direct(1.0, 2.0, 10.0, 5000000.0)",
    prolate.direct(1.0, 2.0, 10.0, 5000000.0),
    (
      38.91898512209421, 11.536818629112268, 13.427220914258488, 5000000.0, 41.283838271910476,
    ),
  )
  expect_position(
    "direct(-40.0, 10.0, 35.0, 13000000.0)",
    prolate.direct(-40.0, 10.0, 35.0, 13000000.0),
    (
      48.58895683414077, 75.41840341652606, 42.35970741246976, 13000000.0, 107.76651940655582,
    ),
  )
  expect_position(
    "direct(1.0, 2.0, 3.0, 4.0)",
    g3.direct(1.0, 2.0, 3.0, 4.0),
    (
      1.0000352889173088, 2.0000018744327046, 3.0000000327139387, 4.0, 0.00003557278326678762,
    ),
  )
}

///|
test "positions by arc length give the distance" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(-30.0, 10.0, 45.0)
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 0.0)",
    line.position(true, 0.0),
    (-30.000000000000004, 10.0, 44.99999999999999, 0.0, 0.0),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 30.0)",
    line.position(true, 30.0),
    (
      -7.232453363506363, 30.81580154011963, 38.15334188592604, 3329663.4358558776,
      30.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 90.0)",
    line.position(true, 90.0),
    (
      37.891665061594004, 73.3077774605153, 50.86271614158713, 9989118.373003248,
      90.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 135.5)",
    line.position(true, 135.5),
    (
      51.84236364996729, 136.5406716768975, 98.13134149532817, 15046485.194186155,
      135.5,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 180.0)",
    line.position(true, 180.0),
    (30.000000000000004, -170.3696861120084, 135.0, 19991318.35170409, 180.0),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 270.0)",
    line.position(true, 270.0),
    (
      -37.891665061594004, -107.0619086514931, 129.13728385841287, 29980436.72470734,
      270.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 400.0)",
    line.position(true, 400.0),
    (
      0.6839772520703356, 36.214534420333244, 37.80158357410385, 44421780.72026396,
      400.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, -60.0)",
    line.position(true, -60.0),
    (
      -51.36773147102546, -68.07421822427179, 101.57060865411285, -6668090.457484781,
      -60.0,
    ),
  )
}

///|
test "positions by arc on a flattened ellipsoid" {
  let g = @geodesic.Geodesic::new(6400000.0, 0.1).unwrap()
  let line = g.line(-30.0, 10.0, 45.0)
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 30.0)",
    line.position(true, 30.0),
    (
      -5.451901975142287, 28.911497315194335, 39.03288742368032, 3047567.9952180753,
      30.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, 135.5)",
    line.position(true, 135.5),
    (
      53.168257473994124, 130.82766254951676, 101.21014990690675, 14030338.004942006,
      135.5,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(true, -60.0)",
    line.position(true, -60.0),
    (
      -53.6314234427811, -61.57020711104498, 97.76699225649566, -6357061.280782375,
      -60.0,
    ),
  )
  expect_position(
    "line(-30.0, 10.0, 45.0).position(false, 7000000.0)",
    line.position(false, 7000000.0),
    (
      27.309255414206522, 52.427441956563996, 43.7805002289373, 7000000.0, 69.07733690764668,
    ),
  )
}

///|
test "a quarter turn north from the equator ends exactly on the pole" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(0.0, 0.0, 0.0)
  expect_position(
    "line(0.0, 0.0, 0.0).position(true, 90.0)",
    line.position(true, 90.0),
    (90.0, 0.0, 0.0, 10001965.729312724, 90.0),
  )
  expect_position(
    "line(0.0, 0.0, 0.0).position(true, -90.0)",
    line.position(true, -90.0),
    (-90.0, 0.0, 0.0, -10001965.729312724, -90.0),
  )
  expect_position(
    "line(0.0, 0.0, 0.0).position(true, 270.0)",
    line.position(true, 270.0),
    (-90.0, 0.0, 0.0, 30005897.18793817, 270.0),
  )
}

///|
test "a quarter turn from a pole ends on the equator" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(90.0, 10.0, 180.0)
  expect_position(
    "line(90.0, 10.0, 180.0).position(true, 90.0)",
    line.position(true, 90.0),
    (-8.575380548723794e-153, 10.0, 180.0, 10001965.729312724, 90.0),
  )
  expect_position(
    "line(90.0, 10.0, 180.0).position(true, 180.0)",
    line.position(true, 180.0),
    (-90.0, -170.0, 0.0, 20003931.458625447, 180.0),
  )
}

///|
test "unrolled positions keep counting the longitude past the antimeridian" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(40.0, -75.0, -10.0)
  expect_position(
    "line(40.0, -75.0, -10.0).position(false, 20000000.0, unroll=true)",
    line.position(false, 20000000.0, unroll=true),
    (
      -39.970412314864255, -254.9128946602603, -170.004357165337, 20000000.0, 179.96997381013315,
    ),
  )
  expect_position(
    "line(40.0, -75.0, -10.0).position(false, 20000000.0)",
    line.position(false, 20000000.0),
    (
      -39.970412314864255, 105.08710533973971, -170.004357165337, 20000000.0, 179.96997381013315,
    ),
  )
  expect_position(
    "line(40.0, -75.0, -10.0).position(false, 45000000.0, unroll=true)",
    line.position(false, 45000000.0, unroll=true),
    (
      81.01837506703109, -486.30742424257255, -58.261038096201176, 45000000.0, 404.89365208011765,
    ),
  )
  expect_position(
    "line(40.0, -75.0, -10.0).position(false, -30000000.0, unroll=true)",
    line.position(false, -30000000.0, unroll=true),
    (
      49.207293731747924, 120.26313444140354, -168.25835931861678, -30000000.0, -270.048221395862,
    ),
  )
}

///|
test "unrolled positions start from the longitude as given" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(60.0, 725.0, 30.0)
  expect_position(
    "line(60.0, 725.0, 30.0).position(false, 1000000.0, unroll=true)",
    line.position(false, 1000000.0, unroll=true),
    (
      67.36225831236155, 736.6691447897852, 40.488173846974874, 1000000.0, 8.989093834199586,
    ),
  )
  expect_position(
    "line(60.0, 725.0, 30.0).position(false, 1000000.0)",
    line.position(false, 1000000.0),
    (
      67.36225831236155, 16.669144789785165, 40.488173846974874, 1000000.0, 8.989093834199586,
    ),
  )
  expect_position(
    "line(60.0, 725.0, 30.0).position(true, 800.0, unroll=true)",
    line.position(true, 800.0, unroll=true),
    (
      35.384363386749726, 1587.2226724994505, 162.11735306425632, 88905806.7544393,
      800.0,
    ),
  )
  expect_position(
    "line(60.0, 725.0, 30.0).position(true, 800.0)",
    line.position(true, 800.0),
    (
      35.384363386749726, 147.2226724994505, 162.11735306425632, 88905806.7544393,
      800.0,
    ),
  )
}

///|
test "unrolled positions go west for a westward or barely negative azimuth" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(45.0, 0.0, -3.0e-18)
  expect_position(
    "line(45.0, 0.0, -3.0e-18).position(false, 10000000.0, unroll=true)",
    line.position(false, 10000000.0, unroll=true),
    (45.306319097990404, -180.0, -180.0, 10000000.0, 89.88610143063056),
  )
  expect_position(
    "line(45.0, 0.0, -3.0e-18).position(false, 10000000.0)",
    line.position(false, 10000000.0),
    (45.306319097990404, -180.0, -180.0, 10000000.0, 89.88610143063056),
  )
}

///|
test "unrolled positions along the equator turn with the arc" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.line(0.0, 170.0, -90.0)
  expect_position(
    "line(0.0, 170.0, -90.0).position(false, 2000000.0, unroll=true)",
    line.position(false, 2000000.0, unroll=true),
    (0.0, 152.03369431760956, -90.0, 2000000.0, 18.026745948457112),
  )
  expect_position(
    "line(0.0, 170.0, -90.0).position(true, 765.0, unroll=true)",
    line.position(true, 765.0, unroll=true),
    (0.0, -592.4350998414682, -90.0, 84873887.07727094, 765.0),
  )
  expect_position(
    "line(0.0, 170.0, -90.0).position(true, -765.0, unroll=true)",
    line.position(true, -765.0, unroll=true),
    (-0.0, 932.4350998414682, -90.0, -84873887.07727094, -765.0),
  )
  expect_position(
    "line(0.0, 170.0, -90.0).position(true, 765.0)",
    line.position(true, 765.0),
    (0.0, 127.56490015853183, -90.0, 84873887.07727094, 765.0),
  )
}

///|
test "inverse_line ends at the second point" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.inverse_line(40.6, -73.8, 49.01666667, 2.55)
  assert_eq((line.lat1, line.lon1), (40.6, -73.8))
  expect(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55) azi1",
    line.azi1,
    53.47021823943233,
    1.0e-13,
  )
  expect(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55) s13",
    line.s13,
    5853226.255613291,
    1.0e-8,
  )
  expect(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55) a13",
    line.a13,
    52.6558339255279,
    1.0e-13,
  )
  expect_position(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55).position(false, 5853226.255613291)",
    line.position(false, 5853226.255613291),
    (
      49.01666667, 2.5500000000000114, 111.59366951402322, 5853226.255613291, 52.65583392552791,
    ),
  )
  expect_position(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55).position(true, 52.6558339255279)",
    line.position(true, 52.6558339255279),
    (
      49.01666667, 2.5500000000000114, 111.59366951402322, 5853226.255613291, 52.6558339255279,
    ),
  )
  expect_position(
    "inverse_line(40.6, -73.8, 49.01666667, 2.55).position(false, 2000000.0)",
    line.position(false, 2000000.0),
    (
      49.34533441980595, -51.48308694133357, 69.38948561083839, 2000000.0, 17.996195695236707,
    ),
  )
}

///|
test "inverse_line across the antimeridian unrolls to the far longitude" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.inverse_line(10.0, 170.0, 20.0, -170.0)
  assert_eq((line.lat1, line.lon1), (10.0, 170.0))
  expect(
    "inverse_line(10.0, 170.0, 20.0, -170.0) azi1",
    line.azi1,
    60.42301753263243,
    1.0e-13,
  )
  expect(
    "inverse_line(10.0, 170.0, 20.0, -170.0) s13",
    line.s13,
    2415318.018257704,
    1.0e-8,
  )
  expect(
    "inverse_line(10.0, 170.0, 20.0, -170.0) a13",
    line.a13,
    21.76502462460723,
    1.0e-13,
  )
  expect_position(
    "inverse_line(10.0, 170.0, 20.0, -170.0).position(false, 2415318.018257704, unroll=true)",
    line.position(false, 2415318.018257704, unroll=true),
    (
      19.999999999999996, 190.0, 65.66931330456966, 2415318.018257704, 21.76502462460723,
    ),
  )
  expect_position(
    "inverse_line(10.0, 170.0, 20.0, -170.0).position(true, 21.76502462460723, unroll=true)",
    line.position(true, 21.76502462460723, unroll=true),
    (
      19.999999999999996, 190.0, 65.66931330456966, 2415318.018257704, 21.76502462460723,
    ),
  )
  expect_position(
    "inverse_line(10.0, 170.0, 20.0, -170.0).position(false, 2415318.018257704)",
    line.position(false, 2415318.018257704),
    (
      19.999999999999996, -170.0, 65.66931330456966, 2415318.018257704, 21.76502462460723,
    ),
  )
}

///|
test "inverse_line slightly west of south heads west" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.inverse_line(30.0, -1.0e-18, -31.0, 180.0)
  assert_eq((line.lat1, line.lon1), (30.0, -1.0e-18))
  expect(
    "inverse_line(30.0, -1.0e-18, -31.0, 180.0) azi1",
    line.azi1,
    -180.0,
    1.0e-13,
  )
  expect(
    "inverse_line(30.0, -1.0e-18, -31.0, 180.0) s13",
    line.s13,
    19893070.533059366,
    1.0e-8,
  )
  expect(
    "inverse_line(30.0, -1.0e-18, -31.0, 180.0) a13",
    line.a13,
    179.0016311001937,
    1.0e-13,
  )
  expect_position(
    "inverse_line(30.0, -1.0e-18, -31.0, 180.0).position(false, 10000000.0, unroll=true)",
    line.position(false, 10000000.0, unroll=true),
    (-60.231691922840945, -1.0e-18, -180.0, 10000000.0, 90.06543856931204),
  )
  expect_position(
    "inverse_line(30.0, -1.0e-18, -31.0, 180.0).position(false, 20000000.0, unroll=true)",
    line.position(false, 20000000.0, unroll=true),
    (-30.035465596745855, -180.0, -0.0, 20000000.0, 179.96459399382607),
  )
}

///|
test "inverse_line through the south pole" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.inverse_line(-5.0, -2.0e-15, -10.0, 180.0)
  assert_eq((line.lat1, line.lon1), (-5.0, -2.0e-15))
  expect(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0) azi1",
    line.azi1,
    -180.0,
    1.0e-13,
  )
  expect(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0) s13",
    line.s13,
    18345191.17433271,
    1.0e-8,
  )
  expect(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0) a13",
    line.a13,
    165.04953417459288,
    1.0e-13,
  )
  expect_position(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0).position(false, 20000000.0, unroll=true)",
    line.position(false, 20000000.0, unroll=true),
    (
      4.96444778098724, -180.0, -7.628903795672366e-15, 20000000.0, 179.96456519168876,
    ),
  )
  expect_position(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0).position(false, 18345191.17433271, unroll=true)",
    line.position(false, 18345191.17433271, unroll=true),
    (
      -10.000000000000012, -180.0, -7.716945732704916e-15, 18345191.17433271, 165.04953417459288,
    ),
  )
  expect_position(
    "inverse_line(-5.0, -2.0e-15, -10.0, 180.0).position(true, 85.0, unroll=true)",
    line.position(true, 85.0, unroll=true),
    (
      -89.98337642638084, -2.6107955054287443e-11, -179.99999999997388, 9447223.525162872,
      85.0,
    ),
  )
}

///|
test "inverse_line of coincident points has no length" {
  let g = @geodesic.Geodesic::wgs84()
  let line = g.inverse_line(20.001, 0.0, 20.001, 0.0)
  assert_eq((line.lat1, line.lon1), (20.001, 0.0))
  expect(
    "inverse_line(20.001, 0.0, 20.001, 0.0) azi1",
    line.azi1,
    180.0,
    1.0e-13,
  )
  expect("inverse_line(20.001, 0.0, 20.001, 0.0) s13", line.s13, 0.0, 1.0e-8)
  expect("inverse_line(20.001, 0.0, 20.001, 0.0) a13", line.a13, 0.0, 1.0e-13)
  expect_position(
    "inverse_line(20.001, 0.0, 20.001, 0.0).position(false, 0.0)",
    line.position(false, 0.0),
    (20.001, 0.0, 180.0, 0.0, 0.0),
  )
  expect_position(
    "inverse_line(20.001, 0.0, 20.001, 0.0).position(false, 1000.0)",
    line.position(false, 1000.0),
    (19.991966922659227, 0.0, 180.0, 1000.0, 0.009009844315802805),
  )
}

///|
test "inverse_line on a prolate ellipsoid" {
  let g = @geodesic.Geodesic::new(6400000.0, -0.006666666666666667).unwrap()
  let line = g.inverse_line(30.0, 0.0, -30.5, 179.9)
  assert_eq((line.lat1, line.lon1), (30.0, 0.0))
  expect(
    "inverse_line(30.0, 0.0, -30.5, 179.9) azi1",
    line.azi1,
    120.75272622046376,
    1.0e-13,
  )
  expect(
    "inverse_line(30.0, 0.0, -30.5, 179.9) s13",
    line.s13,
    20099342.618569873,
    1.0e-8,
  )
  expect(
    "inverse_line(30.0, 0.0, -30.5, 179.9) a13",
    line.a13,
    179.01174977125405,
    1.0e-13,
  )
  expect_position(
    "inverse_line(30.0, 0.0, -30.5, 179.9).position(false, 20099342.618569873)",
    line.position(false, 20099342.618569873),
    (
      -30.50000000000001, 179.89999999999998, 59.74716706448139, 20099342.618569873,
      179.01174977125402,
    ),
  )
  expect_position(
    "inverse_line(30.0, 0.0, -30.5, 179.9).position(true, 179.01174977125405, unroll=true)",
    line.position(true, 179.01174977125405, unroll=true),
    (
      -30.499999999999996, 179.89999999999998, 59.747167064481374, 20099342.618569873,
      179.01174977125405,
    ),
  )
}

///|
test "positions by arc return the arc exactly as given" {
  let line = @geodesic.Geodesic::wgs84().line(-30, 10, 45)
  for a in [30.0, 135.5, -60, 400, 1.0e-5] {
    assert_eq(line.position(true, a).a12, a)
    assert_eq(line.position(true, a, unroll=true).a12, a)
  }
}

///|
test "line keeps its start point, reduces the azimuth to [-180, 180] and has no end" {
  let g = @geodesic.Geodesic::wgs84()
  for
    c in [
      (450.0, 90.0),
      (-180, -180),
      (180, 180),
      (540, 180),
      (-540, -180),
      (360, 0),
      (725, 5),
      (-90.5, -90.5),
    ] {
    let line = g.line(1, 2, c.0)
    assert_eq((line.lat1, line.lon1, line.azi1), (1, 2, c.1))
    assert_true(line.s13.is_nan() && line.a13.is_nan())
  }
  let line = g.line(91, 725, 10)
  assert_true(line.lat1.is_nan())
  assert_eq((line.lon1, line.azi1), (725, 10))
  assert_true(g.line(1, 2, nan).azi1.is_nan())
}
