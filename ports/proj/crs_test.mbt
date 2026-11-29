///|
test "Crs::new refuses an ellipsoid, unit or prime meridian out of range" {
  let merc = () => @proj.Definition::new(Merc, 6378137.0, 6356752.314245179)
  let nan = @double.not_a_number
  assert_true(@proj.Crs::new(merc()) is Some(_))
  let refused = (change : (@proj.Definition) -> Unit) => {
    let d = merc()
    change(d)
    @proj.Crs::new(d) is None
  }
  assert_true(refused(d => d.a = -6378137.0))
  assert_true(refused(d => d.a = nan))
  assert_true(refused(d => d.a = 1.0e300))
  assert_true(refused(d => d.b = 0.0))
  assert_true(refused(d => d.b = -1.0))
  assert_true(refused(d => d.b = nan))
  assert_true(refused(d => d.b = 6378137.5))
  assert_true(refused(d => d.to_meter = 0.0))
  assert_true(refused(d => d.to_meter = -0.3048))
  assert_true(refused(d => d.from_greenwich = 3.2))
  assert_true(refused(d => d.from_greenwich = -3.2))
  assert_true(refused(d => d.from_greenwich = nan))
  assert_false(refused(d => d.b = 6378137.0))
  assert_false(refused(d => d.to_meter = 0.3048))
  assert_false(refused(d => d.from_greenwich = 3.141592653589793))
  assert_false(refused(d => d.from_greenwich = -3.141592653589793))
  assert_false(
    refused(d => {
      d.a = 9.0e299
      d.b = 9.0e299
    }),
  )
}

///|
test "a UTM zone counts by its absolute value, from 1 to 60" {
  let utm = (zone : Int32) => {
    let d = @proj.Definition::new(Utm, 6378137.0, 6356752.314245179)
    d.zone = zone
    @proj.Crs::new(d)
  }
  let wgs = epsg(4326)
  let expected = @proj.transform(wgs, epsg(32654), 141.0, 35.0)
  assert_true(expected is Some(_))
  assert_eq(@proj.transform(wgs, utm(54).unwrap(), 141.0, 35.0), expected)
  assert_eq(@proj.transform(wgs, utm(-54).unwrap(), 141.0, 35.0), expected)
  assert_true(utm(1) is Some(_) && utm(60) is Some(_) && utm(-60) is Some(_))
  assert_true(utm(61) is None && utm(-61) is None)
  let unzoned = @proj.Definition::new(Utm, 6378137.0, 6356752.314245179)
  unzoned.long0 = 141.0 * D2R
  assert_eq(
    @proj.transform(wgs, @proj.Crs::new(unzoned).unwrap(), 141.0, 35.0),
    expected,
  )
}

///|
test "Definition::new gives the method and ellipsoid, no datum, zone, unit or flag, and no other parameter" {
  let d = @proj.Definition::new(Krovak, 6377397.155, 6356078.963)
  assert_true(d.proj is Krovak)
  assert_eq((d.a, d.b), (6377397.155, 6356078.963))
  assert_eq(d.towgs84, [])
  assert_eq(d.from_greenwich, 0.0)
  assert_eq(d.zone, 0)
  assert_eq([d.r_a, d.datum_wgs84, d.south, d.no_uoff, d.no_rot, d.czech], [
    false, false, false, false, false, false,
  ])
  let missing = [
    d.to_meter,
    d.long_wrap,
    d.lat0,
    d.lat1,
    d.lat2,
    d.lat_ts,
    d.long0,
    d.long1,
    d.long2,
    d.alpha,
    d.gamma,
    d.longc,
    d.x0,
    d.y0,
    d.k0,
  ]
  for v in missing {
    assert_true(v.is_nan())
  }
}

