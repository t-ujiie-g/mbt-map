// Expected values are proj4js 2.22.0's lib/datum.js, datumUtils.js and datum_transform.js run in Node.

///|
const WGS84_B : Double = 6356752.314245179

///|
fn near3(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
  tol : (Double, Double, Double),
) -> Bool {
  (a.0 - b.0).abs() <= tol.0 &&
  (a.1 - b.1).abs() <= tol.1 &&
  (a.2 - b.2).abs() <= tol.2
}

///|
let angles : (Double, Double, Double) = (1.0e-12, 1.0e-12, 1.0e-6)

///|
let meters : (Double, Double, Double) = (1.0e-6, 1.0e-6, 1.0e-6)

///|
fn datum_on_wgs84(towgs84 : Array[Double]) -> Datum {
  Datum::new(towgs84, 6378137.0, WGS84_B)
}

///|
fn tokyo_datum() -> Datum {
  Datum::new(
    [-146.414, 507.337, 680.507, 0.0, 0.0, 0.0, 0.0],
    6377397.155,
    (1.0 - 1.0 / 299.1528128) * 6377397.155,
  )
}

///|
fn osgb_datum() -> Datum {
  Datum::new(
    [446.448, -125.157, 542.06, 0.15, 0.247, 0.842, -20.489],
    6377563.396,
    6356256.91,
  )
}

///|
test "a datum without towgs84 is unknown, with zeros WGS 84, and keeps its ellipsoid" {
  assert_true(datum_on_wgs84([]).kind is Unknown)
  assert_true(datum_on_wgs84([0.0, 0.0, 0.0]).kind is Wgs84)
  assert_true(datum_on_wgs84([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]).kind is Wgs84)
  let d = tokyo_datum()
  assert_eq(d.a, 6377397.155)
  assert_eq(d.b, 6356078.962818189)
  assert_true((d.es - 0.006674372231802045).abs() < 1.0e-15)
}

///|
test "any one translation makes a 3-parameter datum, seven values or three" {
  for i in 0..<3 {
    let t = [0.0, 0.0, 0.0]
    t[i] = (i + 1).to_double()
    let d = datum_on_wgs84(t)
    assert_true(d.kind is ThreeParam)
    assert_eq(d.params[i], (i + 1).to_double())
    assert_true(d.shifts())
  }
  let d = datum_on_wgs84([1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 0.0])
  assert_true(d.kind is ThreeParam)
  assert_eq(d.params, [1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 0.0])
}

///|
test "any one rotation or the scale makes a 7-parameter datum, in radians and as a factor" {
  let expected = [
    0.00000484813681109536, 0.00000969627362219072, 0.00001454441043328608,
  ]
  for i in 0..<3 {
    let t = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    t[3 + i] = (i + 1).to_double()
    let d = datum_on_wgs84(t)
    assert_true(d.kind is SevenParam)
    for j in 0..<6 {
      let v = if j == 3 + i { expected[i] } else { 0.0 }
      assert_true((d.params[j] - v).abs() < 1.0e-20)
    }
    assert_eq(d.params[6], 1.0)
  }
  let d = datum_on_wgs84([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 4.0])
  assert_true(d.kind is SevenParam && d.shifts())
  assert_eq(d.params, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.000004])
  let osgb = osgb_datum().params
  let expected = [
    446.448, -125.157, 542.06, 7.272205216643039e-7, 0.0000011974897923405538, 0.0000040821311949422925,
    0.999979511,
  ]
  for i, v in expected {
    assert_true((osgb[i] - v).abs() <= 1.0e-15 * v.abs())
  }
}

///|
test "WGS 84 and unknown datums do not shift" {
  assert_false(datum_on_wgs84([]).shifts())
  assert_false(datum_on_wgs84([0.0, 0.0, 0.0]).shifts())
}

///|
test "datums are the same by kind, semi-major axis, es within 5e-11 and every parameter in use" {
  let wgs = datum_on_wgs84([0.0, 0.0, 0.0])
  assert_true(wgs.same(wgs84_datum))
  assert_true(
    wgs.same(
      Datum::new(
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        6378137.0,
        6356752.314140356,
      ),
    ),
  )
  assert_false(wgs.same(datum_on_wgs84([])))
  assert_false(wgs.same(Datum::new([0.0, 0.0, 0.0], 6378137.5, WGS84_B)))
  assert_false(wgs.same(Datum::new([0.0, 0.0, 0.0], 6378137.0, 6356752.0)))
  assert_false(wgs.same(Datum::new([0.0, 0.0, 0.0], 6378137.0, 6356752.5)))
  let three = [1.0, 2.0, 3.0]
  assert_true(datum_on_wgs84(three).same(datum_on_wgs84(three)))
  for i in 0..<3 {
    let t = three.copy()
    t[i] += 0.5
    assert_false(datum_on_wgs84(three).same(datum_on_wgs84(t)))
  }
  let seven = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0]
  assert_true(datum_on_wgs84(seven).same(datum_on_wgs84(seven)))
  for i in 0..<7 {
    let t = seven.copy()
    t[i] += 0.5
    assert_false(datum_on_wgs84(seven).same(datum_on_wgs84(t)))
  }
  let unused = [1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 0.0]
  assert_true(datum_on_wgs84(three).same(datum_on_wgs84(unused)))
}

