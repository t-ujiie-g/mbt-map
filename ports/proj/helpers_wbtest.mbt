// Expected values are proj4js 2.22.0's lib/common functions run in Node.

///|
const WGS84_ES : Double = 0.0066943799901413165

///|
const WGS84_E : Double = 0.08181919084262149

///|
fn close(a : Double, b : Double) -> Bool {
  (a - b).abs() <= 1.0e-12 * @cmp.maximum(1.0, b.abs())
}

///|
fn close2(a : (Double, Double), b : (Double, Double)) -> Bool {
  close(a.0, b.0) && close(a.1, b.1)
}

///|
test "adjust_lon leaves ±SPI alone and wraps once beyond it" {
  assert_eq(adjust_lon(0.0), 0.0)
  assert_eq(adjust_lon(3.0), 3.0)
  assert_eq(adjust_lon(-3.0), -3.0)
  assert_eq(adjust_lon(3.14159265359), 3.14159265359)
  assert_eq(adjust_lon(-3.14159265359), -3.14159265359)
  assert_eq(adjust_lon(3.1415926536), -3.141592653579586)
  assert_eq(adjust_lon(-3.1415926536), 3.141592653579586)
  assert_eq(adjust_lon(4.0), -2.2831853071795862)
  assert_eq(adjust_lon(-4.0), 2.2831853071795862)
  assert_eq(adjust_lon(7.0), 0.7168146928204138)
}

///|
test "adjust_lat folds a latitude at or beyond a pole by π" {
  assert_eq(adjust_lat(0.0), 0.0)
  assert_eq(adjust_lat(1.0), 1.0)
  assert_eq(adjust_lat(-1.0), -1.0)
  assert_eq(adjust_lat(1.5707963267948966), -1.5707963267948966)
  assert_eq(adjust_lat(-1.5707963267948966), 1.5707963267948966)
  assert_eq(adjust_lat(2.0), -1.1415926535897931)
  assert_eq(adjust_lat(-2.0), 1.1415926535897931)
}

///|
test "sign counts zero as positive; or replaces a missing or zero parameter" {
  assert_eq(sign(0.0), 1.0)
  assert_eq(sign(-0.5), -1.0)
  assert_eq(sign(2.0), 1.0)
  assert_eq(or(@double.not_a_number, 7.0), 7.0)
  assert_eq(or(0.0, 7.0), 7.0)
  assert_eq(or(-3.0, 7.0), -3.0)
}

///|
test "asinz clamps its argument to ±1" {
  let m = Trig::moonbit()
  assert_true(close(asinz(m, 0.5), 0.5235987755982989))
  assert_true(close(asinz(m, 1.0), 1.5707963267948966))
  assert_true(close(asinz(m, -1.0), -1.5707963267948966))
  assert_true(close(asinz(m, 1.5), 1.5707963267948966))
  assert_true(close(asinz(m, -1.5), -1.5707963267948966))
}

///|
test "hypot of either order of legs, of a zero leg and of tiny legs" {
  assert_eq(hypot(3.0, 4.0), 5.0)
  assert_eq(hypot(-4.0, 3.0), 5.0)
  assert_eq(hypot(0.0, 0.0), 0.0)
  assert_eq(hypot(0.0, 2.0), 2.0)
  assert_eq(hypot(5.0, 0.0), 5.0)
  assert_eq(hypot(1.0e-200, 1.0e-200), 1.414213562373095e-200)
}