///|
test "towgs84 values past the seventh are ignored, as proj4js ignores them" {
  let bessel = (towgs84 : Array[Double]) => {
    let d = @proj.Definition::new(
      LongLat,
      6377397.155,
      (1.0 - 1.0 / 299.1528128) * 6377397.155,
    )
    d.towgs84 = towgs84
    @proj.Crs::new(d).unwrap()
  }
  let seven = [446.448, -125.157, 542.06, 0.15, 0.247, 0.842, -20.489]
  // proj4js 2.22.0: +proj=longlat +ellps=bessel +towgs84=446.448,-125.157,542.06,0.15,0.247,0.842,-20.489,99,98
  let expected = (10.002629528380925, 49.99921300135981)
  let wgs = epsg(4326)
  assert_true(
    near(
      @proj.transform(wgs, bessel([..seven, 99.0, 98.0]), 10.0, 50.0).unwrap(),
      expected,
      1.0e-9,
    ),
  )
  assert_true(
    near(
      @proj.transform(wgs, bessel(seven), 10.0, 50.0).unwrap(),
      expected,
      1.0e-9,
    ),
  )
}

///|
test "an oblique Mercator by two points refuses equal latitudes, a pole for a point or the center, and a first point on the equator, as proj4js throws" {
  let two_points = (lat0 : Double, lat1 : Double, lat2 : Double) => {
    let d = @proj.Definition::new(Omerc, 6378137.0, 6356752.314245179)
    d.lat0 = lat0 * D2R
    d.long1 = -120.0 * D2R
    d.lat1 = lat1 * D2R
    d.long2 = -100.0 * D2R
    d.lat2 = lat2 * D2R
    d.k0 = 1.0
    d.x0 = 0.0
    d.y0 = 0.0
    @proj.Crs::new(d)
  }
  let refused = [
    (40.0, 35.0, 35.0),
    (40.0, 90.0, 45.0),
    (40.0, -90.0, 45.0),
    (90.0, 35.0, 45.0),
    (-90.0, 35.0, 45.0),
    (40.0, 35.0, 90.0),
    (40.0, 35.0, -90.0),
    (0.0, 0.0, 45.0),
  ]
  for c in refused {
    assert_true(two_points(c.0, c.1, c.2) is None)
  }
  // 0.00001° is 1.7e-7 rad, just over the 1e-7 these are held to.
  let taken = [
    (40.0, 35.0, 45.0),
    (40.0, 35.0, 35.00001),
    (40.0, 89.99999, 45.0),
    (40.0, -89.99999, 45.0),
    (89.99999, 35.0, 45.0),
    (-89.99999, 35.0, 45.0),
    (40.0, 35.0, 89.99999),
    (40.0, 35.0, -89.99999),
    (0.0, 0.00001, 45.0),
    (0.0, -0.00001, 45.0),
  ]
  for c in taken {
    assert_true(two_points(c.0, c.1, c.2) is Some(_))
  }
}

///|
test "the first and last code of each EPSG range, as proj4js gives them, and their neighbors refused" {
  let wgs = epsg(4326)
  // proj4js 2.22.0 with the PROJ strings of bench/proj/golden.mjs.
  let cases = [
    (6669, (130.0, 33.25), (46589.962053229945, 27835.360959053185)),
    (6687, (154.5, 26.25), (49947.82020672495, 27791.101575829383)),
    (2443, (130.0, 33.25), (46589.962053229945, 27835.360959053185)),
    (2461, (154.5, 26.25), (49947.82020672495, 27791.101575829383)),
    (30161, (130.0, 33.25), (46800.09922345538, 27468.18722098887)),
    (30179, (154.5, 26.25), (50338.7336647029, 27281.921512650995)),
    (32601, (-176.0, 10.0), (609600.7725144558, 1105578.5891923993)),
    (32660, (178.0, 10.0), (609600.772514453, 1105578.5891923993)),
    (32701, (-176.0, -10.0), (609600.7725144558, 8894421.4108076)),
    (32760, (178.0, -10.0), (609600.772514453, 8894421.4108076)),
    (6688, (124.0, 30.0), (596450.1525673841, 3319206.2226613928)),
    (6692, (148.0, 30.0), (596450.1525673865, 3319206.2226613928)),
    (3097, (124.0, 30.0), (596450.1525673841, 3319206.2226613928)),
    (3101, (148.0, 30.0), (596450.1525673865, 3319206.2226613928)),
    (3092, (124.0, 30.0), (596604.4396557722, 3318485.366878435)),
    (3096, (148.0, 30.0), (596795.1939910321, 3318432.3205981934)),
    (3857, tokyo_station, (15558802.401652545, 4256843.186542427)),
    (3785, tokyo_station, (15558802.401652545, 4256843.186542427)),
    (900913, tokyo_station, (15558802.401652545, 4256843.186542427)),
  ]
  for c in cases {
    let (code, lonlat, expected) = c
    let xy = @proj.transform(wgs, epsg(code), lonlat.0, lonlat.1).unwrap()
    assert_true(near(xy, expected, 1.0e-6), msg=code.to_string())
  }
  let unknown = [
    4300, 4302, 4325, 4327, 4611, 4613, 6667, 6693, 2442, 2462, 30160, 30180, 32600,
    32661, 32700, 32761, 3091, 3102, 3784, 3786, 3856, 3858, 900912, 900914,
  ]
  for code in unknown {
    assert_true(@proj.Crs::from_epsg(code) is None, msg=code.to_string())
  }
  for code in [4326, 4612, 6668, 4301] {
    assert_true(epsg(code).is_geographic())
  }
}

