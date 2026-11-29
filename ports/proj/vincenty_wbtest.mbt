// Expected values are proj4js 2.22.0's lib/common/vincenty.js run in Node.

///|
const WGS84_F : Double = 0.00335281066474748

///|
fn azimuth_distance(a : (Double, Double), b : (Double, Double)) -> Bool {
  (a.0 - b.0).abs() <= 1.0e-12 && (a.1 - b.1).abs() <= 1.0e-6
}

///|
test "vincenty_inverse between Tokyo and Osaka, along the equator, along a meridian and to a pole" {
  let m = Trig::moonbit()
  let a = 6378137.0
  let f = WGS84_F
  assert_true(
    azimuth_distance(
      vincenty_inverse(
        m,
        35.6812 * D2R,
        139.7671 * D2R,
        34.7025 * D2R,
        135.4959 * D2R,
        a,
        f,
      ),
      (-1.8213861937645721, 403827.4941462856),
    ),
  )
  assert_true(
    azimuth_distance(
      vincenty_inverse(m, 0.0, 0.0, 0.0, 1.0, a, f),
      (1.5707963267948966, 6378136.999997298),
    ),
  )
  assert_true(
    azimuth_distance(
      vincenty_inverse(m, 0.2, 1.0, 0.9, 1.0, a, f),
      (0.0, 4447821.5415877085),
    ),
  )
  assert_true(
    azimuth_distance(
      vincenty_inverse(m, 0.3, 0.4, HALF_PI, 2.0, a, f),
      (0.0, 8100771.341499074),
    ),
  )
}

///|
test "vincenty_inverse of a point to itself is zero, and NaN to its antipode on the equator" {
  let m = Trig::moonbit()
  assert_eq(
    vincenty_inverse(m, 0.5, 1.0, 0.5, 1.0, 6378137.0, WGS84_F),
    (0.0, 0.0),
  )
  let (azi, s) = vincenty_inverse(m, 0.0, 0.0, 0.0, PI, 6378137.0, WGS84_F)
  assert_true(azi.is_nan() && s.is_nan())
}

///|
test "vincenty_direct to the north-east, due north, along the equator, far to the south-west, and nowhere" {
  let m = Trig::moonbit()
  let a = 6378137.0
  let f = WGS84_F
  assert_true(
    close2(
      vincenty_direct(m, 35.6812 * D2R, 139.7671 * D2R, 1.0, 500000.0, a, f),
      (0.6635961008516252, 2.5230370397004207),
    ),
  )
  assert_true(
    close2(
      vincenty_direct(m, 0.2, 1.0, 0.0, 3000000.0, a, f),
      (0.6726211705252392, 1.0),
    ),
  )
  assert_true(
    close2(
      vincenty_direct(m, 0.0, 0.0, HALF_PI, 1000000.0, a, f),
      (0.0, 0.1567855942887398),
    ),
  )
  assert_true(
    close2(
      vincenty_direct(m, -0.3, 3.0, -2.5, 15000000.0, a, f),
      (-0.34054158714001415, 0.3283263242624659),
    ),
  )
  assert_true(close2(vincenty_direct(m, 0.5, 1.0, 2.0, 0.0, a, f), (0.5, 1.0)))
}

///|
test "vincenty on an ellipsoid of flattening 1/20, where the higher terms of its series count" {
  let m = Trig::moonbit()
  let a = 6378137.0
  assert_true(
    azimuth_distance(
      vincenty_inverse(m, 0.3, 0.1, -0.9, 2.0, a, 0.05),
      (2.41566573627948, 12534484.147619326),
    ),
  )
  assert_true(
    azimuth_distance(
      vincenty_inverse(m, 1.2, -1.0, 0.1, 0.5, a, 0.05),
      (1.5748048988157413, 9101506.812975867),
    ),
  )
  assert_true(
    close2(
      vincenty_direct(m, 0.3, 0.1, 2.2, 9000000.0, a, 0.05),
      (-0.5894676394779536, 1.3084440385970084),
    ),
  )
  assert_true(
    close2(
      vincenty_direct(m, -1.0, 2.0, -0.7, 4000000.0, a, 0.05),
      (-0.435262531726312, 1.5739520676753136),
    ),
  )
}
