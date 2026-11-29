///|
fn slots() -> FixedArray[Double] {
  let s = FixedArray::makei(@proj.DEFINITION_SLOTS, i => 100.0 + i.to_double())
  s[0] = 20.0
  s[4] = 7.0
  for i in [3, 12, 30, 31, 32, 33] {
    s[i] = 0.0
  }
  s
}

///|
test "decode puts each slot in its own field" {
  let d = @proj.Definition::decode(slots()).unwrap()
  assert_true(d.proj is Omerc)
  assert_eq(d.a, 101.0)
  assert_eq(d.b, 102.0)
  assert_eq(d.towgs84, [105.0, 106.0, 107.0, 108.0, 109.0, 110.0, 111.0])
  assert_eq(d.to_meter, 113.0)
  assert_eq(d.from_greenwich, 114.0)
  assert_eq(d.long_wrap, 115.0)
  assert_eq(d.lat0, 116.0)
  assert_eq(d.lat1, 117.0)
  assert_eq(d.lat2, 118.0)
  assert_eq(d.lat_ts, 119.0)
  assert_eq(d.long0, 120.0)
  assert_eq(d.long1, 121.0)
  assert_eq(d.long2, 122.0)
  assert_eq(d.alpha, 123.0)
  assert_eq(d.gamma, 124.0)
  assert_eq(d.longc, 125.0)
  assert_eq(d.x0, 126.0)
  assert_eq(d.y0, 127.0)
  assert_eq(d.k0, 128.0)
  assert_eq(d.zone, 129)
  assert_eq([d.r_a, d.datum_wgs84, d.south, d.no_uoff, d.no_rot, d.czech], [
    false, false, false, false, false, false,
  ])
}

///|
test "decode reads each flag from its own slot, set by any non-zero value" {
  let flag_slots = [3, 12, 30, 31, 32, 33]
  for i, slot in flag_slots {
    let s = slots()
    s[slot] = if i % 2 == 0 { 1.0 } else { -2.5 }
    let d = @proj.Definition::decode(s).unwrap()
    let flags = [d.r_a, d.datum_wgs84, d.south, d.no_uoff, d.no_rot, d.czech]
    assert_eq(flags, Array::makei(6, j => j == i))
  }
}

///|
test "decode maps the projection index in the order of FORMATS.md's table" {
  let is_method : Array[(@proj.Method) -> Bool] = [
    m => m is LongLat,
    m => m is Merc,
    m => m is Tmerc,
    m => m is Utm,
    m => m is Lcc,
    m => m is Aea,
    m => m is Aeqd,
    m => m is Stere,
    m => m is Sterea,
    m => m is Cass,
    m => m is Laea,
    m => m is Eqc,
    m => m is Eqdc,
    m => m is Sinu,
    m => m is Eck6,
    m => m is Moll,
    m => m is Robin,
    m => m is Cea,
    m => m is Mill,
    m => m is Poly,
    m => m is Omerc,
    m => m is Somerc,
    m => m is Krovak,
    m => m is Ortho,
    m => m is Gnom,
    m => m is Eqearth,
    m => m is Bonne,
  ]
  let s = slots()
  for i, is_expected in is_method {
    s[0] = i.to_double()
    assert_true(is_expected(@proj.Definition::decode(s).unwrap().proj))
  }
  for index in [-1.0, 27.0, 0.5, @double.not_a_number] {
    s[0] = index
    assert_true(@proj.Definition::decode(s) is None)
  }
}

///|
test "decode takes 0, 3 or 7 towgs84 values, a missing zone as 0, and slots past the 34th" {
  let s = slots()
  s[4] = 0.0
  assert_eq(@proj.Definition::decode(s).unwrap().towgs84, [])
  s[4] = 3.0
  assert_eq(@proj.Definition::decode(s).unwrap().towgs84, [105.0, 106.0, 107.0])
  for count in [-1.0, 1.0, 2.0, 4.0, 5.0, 6.0, 8.0, @double.not_a_number] {
    s[4] = count
    assert_true(@proj.Definition::decode(s) is None)
  }
  s[4] = 0.0
  s[29] = @double.not_a_number
  assert_eq(@proj.Definition::decode(s).unwrap().zone, 0)
  s[29] = -54.0
  s[30] = @double.not_a_number
  assert_eq(@proj.Definition::decode(s).unwrap().zone, -54)
  s[30] = 0.0
  let longer = FixedArray::make(35, 0.0)
  longer[1] = 6378137.0
  longer[34] = 9.0
  assert_eq(@proj.Definition::decode(longer).unwrap().a, 6378137.0)
  assert_true(@proj.Definition::decode(s[:34]) is Some(_))
}