///|
test "a shift between two datums goes through WGS 84, as proj4js gives it" {
  // proj4js 2.22.0 with the PROJ strings of bench/proj/golden.mjs.
  let cases = [
    (4301, 4612, (139.7671, 35.6812), (139.7638660290314, 35.68443888310747)),
    (4612, 4301, (139.7671, 35.6812), (139.77033413284113, 35.677960647310144)),
    (
      30169,
      6677,
      (-5701.993464301608, -35723.00993903457),
      (-5995.183489424257, -35367.232202595966),
    ),
    (
      6677,
      30169,
      (-5995.185165978678, -35367.230132542936),
      (-5701.993464333851, -35723.00993903457),
    ),
    (4301, 3857, (139.7671, 35.6812), (15558442.39765108, 4257287.073349285)),
    (
      3857,
      4301,
      (15558802.401652545, 4256843.186542427),
      (139.77033413284113, 35.677960647310144),
    ),
    (
      3094,
      6690,
      (400000.0, 3900000.0),
      (399745.71577561216, 3900739.0819419655),
    ),
  ]
  for c in cases {
    let (from, to, p, expected) = c
    let got = @proj.transform(epsg(from), epsg(to), p.0, p.1).unwrap()
    let tol = if epsg(to).is_geographic() { 1.0e-9 } else { 1.0e-6 }
    assert_true(near(got, expected, tol), msg="\{from} to \{to}")
  }
}

///|
test "a CRS declared +datum=WGS84 is shifted to directly; one with zero towgs84 through WGS 84, losing the height" {
  let geographic = (a, b, towgs84, datum_wgs84) => {
    let d = @proj.Definition::new(LongLat, a, b)
    d.towgs84 = towgs84
    d.datum_wgs84 = datum_wgs84
    @proj.Crs::new(d).unwrap()
  }
  // +proj=longlat +ellps=intl +towgs84=5000,3000,-4000
  let far = geographic(
    6378388.0,
    (1.0 - 1.0 / 297.0) * 6378388.0,
    [5000.0, 3000.0, -4000.0],
    false,
  )
  // +proj=longlat +a=6377397.155 +b=6356078.963 with +datum=WGS84, then with +towgs84=0,0,0
  let declared = geographic(6377397.155, 6356078.963, [0.0, 0.0, 0.0], true)
  let zero = geographic(6377397.155, 6356078.963, [0.0, 0.0, 0.0], false)
  let cases = [
    (far, declared, (10.02905780736155, 49.93798760382807)),
    (declared, far, (9.970860113936364, 50.06202113230847)),
    (far, zero, (10.02905780736155, 49.93798754490862)),
    (zero, far, (9.970863313991407, 50.06201437626081)),
  ]
  for c in cases {
    let (from, to, expected) = c
    assert_true(
      near(@proj.transform(from, to, 10.0, 50.0).unwrap(), expected, 1.0e-9),
    )
  }
}

