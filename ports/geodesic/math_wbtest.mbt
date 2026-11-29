// Expected values computed with geographiclib-geodesic 2.2.0's Math and Accumulator
// (MIT License, Copyright (c) Charles Karney).

///|
let inf : Double = @double.infinity

///|
/// Bit-for-bit equality, so that -0 differs from 0; NaN equals NaN.
fn same(a : Double, b : Double) -> Bool {
  (a.is_nan() && b.is_nan()) ||
  a.reinterpret_as_int64() == b.reinterpret_as_int64()
}

///|
fn expect_same(what : String, got : Double, want : Double) -> Unit raise {
  if !same(got, want) {
    fail("\{what}: got \{got}, want \{want}")
  }
}

///|
fn expect_near(
  what : String,
  got : Double,
  want : Double,
  tol : Double,
) -> Unit raise {
  if !(same(got, want) || (got - want).abs() <= tol) {
    fail("\{what}: got \{got}, want \{want}")
  }
}

///|
fn expect_array(
  what : String,
  got : FixedArray[Double],
  want : FixedArray[Double],
) -> Unit raise {
  assert_eq(got.length(), want.length())
  for i, w in want {
    expect_same("\{what}[\{i}]", got[i], w)
  }
}

///|
test "ang_round coarsens angles below 1/16 and keeps the sign of zero" {
  for
    c in [
      (0.0, 0.0),
      (-0.0, -0.0),
      (1.0e-200, 0.0),
      (-1.0e-200, -0.0),
      (1.0e-17, 6.938893903907228e-18),
      (-1.0e-17, -6.938893903907228e-18),
      (1.0e-10, 1.000000013351432e-10),
      (0.06, 0.06),
      (-0.06, -0.06),
      (0.0625, 0.0625),
      (0.062499999999999986, 0.062499999999999986),
      (0.07, 0.07),
      (45.0, 45.0),
      (-180.0, -180.0),
      (nan, nan),
      (inf, inf),
    ] {
    expect_same("ang_round(\{c.0})", ang_round(c.0), c.1)
  }
}

///|
test "remainder is in [-y/2, y/2), y/2 itself folding to -y/2" {
  for
    c in [
      (0.0, 360.0, 0.0),
      (-0.0, 360.0, -0.0),
      (179.0, 360.0, 179.0),
      (180.0, 360.0, -180.0),
      (-180.0, 360.0, -180.0),
      (181.0, 360.0, -179.0),
      (-181.0, 360.0, 179.0),
      (360.0, 360.0, 0.0),
      (540.0, 360.0, -180.0),
      (-540.0, 360.0, -180.0),
      (900.5, 360.0, -179.5),
      (-900.5, 360.0, 179.5),
      (179.99999999999997, 360.0, 179.99999999999997),
      (7.0, 4.0, -1.0),
      (6.0, 4.0, -2.0),
      (-6.0, 4.0, -2.0),
      (-7.0, 4.0, 1.0),
      (nan, 360.0, nan),
      (inf, 360.0, nan),
    ] {
    expect_same("remainder(\{c.0}, \{c.1})", remainder(c.0, c.1), c.2)
  }
}

///|
test "ang_normalize gives 180 the sign of the angle" {
  for
    c in [
      (0.0, 0.0),
      (-0.0, -0.0),
      (180.0, 180.0),
      (-180.0, -180.0),
      (540.0, 180.0),
      (-540.0, -180.0),
      (900.0, 180.0),
      (360.0, 0.0),
      (-360.0, -0.0),
      (190.0, -170.0),
      (-190.0, 170.0),
      (725.0, 5.0),
      (179.5, 179.5),
      (-179.5, -179.5),
      (nan, nan),
      (inf, nan),
    ] {
    expect_same("ang_normalize(\{c.0})", ang_normalize(c.0), c.1)
  }
}

///|
test "lat_fix keeps latitudes up to 90 and makes the rest NaN" {
  for
    c in [
      (0.0, 0.0),
      (90.0, 90.0),
      (-90.0, -90.0),
      (90.00000000000001, nan),
      (-90.00000000000001, nan),
      (91.0, nan),
      (-1000.0, nan),
      (nan, nan),
      (inf, nan),
      (-inf, nan),
    ] {
    expect_same("lat_fix(\{c.0})", lat_fix(c.0), c.1)
  }
}