///|
test "sinh, cosh, log1py and asinhy match proj4js" {
  let m = Trig::moonbit()
  assert_eq(sinh(m, 0.0), 0.0)
  assert_eq(cosh(m, 0.0), 1.0)
  assert_true(close(sinh(m, 0.5), 0.5210953054937474))
  assert_true(close(cosh(m, 0.5), 1.1276259652063807))
  assert_true(close(sinh(m, -2.0), -3.6268604078470186))
  assert_true(close(cosh(m, -2.0), 3.762195691083631))
  assert_eq(log1py(m, 0.0), 0.0)
  assert_eq(log1py(m, 1.0e-20), 1.0e-20)
  assert_true(close(log1py(m, 0.5), 0.4054651081081644))
  assert_true(close(log1py(m, 3.0), 1.3862943611198906))
  assert_eq(asinhy(m, 0.0), 0.0)
  assert_true(close(asinhy(m, 0.5), 0.48121182505960347))
  assert_true(close(asinhy(m, -0.5), -0.48121182505960347))
  assert_true(close(asinhy(m, 3.0), 1.818446459232067))
  assert_true(close(asinhy(m, -3.0), -1.818446459232067))
  assert_true((asinhy(m, 1.0e-9) - 1.0000000000000003e-9).abs() < 1.0e-21)
}

///|
test "gatg, clens and clens_cmplx sum a six-term series as proj4js does" {
  let m = Trig::moonbit()
  let pp : FixedArray[Double] = [0.5, -0.25, 0.125, 0.0625, -0.03125, 0.015625]
  assert_true(close(gatg(m, pp, 0.7), 0.9533989677654524))
  assert_true(close(clens(m, pp, 0.7), 0.20192794575892206))
  assert_true(
    close2(
      clens_cmplx(m, pp, 0.7, 0.2),
      (0.21040857513052624, -0.010106115018666921),
    ),
  )
  assert_true(
    close2(
      clens_cmplx(m, [0.3], 0.7, 0.2),
      (0.1971435138398928, 0.04619708056879371),
    ),
  )
}

///|
test "msfnz, tsfnz, qsfnz, g_n and srat at the equator and in both hemispheres" {
  let m = Trig::moonbit()
  let e = WGS84_E
  let cases = [
    (0.0, 1.0, 0.9999999999999999, 0.0, 6378137.0, 1.0),
    (
      0.6, 0.826217788207159, 0.5294905866532, 1.1233242288645306, 6384954.374710879,
      0.9726422906633163,
    ),
    (
      -1.2, 0.3634159975520286, 5.29862677794545, -1.8588156157497602, 6396763.948728235,
      1.0469113060397113,
    ),
  ]
  for c in cases {
    let (phi, ms, ts, qs, n, sr) = c
    let s = m.sin(phi)
    assert_true(close(msfnz(e, s, m.cos(phi)), ms))
    assert_true(close(tsfnz(m, e, phi, s), ts))
    assert_true(close(qsfnz(m, e, s), qs))
    assert_true(close(g_n(6378137.0, e, s), n))
    assert_true(close(srat(m, e * s, 0.3), sr))
  }
}

///|
test "qsfnz is the sphere's 2 sin φ up to an eccentricity of exactly 1e-7" {
  let m = Trig::moonbit()
  assert_eq(qsfnz(m, 1.0e-7, 0.5), 1.0)
  assert_eq(qsfnz(m, 1.0e-8, 0.5), 1.0)
  assert_eq(qsfnz(m, 0.0, -0.25), -0.5)
}

///|
test "phi2z inverts tsfnz from pole to pole" {
  let m = Trig::moonbit()
  let e = WGS84_E
  assert_true(close(phi2z(m, e, 1.0), 0.0))
  assert_true(close(phi2z(m, e, 0.5), 0.6467269195658681))
  assert_true(close(phi2z(m, e, 2.5), -0.8131354754335591))
  assert_true(close(phi2z(m, e, 0.0), 1.5707963267948966))
  assert_true(close(phi2z(m, e, 1.0e300), -1.5707963267948966))
  assert_true(close(phi2z(m, 0.9, 1.0e-3), 1.5702647192615793))
}

///|
test "phi2z is NaN where proj4js's iteration gives up with -9999" {
  let m = Trig::moonbit()
  assert_true(phi2z(m, 1.0, 0.5).is_nan())
  assert_true(phi2z(m, WGS84_E, @double.not_a_number).is_nan())
}