///|
test "a 7-parameter datum to a 3-parameter one and to GRS80, as proj4js gives it" {
  let osgb = @proj.Definition::new(Tmerc, 6377563.396, 6356256.91)
  osgb.lat0 = 49.0 * D2R
  osgb.long0 = -2.0 * D2R
  osgb.k0 = 0.9996012717
  osgb.x0 = 400000.0
  osgb.y0 = -100000.0
  osgb.towgs84 = [446.448, -125.157, 542.06, 0.15, 0.247, 0.842, -20.489]
  let osgb = @proj.Crs::new(osgb).unwrap()
  let (x, y) = (530043.1949909067, 180358.2078843171)
  assert_true(
    near(
      @proj.transform(osgb, epsg(4301), x, y).unwrap(),
      (-0.13490221957598497, 51.50177168805044),
      1.0e-9,
    ),
  )
  assert_true(
    near(
      @proj.transform(epsg(4301), osgb, -0.1276, 51.5072).unwrap(),
      (530534.534285831, 180974.7745955725),
      1.0e-6,
    ),
  )
  assert_true(
    near(
      @proj.transform(osgb, epsg(4612), x, y).unwrap(),
      (-0.1275999874955332, 51.507199995395396),
      1.0e-9,
    ),
  )
}

///|
test "a CRS to itself gives the point back, and None for a coordinate that is not finite" {
  let ix = epsg(6677)
  assert_eq(@proj.transform(ix, ix, 1.5, -2.5), Some((1.5, -2.5)))
  assert_eq(@proj.transform(ix, ix, @double.not_a_number, 0.0), None)
  assert_eq(@proj.transform(ix, ix, 0.0, @double.not_a_number), None)
  assert_eq(@proj.transform(ix, ix, @double.infinity, 0.0), None)
  assert_eq(@proj.transform(ix, ix, 0.0, @double.neg_infinity), None)
  let wgs = epsg(4326)
  assert_eq(@proj.transform(wgs, ix, @double.infinity, 0.0), None)
  assert_eq(@proj.transform(wgs, ix, 0.0, @double.not_a_number), None)
  assert_eq(@proj.transform(ix, wgs, 0.0, @double.neg_infinity), None)
}