///|
test "jround rounds halves up and keeps a negative zero" {
  for
    c in [
      (0.0, 0.0),
      (-0.0, -0.0),
      (0.5, 1.0),
      (-0.5, -0.0),
      (1.5, 2.0),
      (-1.5, -1.0),
      (2.5, 3.0),
      (-2.5, -2.0),
      (0.49999999999999994, 0.0),
      (-0.2, -0.0),
      (0.2, 0.0),
      (2.0, 2.0),
      (-2.0, -2.0),
      (1.9999, 2.0),
      (-0.5000000000000001, -1.0),
      (nan, nan),
    ] {
    expect_same("jround(\{c.0})", jround(c.0), c.1)
  }
}

///|
test "jmax and jmin order -0 below 0 and let NaN win" {
  for
    c in [
      (0.0, -0.0, 0.0),
      (-0.0, 0.0, 0.0),
      (-0.0, -0.0, -0.0),
      (1.0, 2.0, 2.0),
      (2.0, 1.0, 2.0),
      (-1.0, -2.0, -1.0),
      (3.0, 3.0, 3.0),
      (nan, 1.0, nan),
      (1.0, nan, nan),
      (inf, 1.0, inf),
      (-inf, 1.0, 1.0),
    ] {
    expect_same("jmax(\{c.0}, \{c.1})", jmax(c.0, c.1), c.2)
  }
  for
    c in [
      (0.0, -0.0, -0.0),
      (-0.0, 0.0, -0.0),
      (-0.0, -0.0, -0.0),
      (1.0, 2.0, 1.0),
      (2.0, 1.0, 1.0),
      (-1.0, -2.0, -2.0),
      (3.0, 3.0, 3.0),
      (nan, 1.0, nan),
      (1.0, nan, nan),
      (inf, 1.0, 1.0),
      (-inf, 1.0, -inf),
    ] {
    expect_same("jmin(\{c.0}, \{c.1})", jmin(c.0, c.1), c.2)
  }
}

///|
test "copysign reads the sign of zero and takes NaN as positive" {
  for
    c in [
      (1.0, 2.0, 1.0),
      (1.0, -2.0, -1.0),
      (-1.0, 2.0, 1.0),
      (-1.0, -2.0, -1.0),
      (3.0, 0.0, 3.0),
      (3.0, -0.0, -3.0),
      (-3.0, 0.0, 3.0),
      (-3.0, -0.0, -3.0),
      (2.0, nan, 2.0),
      (-2.0, nan, 2.0),
      (0.0, -1.0, -0.0),
      (-0.0, 1.0, 0.0),
      (inf, -1.0, -inf),
    ] {
    expect_same("copysign(\{c.0}, \{c.1})", copysign(c.0, c.1), c.2)
  }
}

///|
test "hypot is the square root of the sum of squares" {
  for
    c in [
      (3.0, 4.0, 5.0),
      (0.1, 0.7, 0.7071067811865475),
      (-5.0, 12.0, 13.0),
      (0.0, 0.0, 0.0),
      (1.0e-200, 1.0e-200, 0.0),
    ] {
    expect_same("hypot(\{c.0}, \{c.1})", hypot(c.0, c.1), c.2)
  }
}

///|
test "sum returns the rounded sum and its exact error" {
  for
    c in [
      (1.0, 1.0e-20, (1.0, 1.0e-20)),
      (10000000000000000.0, 1.0, (10000000000000000.0, 1.0)),
      (1.0, 10000000000000000.0, (10000000000000000.0, 1.0)),
      (0.1, 0.2, (0.30000000000000004, -2.7755575615628914e-17)),
      (-0.1, 0.3, (0.19999999999999998, 0.0)),
      (1.0, -1.0, (0.0, 0.0)),
      (0.0, 0.0, (0.0, 0.0)),
      (0.0, -0.0, (0.0, 0.0)),
      (-0.0, -0.0, (-0.0, -0.0)),
      (nan, 1.0, (nan, nan)),
      (1.0e+308, 1.0e+308, (inf, nan)),
      (3.0, -1.0e-17, (3.0, -1.0e-17)),
    ] {
    let (a, b) = sum(c.0, c.1)
    expect_same("sum(\{c.0}, \{c.1}).0", a, c.2.0)
    expect_same("sum(\{c.0}, \{c.1}).1", b, c.2.1)
  }
}