///|
test "phi2z takes 16 passes at most: an answer on the 16th, NaN where proj4js's -9999 needs a 17th" {
  let m = Trig::moonbit()
  assert_true(close(phi2z(m, 0.6547, 0.5), 0.9080898229431401))
  assert_true(phi2z(m, 0.6995, 0.5).is_nan())
}

///|
test "iqsfnz inverts qsfnz, snaps to a pole within 1e-6 of its q, and is NaN beyond" {
  let m = Trig::moonbit()
  let e = WGS84_E
  let qp = 1.9955310875028376
  assert_true(close(qsfnz(m, e, 1.0), qp))
  assert_eq(iqsfnz(m, e, 0.0), 0.0)
  assert_true(close(iqsfnz(m, e, 1.0), 0.526836802909224))
  assert_true(close(iqsfnz(m, e, -1.0), -0.5268368029092247))
  assert_true(close(iqsfnz(m, e, 1.9), 1.2614222797274743))
  assert_eq(iqsfnz(m, e, qp), HALF_PI)
  assert_eq(iqsfnz(m, e, -qp), -HALF_PI)
  assert_eq(iqsfnz(m, e, 1.9955305875028375), HALF_PI)
  assert_eq(iqsfnz(m, e, -1.9955305875028375), -HALF_PI)
  assert_true(
    (iqsfnz(m, e, 1.9955290875028375) - 1.5693868546966079).abs() < 1.0e-9,
  )
  assert_true(
    (iqsfnz(m, e, -1.9955290875028375) + 1.5693868546966074).abs() < 1.0e-9,
  )
  assert_true(iqsfnz(m, e, 1.9956).is_nan())
  assert_true(iqsfnz(m, e, -1.999).is_nan())
}

///|
test "the meridian distance series: coefficients, mlfn and its inverse" {
  let m = Trig::moonbit()
  let en = mlfn_coefficients(WGS84_ES)
  assert_true(close(en.0, 0.9983242984527952))
  assert_true((en.1 - 0.0025146070605187045).abs() < 1.0e-17)
  assert_true((en.2 - 0.0000026390465943376217).abs() < 1.0e-20)
  assert_true((en.3 - 3.418046086595787e-9).abs() < 1.0e-23)
  assert_eq(mlfn(m, en, 0.0), 0.0)
  assert_true(close(mlfn(m, en, 0.6), 0.596652651096786))
  assert_true(close(mlfn(m, en, -1.2), -1.1962880020228082))
  assert_eq(imlfn(m, 0.0, en), 0.0)
  assert_true(close(imlfn(m, 0.5, en), 0.5029644190369973))
  assert_true(close(imlfn(m, -1.3, en), -1.3034678483279005))
  assert_true(close(imlfn(m, 1.5681349270982556, en), 1.5707672108819395))
  assert_true(imlfn(m, @double.not_a_number, en).is_nan())
}

///|
test "PROJ's meridian distance: pj_enfn, pj_mlfn and its inverse" {
  let m = Trig::moonbit()
  let en = pj_enfn(WGS84_ES)
  let expected = [
    0.9983242984313436, 0.005018678421484986, 0.000021002980978867826, 1.0936603392140145e-7,
    6.178058818421671e-10,
  ]
  for i, v in expected {
    assert_true((en[i] - v).abs() <= 1.0e-13 * v)
  }
  assert_eq(pj_mlfn(0.0, 0.0, 1.0, en), 0.0)
  assert_true(
    close(pj_mlfn(0.6, m.sin(0.6), m.cos(0.6), en), 0.5966526510872483),
  )
  assert_true(
    close(pj_mlfn(-1.2, m.sin(-1.2), m.cos(-1.2), en), -1.196288001874641),
  )
  assert_eq(pj_inv_mlfn(m, 0.0, WGS84_ES, en), 0.0)
  assert_true(close(pj_inv_mlfn(m, 0.5, WGS84_ES, en), 0.5029644190403505))
  assert_true(close(pj_inv_mlfn(m, -1.3, WGS84_ES, en), -1.3034678484708022))
}