///|
test "where proj4js drops a false origin, has no answer, ignores +gamma or loses the Earth's center, the result is PROJ's" {
  let wgs = epsg(4326)
  // cs2cs +proj=longlat +ellps=WGS84 +towgs84=-6378137,0,0 +to +proj=longlat +datum=WGS84: the shift lands on
  // the Earth's center, where proj4js hands back the geocentric zeros.
  let centered = @proj.Definition::new(LongLat, 6378137.0, 6356752.314245179)
  centered.towgs84 = [-6378137.0, 0.0, 0.0]
  assert_true(
    near(
      @proj.transform(@proj.Crs::new(centered).unwrap(), wgs, 0.0, 0.0).unwrap(),
      (0.0, 90.0),
      1.0e-9,
    ),
  )
  let on_wgs84 = (proj : @proj.Method) => {
    let d = @proj.Definition::new(proj, 6378137.0, 6356752.314245179)
    d.towgs84 = [0.0, 0.0, 0.0]
    d.datum_wgs84 = true
    d.x0 = 1000.0
    d.y0 = 2000.0
    d
  }
  // PROJ 9.9: proj +proj=stere +lat_0=0 +lon_0=135 +x_0=1000 +y_0=2000 +k=0.9996 +datum=WGS84
  let stere = on_wgs84(Stere)
  stere.lat0 = 0.0
  stere.long0 = 135.0 * D2R
  stere.k0 = 0.9996
  assert_true(
    near(
      @proj.transform(wgs, @proj.Crs::new(stere).unwrap(), 100.0, 10.0).unwrap(),
      (-3986065.936603260, 1219485.725794797),
      1.0e-6,
    ),
  )
  // proj +proj=sinu +lon_0=20 +x_0=1000 +y_0=2000 +datum=WGS84, then with +R=6371000
  let sinu = on_wgs84(Sinu)
  sinu.long0 = 20.0 * D2R
  let sinu = @proj.Crs::new(sinu).unwrap()
  assert_true(
    near(
      @proj.transform(wgs, sinu, 50.0, -40.0).unwrap(),
      (2562815.708758553, -4427529.030350515),
      1.0e-6,
    ),
  )
  assert_eq(@proj.transform(sinu, wgs, 1000.0, 10005000.0), None)
  assert_eq(@proj.transform(sinu, wgs, 1000.0, -10001000.0), None)
  let sphere = (proj : @proj.Method) => {
    let d = @proj.Definition::new(proj, 6371000.0, 6371000.0)
    d.x0 = 1000.0
    d.y0 = 2000.0
    d
  }
  let sinu = sphere(Sinu)
  sinu.long0 = 20.0 * D2R
  assert_true(
    near(
      @proj.transform(wgs, @proj.Crs::new(sinu).unwrap(), 50.0, -40.0).unwrap(),
      (2556407.669772598, -4445797.065782350),
      1.0e-6,
    ),
  )
  // proj +proj=eck6 +lon_0=20 +x_0=1000 +y_0=2000 +R=6371000
  let eck6 = sphere(Eck6)
  eck6.long0 = 20.0 * D2R
  assert_true(
    near(
      @proj.transform(wgs, @proj.Crs::new(eck6).unwrap(), 50.0, -40.0).unwrap(),
      (2408293.377210370, -4949022.671429928),
      1.0e-6,
    ),
  )
  // proj -I +proj=gnom +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 +R=6371000
  let gnom = sphere(Gnom)
  gnom.lat0 = 35.0 * D2R
  gnom.long0 = 135.0 * D2R
  assert_true(
    near(
      @proj.transform(@proj.Crs::new(gnom).unwrap(), wgs, 1000.0, 2000.0).unwrap(),
      (135.0, 35.0),
      1.0e-9,
    ),
  )
  // proj +proj=omerc +lat_0=4 +lonc=115 +gamma=53.1301023611111 +k=0.99984 +no_rot +x_0=0 +y_0=0 +datum=WGS84
  let omerc = on_wgs84(Omerc)
  omerc.x0 = 0.0
  omerc.y0 = 0.0
  omerc.lat0 = 4.0 * D2R
  omerc.longc = 115.0 * D2R
  omerc.gamma = 53.1301023611111 * D2R
  omerc.k0 = 0.99984
  omerc.no_rot = true
  let omerc = @proj.Crs::new(omerc).unwrap()
  assert_true(
    near(
      @proj.transform(wgs, omerc, 115.0, 4.0).unwrap(),
      (738151.434430, 0.0),
      1.0e-5,
    ),
  )
  assert_true(
    near(
      @proj.transform(wgs, omerc, 110.0, 0.0).unwrap(),
      (27986.537477, 20965.829498),
      1.0e-5,
    ),
  )
}

///|
test "no projection traps on extreme parameters or coordinates, and every answer is finite" {
  let wgs = epsg(4326)
  let inf = @double.infinity
  let extremes = [
    @double.not_a_number,
    inf,
    -inf,
    1.0e308,
    -1.0e308,
    0.0,
    5.0e-324,
    1.5707963267948966,
    -3.141592653589793,
  ]
  let points = [
    (0.0, 0.0),
    (180.0, 90.0),
    (-180.0, -90.0),
    (1.0e308, -1.0e308),
    (5.0e-324, 1.0e7),
    (-2.0e7, 123.0),
  ]
  let mut answers = 0
  for index in 0..<27 {
    for sphere in [false, true] {
      for extreme in extremes {
        let s = FixedArray::make(@proj.DEFINITION_SLOTS, 0.0)
        s[0] = index.to_double()
        s[1] = 6378137.0
        s[2] = if sphere { 6378137.0 } else { 6356752.314245179 }
        s[13] = @double.not_a_number
        for i in 15..<30 {
          s[i] = extreme
        }
        guard @proj.Definition::decode(s) is Some(d) else {
          fail("index \{index}")
        }
        guard @proj.Crs::new(d) is Some(crs) else { continue }
        for p in points {
          for
            xy in [
              @proj.transform(wgs, crs, p.0, p.1),
              @proj.transform(crs, wgs, p.0, p.1),
            ] {
            if xy is Some((x, y)) {
              assert_true(x - x == 0.0 && y - y == 0.0)
              answers += 1
            }
          }
        }
      }
    }
  }
  assert_true(answers > 1000)
}
