///|
fn written(f : (Out) -> Unit) -> String {
  let out = Out::new()
  f(out)
  String::from_array(out.buf.map(b => b.to_int().unsafe_to_char()))
}

///|
test "number: up to six decimals, trailing zeros dropped, a space after" {
  assert_eq(written(o => o.number(0.0)), "0 ")
  assert_eq(written(o => o.number(-0.0)), "0 ")
  assert_eq(written(o => o.number(12.0)), "12 ")
  assert_eq(written(o => o.number(-3.5)), "-3.5 ")
  assert_eq(written(o => o.number(0.05)), "0.05 ")
  assert_eq(written(o => o.number(-0.000001)), "-0.000001 ")
  assert_eq(written(o => o.number(0.0000004)), "0 ")
  assert_eq(written(o => o.number(-0.0000004)), "0 ")
  assert_eq(written(o => o.number(1.9999996)), "2 ")
  assert_eq(written(o => o.number(72.0 / 25.4)), "2.834646 ")
  assert_eq(written(o => o.number(MAX_NUMBER)), "10000000 ")
  assert_eq(written(o => o.number(1234567.125)), "1234567.125 ")
}

///|
test "int: digits and a sign" {
  assert_eq(written(o => o.int(0L)), "0")
  assert_eq(written(o => o.int(-45L)), "-45")
  assert_eq(written(o => o.int(9_999_999_999L)), "9999999999")
}

///|
test "usable: finite and within MAX_NUMBER" {
  assert_true(usable(0.0) && usable(-MAX_NUMBER) && usable(MAX_NUMBER))
  assert_false(usable(MAX_NUMBER * 1.001))
  assert_false(usable(0.0 / 0.0))
  assert_false(usable(1.0 / 0.0))
}

///|
test "is_date: D:, fourteen digits, Z" {
  assert_true(is_date("D:20261206093000Z"))
  for
    bad in [
      "", "D:2026120609300Z", "D:20261206093000", "d:20261206093000Z", "D-20261206093000Z",
      "D:2026120609300aZ", "D:20261206093000ZZ",
    ] {
    assert_false(is_date(bad))
  }
}