///|
test "the authalic latitude series: authset and authlat" {
  let m = Trig::moonbit()
  let apa = authset(WGS84_ES)
  let expected = [
    0.0022392088624808466, 0.0000028830839728913995, 4.924615306837753e-9,
  ]
  for i, v in expected {
    assert_true((apa[i] - v).abs() <= 1.0e-13 * v)
  }
  assert_eq(authlat(m, 0.0, apa), 0.0)
  assert_true(close(authlat(m, 0.6, apa), 0.6020889754193036))
  assert_true(close(authlat(m, -1.2, apa), -1.2015096350224603))
}

///|
test "at an eccentricity of 0.3 every term of the series and every pass of the iterations counts" {
  let m = Trig::moonbit()
  let e = 0.3
  let es = 0.09
  assert_true(close(msfnz(e, m.sin(0.6), m.cos(0.6)), 0.8374377388614404))
  assert_true(close(tsfnz(m, e, 0.6, m.sin(0.6)), 0.5552648366784718))
  assert_true(close(tsfnz(m, e, -1.2, m.sin(-1.2)), 4.891607611009861))
  assert_true(close(phi2z(m, e, 0.5), 0.689033618306965))
  assert_true(close(phi2z(m, e, 2.5), -0.856307997819882))
  assert_true(close(qsfnz(m, e, m.sin(0.6)), 1.0478294140738793))
  assert_true(close(qsfnz(m, e, m.sin(-1.2)), -1.7914485777545923))
  assert_true(close(qsfnz(m, e, 1.0), 1.938876132749439))
  assert_true(close(iqsfnz(m, e, 1.0), 0.5701823285610959))
  assert_true(close(iqsfnz(m, e, -1.7), -1.0951852522786634))
  let en = mlfn_coefficients(es)
  let coefficients = [
    0.97710607421875, 0.0345414111328125, 0.0005066455078124999, 0.000008305664062499999,
  ]
  for i, v in [en.0, en.1, en.2, en.3] {
    assert_true((v - coefficients[i]).abs() <= 1.0e-13 * coefficients[i])
  }
  assert_true(close(mlfn(m, en, 0.6), 0.5544155950832669))
  assert_true(close(mlfn(m, en, -1.2), -1.1486845433752426))
  assert_true(close(imlfn(m, 0.5, en), 0.5425484470508024))
  assert_true(close(imlfn(m, -1.3, en), -1.3462225543614075))
  let en = pj_enfn(es)
  let coefficients = [
    0.9771053734283447, 0.06710537342834473, 0.003786915618896484, 0.0002654074951171875,
    0.000020182763671874995,
  ]
  for i, v in coefficients {
    assert_true((en[i] - v).abs() <= 1.0e-13 * v)
  }
  assert_true(
    close(pj_mlfn(0.6, m.sin(0.6), m.cos(0.6), en), 0.554415283502011),
  )
  assert_true(
    close(pj_mlfn(-1.2, m.sin(-1.2), m.cos(-1.2), en), -1.1486797029789089),
  )
  assert_true(close(pj_inv_mlfn(m, 0.5, es, en), 0.542548629939316))
  assert_true(close(pj_inv_mlfn(m, -1.3, es, en), -1.346226766432103))
  let apa = authset(es)
  let coefficients = [
    0.03146978035714286, 0.0005659071428571428, 0.000011966544434857633,
  ]
  for i, v in coefficients {
    assert_true((apa[i] - v).abs() <= 1.0e-13 * v)
  }
  assert_true(close(authlat(m, 0.6, apa), 0.6297080193177236))
  assert_true(close(authlat(m, -1.2, apa), -1.2207024387254395))
}