///|
test "datum_transform returns the point as it is between same or unknown datums" {
  let m = Trig::moonbit()
  let p = (2.4, 0.62, 1500.0)
  let wgs = datum_on_wgs84([0.0, 0.0, 0.0])
  let grs = Datum::new(
    [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    6378137.0,
    6356752.314140356,
  )
  let unknown = Datum::new([], 6377397.155, 6356256.91)
  assert_eq(datum_transform(m, wgs, grs, p), p)
  assert_eq(datum_transform(m, tokyo_datum(), tokyo_datum(), p), p)
  assert_eq(datum_transform(m, wgs, unknown, p), p)
  assert_eq(datum_transform(m, unknown, osgb_datum(), p), p)
}

///|
test "datum_transform changes ellipsoid between two zero-shift datums" {
  let m = Trig::moonbit()
  let p = (2.4, 0.62, 1500.0)
  let wgs = datum_on_wgs84([0.0, 0.0, 0.0])
  let bessel = Datum::new([0.0, 0.0, 0.0], tokyo_datum().a, tokyo_datum().b)
  assert_true(
    near3(
      datum_transform(m, wgs, bessel, p),
      (2.4, 0.619990120170079, 2217.44589258451),
      angles,
    ),
  )
  assert_true(
    near3(
      datum_transform(m, bessel, wgs, p),
      (2.4, 0.6200098810115467, 782.5547281149775),
      angles,
    ),
  )
}

///|
test "3- and 7-parameter shifts to, from and across WGS 84, at height, at the poles and past 180°" {
  let m = Trig::moonbit()
  let wgs = datum_on_wgs84([0.0, 0.0, 0.0])
  let tokyo = tokyo_datum()
  let osgb = osgb_datum()
  let half_pi = 1.5707963267948966
  let cases = [
    (
      (2.4, 0.62, 0.0),
      (2.400052961090844, 0.6199441761843967, -44.713215516880155),
      (2.399947041771766, 0.6200558157503782, 44.74488413799554),
      (2.4000363759518724, 0.6198797204063375, 699.6030332129449),
      (2.399963613216554, 0.6201202932141909, -699.4915041765198),
      (2.4000165814837597, 0.6200644778357984, -744.255551058799),
    ),
    (
      (2.4, 0.62, 1500.0),
      (2.400052948651466, 0.6199441893551949, 1455.2867807522416),
      (2.3999470542097994, 0.6200558025833904, 1544.7448804099113),
      (2.400036366496457, 0.6198797484565672, 2199.6337559456006),
      (2.399963622676909, 0.6201202651581564, 800.4777509225532),
      (2.4000165785017122, 0.6200644629463111, 755.7137123867869),
    ),
    (
      (-1.0, -1.2, 0.0),
      (-1.0000650926149042, -1.1999577478320107, 1499.7331277607009),
      (-0.9999348708327652, -1.2000422653975673, -1499.7181546501815),
      (-1.0001354302605248, -1.2000716795758941, 1015.6718181772158),
      (-0.9998645925844043, -1.199928299833988, -1015.6024539545178),
      (-0.999929713095557, -1.1998860519837153, 484.1426277169958),
    ),
    (
      (0.3, half_pi, 0.0),
      (-1.289837073993604, 1.5707138045662894, -7.133785426616669),
      (1.8517555795947054, 1.5707138151541498, 7.177357797510922),
      (2.8631910883855367, 1.5707225261909543, 83.5961060570553),
      (-0.27839749180837764, 1.5707225333171457, -83.56016881298274),
      (-0.8149978011610297, 1.5706595033627717, -90.67327213659883),
    ),
    (
      (0.3, -half_pi, 250.0),
      (-1.289837073993604, -1.570713825337594, 1603.8802090920508),
      (1.8517555795947054, -1.5707138008270836, -1103.8366384208202),
      (2.873531481632829, -1.5707252219399856, 1417.7434462448582),
      (-0.26805799850394235, -1.5707252044463933, -917.6865317635238),
      (-0.8205172127406403, -1.5706621955236524, 436.21327657811344),
    ),
    (
      (4.0, 0.2, 0.0),
      (-2.283114543253385, 0.1998816659094801, 884.5981589648873),
      (-2.2832560858699273, 0.20011835460382812, -884.4787110341713),
      (-2.283256794618022, 0.19990495267105557, 786.7157444199547),
      (-2.283113807783733, 0.2000950614749251, -786.6129799587652),
      (-2.2830430370728947, 0.1999767077055229, 97.94489027839154),
    ),
  ]
  // Near a pole a longitude is worth little: 1e-9 rad there is under a millimeter.
  let polar = (1.0e-9, 1.0e-12, 1.0e-6)
  for c in cases {
    let (p, to_tokyo, from_tokyo, to_osgb, from_osgb, across) = c
    let tol = if p.1.abs() == half_pi { polar } else { angles }
    assert_true(near3(datum_transform(m, wgs, tokyo, p), to_tokyo, tol))
    assert_true(near3(datum_transform(m, tokyo, wgs, p), from_tokyo, tol))
    assert_true(near3(datum_transform(m, wgs, osgb, p), to_osgb, tol))
    assert_true(near3(datum_transform(m, osgb, wgs, p), from_osgb, tol))
    assert_true(near3(datum_transform(m, osgb, tokyo, p), across, tol))
  }
}

///|
test "geodetic_to_geocentric at height, in both hemispheres and past 180°" {
  let m = Trig::moonbit()
  let es = 0.0066943799901413165
  let a = 6378137.0
  assert_true(
    near3(
      geodetic_to_geocentric(m, (0.5, 0.6, 0.0), es, a),
      (4624623.368897802, 2526443.261018648, 3581081.7419177224),
      meters,
    ),
  )
  assert_true(
    near3(
      geodetic_to_geocentric(m, (-2.0, -1.0, 1000.0), es, a),
      (-1437728.6790276906, -3141494.4762298292, -5344609.916872899),
      meters,
    ),
  )
  assert_true(
    near3(
      geodetic_to_geocentric(m, (4.0, 0.3, 0.0), es, a),
      (-3983989.870472153, -4612748.260697798, 1872797.8708115167),
      meters,
    ),
  )
}

///|
test "geodetic_to_geocentric takes a latitude up to 0.1% past a pole as the pole, and refuses others" {
  let m = Trig::moonbit()
  let es = 0.0066943799901413165
  let a = 6378137.0
  let half_pi = 1.5707963267948966
  let pole = (0.0, 0.0, WGS84_B)
  assert_true(
    near3(geodetic_to_geocentric(m, (1.0, half_pi, 0.0), es, a), pole, meters),
  )
  assert_true(
    near3(geodetic_to_geocentric(m, (1.0, 1.5709, 0.0), es, a), pole, meters),
  )
  assert_true(
    near3(
      geodetic_to_geocentric(m, (1.0, -half_pi, 500.0), es, a),
      (0.0, 0.0, -6357252.314245179),
      meters,
    ),
  )
  assert_true(
    near3(
      geodetic_to_geocentric(m, (1.0, -1.5709, 0.0), es, a),
      (0.0, 0.0, -WGS84_B),
      meters,
    ),
  )
  for lat in [1.58, -1.58, 1.001 * half_pi, -1.001 * half_pi] {
    let (x, y, z) = geodetic_to_geocentric(m, (1.0, lat, 7.0), es, a)
    assert_true(x.is_nan() && y.is_nan())
    assert_eq(z, 7.0)
  }
}

///|
test "geocentric_to_geodetic above, below and on the ellipsoid, and on its axis" {
  let m = Trig::moonbit()
  let es = 0.0066943799901413165
  let a = 6378137.0
  let b = WGS84_B
  let half_pi = 1.5707963267948966
  let cases = [
    (
      (4619456.0, 2523623.0, 3581004.0),
      (0.5000004477198304, 0.6005132870665861, -4901.726348755881),
    ),
    (
      (-3000000.0, 4000000.0, -4000000.0),
      (2.214297435588181, -0.6780027594206941, 33357.9524399396),
    ),
    ((0.0, 0.0, b), (0.0, half_pi, 0.0)),
    ((0.0, 0.0, -b - 1000.0), (0.0, -half_pi, 1000.0)),
    ((a + 5000.0, 0.0, 0.0), (0.0, 0.0, 5000.0)),
    (
      (1.0e7, 1.0e7, 1.0e7),
      (0.7853981633974483, 0.6166440501009898, 10949503.059796799),
    ),
  ]
  for c in cases {
    let (g, expected) = c
    assert_true(near3(geocentric_to_geodetic(m, g, es, a, b), expected, angles))
  }
}

///|
test "geocentric_to_geodetic gives longitude 0 within 1e-12 a of the axis" {
  let m = Trig::moonbit()
  let es = 0.0066943799901413165
  let a = 6378137.0
  let near_axis = geocentric_to_geodetic(
    m,
    (0.0, 6.0e-6, 6356752.0),
    es,
    a,
    WGS84_B,
  )
  assert_eq(near_axis.0, 0.0)
  let off_axis = geocentric_to_geodetic(
    m,
    (0.0, 7.0e-6, 6356752.0),
    es,
    a,
    WGS84_B,
  )
  assert_true((off_axis.0 - 1.5707963267948966).abs() < 1.0e-12)
}