///|
test "ang_diff reduces to [-180, 180] exactly, the sign of 0 and 180 following y - x" {
  for
    c in [
      (0.0, 0.0, (0.0, 0.0)),
      (0.0, -0.0, (-0.0, -0.0)),
      (-0.0, 0.0, (0.0, 0.0)),
      (5.0, 365.0, (0.0, 0.0)),
      (365.0, 5.0, (-0.0, 0.0)),
      (10.0, 20.0, (10.0, 0.0)),
      (20.0, 10.0, (-10.0, 0.0)),
      (179.0, -179.0, (2.0, 0.0)),
      (-179.0, 179.0, (-2.0, 0.0)),
      (0.0, 180.0, (180.0, 0.0)),
      (0.0, -180.0, (-180.0, 0.0)),
      (180.0, 0.0, (-180.0, 0.0)),
      (-180.0, 0.0, (180.0, 0.0)),
      (180.0, -180.0, (-0.0, 0.0)),
      (-180.0, 180.0, (0.0, 0.0)),
      (90.0, -90.0, (-180.0, 0.0)),
      (-90.0, 90.0, (180.0, 0.0)),
      (539.0, 181.0, (2.0, 0.0)),
      (1.0e-14, 180.0, (180.0, -1.0e-14)),
      (-1.0e-14, 180.0, (-180.0, 1.0e-14)),
      (180.0, 1.0e-14, (-180.0, 1.0e-14)),
      (0.1, 0.30000000000000004, (0.20000000000000004, 0.0)),
      (-0.1, 179.9, (-180.0, 5.689893001203927e-15)),
      (1.0e-20, 100.5, (100.5, -1.0e-20)),
      (138.00000000000003, -165.0, (56.99999999999997, 0.0)),
      (nan, 0.0, (nan, nan)),
      (0.0, inf, (nan, nan)),
    ] {
    let (a, b) = ang_diff(c.0, c.1)
    expect_same("ang_diff(\{c.0}, \{c.1}).0", a, c.2.0)
    expect_same("ang_diff(\{c.0}, \{c.1}).1", b, c.2.1)
  }
}

///|
test "sincosd is exact at multiples of 30 and 45 degrees and keeps the sign of zero" {
  for
    c in [
      (0.0, 0.0, (0.0, 1.0)),
      (-0.0, 0.0, (-0.0, 1.0)),
      (30.0, 0.0, (0.5, 0.8660254037844386)),
      (-30.0, 0.0, (-0.5, 0.8660254037844386)),
      (45.0, 0.0, (0.7071067811865476, 0.7071067811865476)),
      (-45.0, 0.0, (-0.7071067811865476, 0.7071067811865476)),
      (60.0, 0.0, (0.8660254037844386, 0.5)),
      (-60.0, 0.0, (-0.8660254037844386, 0.5)),
      (90.0, 0.0, (1.0, 0.0)),
      (-90.0, 0.0, (-1.0, 0.0)),
      (120.0, 0.0, (0.8660254037844386, -0.5)),
      (135.0, 0.0, (0.7071067811865476, -0.7071067811865476)),
      (-135.0, 0.0, (-0.7071067811865476, -0.7071067811865476)),
      (150.0, 0.0, (0.5, -0.8660254037844386)),
      (180.0, 0.0, (0.0, -1.0)),
      (-180.0, 0.0, (-0.0, -1.0)),
      (210.0, 0.0, (-0.5, -0.8660254037844386)),
      (225.0, 0.0, (-0.7071067811865476, -0.7071067811865476)),
      (270.0, 0.0, (-1.0, 0.0)),
      (-270.0, 0.0, (1.0, 0.0)),
      (300.0, 0.0, (-0.8660254037844386, 0.5)),
      (315.0, 0.0, (-0.7071067811865476, 0.7071067811865476)),
      (360.0, 0.0, (0.0, 1.0)),
      (-360.0, 0.0, (-0.0, 1.0)),
      (720.0, 0.0, (0.0, 1.0)),
      (810.0, 0.0, (1.0, 0.0)),
      (5000000000.0, 0.0, (-0.6427876096865393, 0.766044443118978)),
      (nan, 0.0, (nan, nan)),
      (inf, 0.0, (nan, nan)),
    ] {
    let (a, b) = sincosd(Trig::moonbit(), c.0)
    expect_same("sincosd(\{c.0}).0", a, c.2.0)
    expect_same("sincosd(\{c.0}).1", b, c.2.1)
  }
}

///|
test "sincosd reduces other angles to within 45 degrees first" {
  for
    c in [
      (10.0, (0.17364817766693033, 0.984807753012208)),
      (-10.0, (-0.17364817766693033, 0.984807753012208)),
      (44.99999999999999, (0.7071067811865475, 0.7071067811865477)),
      (45.00000000000001, (0.7071067811865477, 0.7071067811865475)),
      (50.0, (0.766044443118978, 0.6427876096865393)),
      (100.0, (0.984807753012208, -0.17364817766693033)),
      (-100.0, (-0.984807753012208, -0.17364817766693033)),
      (170.0, (0.17364817766693033, -0.984807753012208)),
      (200.0, (-0.3420201433256687, -0.9396926207859084)),
      (-200.0, (0.3420201433256687, -0.9396926207859084)),
      (290.0, (-0.9396926207859084, 0.3420201433256687)),
      (359.5, (-0.008726535498373935, 0.9999619230641713)),
      (1.0e-10, (1.7453292519943296e-12, 1.0)),
      (89.99999999999999, (1.0, 2.4802620430283604e-16)),
      (12345.678, (0.9627955785690516, -0.27023077894252734)),
    ] {
    let (a, b) = sincosd(Trig::moonbit(), c.0)
    expect_near("sincosd(\{c.0}).0", a, c.1.0, 1.0e-16)
    expect_near("sincosd(\{c.0}).1", b, c.1.1, 1.0e-16)
  }
}

///|
test "sincosd leaves tiny angles as they are, sincosde coarsens them" {
  expect_same(
    "sincosd(1e-200)",
    sincosd(Trig::moonbit(), 1.0e-200).0,
    1.7453292519943296e-202,
  )
  expect_same(
    "sincosde(1e-200, 0)",
    sincosde(Trig::moonbit(), 1.0e-200, 0, true).0,
    0.0,
  )
  expect_same(
    "sincosd(-1e-30)",
    sincosd(Trig::moonbit(), -1.0e-30).0,
    -1.7453292519943296e-32,
  )
  expect_same(
    "sincosde(-1e-30, 0)",
    sincosde(Trig::moonbit(), -1.0e-30, 0, true).0,
    -0.0,
  )
  expect_same(
    "sincosd(1e-20)",
    sincosd(Trig::moonbit(), 1.0e-20).0,
    1.7453292519943296e-22,
  )
  expect_same(
    "sincosde(1e-20, 0)",
    sincosde(Trig::moonbit(), 1.0e-20, 0, true).0,
    0.0,
  )
}

///|
test "sincosde adds the correction after reducing and coarsens the angle" {
  for
    c in [
      (0.0, 0.0, (0.0, 1.0)),
      (-0.0, 0.0, (0.0, 1.0)),
      (0.0, -0.0, (0.0, 1.0)),
      (180.0, 0.0, (0.0, -1.0)),
      (180.0, -1.0e-15, (1.743934249004316e-17, -1.0)),
      (90.0, 0.0, (1.0, 0.0)),
      (90.0, 1.0e-14, (1.0, -1.7451453144550132e-16)),
      (45.0, 0.0, (0.7071067811865476, 0.7071067811865476)),
      (30.0, 0.0, (0.5, 0.8660254037844386)),
      (179.5, 0.5, (0.0, -1.0)),
      (44.5, 0.5, (0.7071067811865476, 0.7071067811865476)),
      (29.0, 1.0, (0.5, 0.8660254037844386)),
      (1.0e-20, 0.0, (0.0, 1.0)),
      (0.0, 1.0e-20, (0.0, 1.0)),
      (10.0, 1.0e-10, (0.17364817766864915, 0.984807753011905)),
      (150.0, -1.0e-12, (0.5000000000000151, -0.8660254037844299)),
      (179.99999999999997, 1.0e-14, (3.2153787716017073e-16, -1.0)),
      (360.0, 0.0, (0.0, 1.0)),
    ] {
    let (a, b) = sincosde(Trig::moonbit(), c.0, c.1, true)
    expect_near("sincosde(\{c.0}, \{c.1}).0", a, c.2.0, 1.0e-16)
    expect_near("sincosde(\{c.0}, \{c.1}).1", b, c.2.1, 1.0e-16)
  }
}

///|
test "sincosde gives a zero sine the sign of the whole angle" {
  for
    c in [
      (0.0, 0.0, (0.0, 1.0)),
      (-0.0, 0.0, (0.0, 1.0)),
      (0.0, -0.0, (0.0, 1.0)),
      (-0.0, -0.0, (-0.0, 1.0)),
      (180.0, 0.0, (0.0, -1.0)),
      (180.0, -0.0, (0.0, -1.0)),
      (0.0, -1.0e-200, (-0.0, 1.0)),
      (-0.0, 1.0e-200, (0.0, 1.0)),
      (360.0, 0.0, (0.0, 1.0)),
      (90.0, 0.0, (1.0, 0.0)),
    ] {
    let (s, c1) = sincosde(Trig::moonbit(), c.0, c.1, true)
    expect_same("sincosde(\{c.0}, \{c.1}).0", s, c.2.0)
    expect_same("sincosde(\{c.0}, \{c.1}).1", c1, c.2.1)
  }
}

///|
test "atan2d is exact on the axes, 180 taking the sign of y" {
  for
    c in [
      (0.0, 1.0, 0.0),
      (-0.0, 1.0, -0.0),
      (0.0, -1.0, 180.0),
      (-0.0, -1.0, -180.0),
      (1.0, 0.0, 90.0),
      (-1.0, 0.0, -90.0),
      (1.0, -0.0, 90.0),
      (-1.0, -0.0, -90.0),
      (0.0, 0.0, 0.0),
      (-0.0, -0.0, -180.0),
      (0.0, -0.0, 180.0),
      (nan, 1.0, nan),
      (1.0, nan, nan),
    ] {
    expect_same(
      "atan2d(\{c.0}, \{c.1})",
      atan2d(Trig::moonbit(), c.0, c.1),
      c.2,
    )
  }
}

///|
test "atan2d places each octant" {
  for
    c in [
      (1.0, 1.0, 45.0),
      (1.0, -1.0, 135.0),
      (-1.0, -1.0, -135.0),
      (-1.0, 1.0, -45.0),
      (1.0, 2.0, 26.56505117707799),
      (2.0, 1.0, 63.43494882292201),
      (-1.0, 2.0, -26.56505117707799),
      (-2.0, 1.0, -63.43494882292201),
      (1.0, -2.0, 153.43494882292202),
      (2.0, -1.0, 116.56505117707799),
      (-1.0, -2.0, -153.43494882292202),
      (-2.0, -1.0, -116.56505117707799),
      (1.0e-20, -1.0, 180.0),
      (-1.0e-20, -1.0, -180.0),
      (1.0e-20, 1.0, 5.729577951308232e-19),
      (3.0, 4.0e-9, 89.99999992360563),
      (-3.0, -4.0e-9, -90.00000007639437),
    ] {
    expect_near(
      "atan2d(\{c.0}, \{c.1})",
      atan2d(Trig::moonbit(), c.0, c.1),
      c.2,
      1.0e-13,
    )
  }
}

///|
test "polyval evaluates from an offset, leading coefficient first" {
  let p : FixedArray[Double] = [9, 1, 2, 3, 4]
  expect_same("polyval(-1, p, 0, 2)", polyval(-1, p, 0, 2.0), 0.0)
  expect_same("polyval(0, p, 1, 2)", polyval(0, p, 1, 2.0), 1.0)
  expect_same("polyval(2, p, 1, 2)", polyval(2, p, 1, 2.0), 11.0)
  expect_same("polyval(3, p, 1, 0.5)", polyval(3, p, 1, 0.5), 6.125)
  expect_same("polyval(2, p, 2, -3)", polyval(2, p, 2, -3.0), 13.0)
  expect_same("polyval(4, p, 0, 1.5)", polyval(4, p, 0, 1.5), 61.9375)
}

///|
test "an accumulator keeps the rounding error of each addition" {
  let a = Accumulator::new(0)
  a.add(6963129741213696.0)
  expect_same("s after 6963129741213696", a.s, 6963129741213696.0)
  expect_same("t after 6963129741213696", a.t, 0.0)
  a.add(10274.125)
  expect_same("s after 10274.125", a.s, 6963129741223970.0)
  expect_same("t after 10274.125", a.t, 0.125)
  a.add(1132390611156992.0)
  expect_same("s after 1132390611156992", a.s, 8095520352380962.0)
  expect_same("t after 1132390611156992", a.t, 0.125)
  a.add(0.25)
  expect_same("s after 0.25", a.s, 8095520352380962.0)
  expect_same("t after 0.25", a.t, 0.375)
  a.add(-8095520352380962.0)
  expect_same("s after -8095520352380962", a.s, 0.375)
  expect_same("t after -8095520352380962", a.t, 0.0)
  expect_same("sum(0)", a.sum(0.0), 0.375)
  expect_same("sum(1)", a.sum(1.0), 1.375)
  expect_same("sum(-0.125)", a.sum(-0.125), 0.25)
  expect_same("sum(NaN)", a.sum(nan), 0.375)
  expect_same("s is left alone by sum", a.s, 0.375)
}

///|
test "an accumulator whose high word cancels promotes the low word" {
  let a = Accumulator::new(0)
  a.add(10000000000000000.0)
  expect_same("s after 10000000000000000", a.s, 10000000000000000.0)
  expect_same("t after 10000000000000000", a.t, 0.0)
  a.add(1.0)
  expect_same("s after 1", a.s, 10000000000000000.0)
  expect_same("t after 1", a.t, 1.0)
  a.add(-10000000000000000.0)
  expect_same("s after -10000000000000000", a.s, 1.0)
  expect_same("t after -10000000000000000", a.t, 0.0)
}

///|
test "an accumulator negates, copies and reduces both words" {
  let a = Accumulator::new(0)
  a.add(1.0e16)
  a.add(1)
  a.add(3)
  let b = a.copy()
  a.negate()
  expect_same("negated s", a.s, -10000000000000004.0)
  expect_same("negated t", a.t, -0.0)
  expect_same("the copy's s", b.s, 10000000000000004.0)
  expect_same("the copy's t", b.t, 0.0)
  let r = Accumulator::new(0)
  r.add(10000000000000000.0)
  r.add(1.0)
  r.remainder(360.0)
  expect_same("remainder of 10000000000000000 + 1: s", r.s, -79.0)
  expect_same("remainder of 10000000000000000 + 1: t", r.t, 0.0)
  let r = Accumulator::new(0)
  r.add(-10000000000000000.0)
  r.add(-1.0)
  r.remainder(360.0)
  expect_same("remainder of -10000000000000000 + -1: s", r.s, 79.0)
  expect_same("remainder of -10000000000000000 + -1: t", r.t, 0.0)
  let r = Accumulator::new(0)
  r.add(900.0)
  r.add(0.0)
  r.remainder(360.0)
  expect_same("remainder of 900 + 0: s", r.s, -180.0)
  expect_same("remainder of 900 + 0: t", r.t, 0.0)
  let r = Accumulator::new(0)
  r.add(540.0)
  r.add(0.0)
  r.remainder(360.0)
  expect_same("remainder of 540 + 0: s", r.s, -180.0)
  expect_same("remainder of 540 + 0: t", r.t, 0.0)
  let r = Accumulator::new(0)
  r.add(-540.0)
  r.add(0.0)
  r.remainder(360.0)
  expect_same("remainder of -540 + 0: s", r.s, -180.0)
  expect_same("remainder of -540 + 0: t", r.t, 0.0)
  let r = Accumulator::new(0)
  r.add(180.0)
  r.add(1.0e-20)
  r.remainder(360.0)
  expect_same("remainder of 180 + 1e-20: s", r.s, -180.0)
  expect_same("remainder of 180 + 1e-20: t", r.t, 1.0e-20)
  let r = Accumulator::new(0)
  r.add(180.0)
  r.add(-1.0e-20)
  r.remainder(360.0)
  expect_same("remainder of 180 + -1e-20: s", r.s, -180.0)
  expect_same("remainder of 180 + -1e-20: t", r.t, -1.0e-20)
}

///|
test "an accumulator starts from a value" {
  let a = Accumulator::new(5)
  expect_same("s", a.s, 5.0)
  expect_same("t", a.t, 0.0)
  expect_same("sum", a.sum(2), 7.0)
}
