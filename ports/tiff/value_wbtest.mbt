///|
/// The value of field type `t` in `body`, read past one byte that is not part of it.
fn value_of(little : Bool, t : Int32, body : Bytes) -> Double {
  let b = Bytes::makei(body.length() + 2, i => {
    if i >= 1 && i <= body.length() {
      body[i - 1]
    } else {
      b'\xee'
    }
  })
  let tiff : Tiff = { b, little, big: false, values: 0, max_values: 0, }
  tiff.value(t, 1)
}

///|
test "value reads the unsigned TIFF 6.0 field types in both byte orders" {
  for t in [1, 2, 7] {
    assert_eq(value_of(true, t, b"\xfe"), 254)
    assert_eq(value_of(false, t, b"\xfe"), 254)
  }
  assert_eq(value_of(true, 3, b"\xfe\xff"), 65534)
  assert_eq(value_of(false, 3, b"\xff\xfe"), 65534)
  for t in [4, 13] {
    assert_eq(value_of(true, t, b"\xfe\xff\xff\xff"), 4294967294)
    assert_eq(value_of(false, t, b"\xff\xff\xff\xfe"), 4294967294)
  }
  for t in [16, 18] {
    assert_eq(
      value_of(true, t, b"\x02\x00\x00\x00\x01\x00\x00\x00"),
      4294967298,
    )
    assert_eq(
      value_of(false, t, b"\x00\x00\x00\x01\x00\x00\x00\x02"),
      4294967298,
    )
  }
}

///|
test "value reads the signed field types as two's complement from half their range" {
  assert_eq(value_of(true, 6, b"\x7f"), 127)
  assert_eq(value_of(true, 6, b"\x80"), -128)
  assert_eq(value_of(false, 6, b"\xff"), -1)
  assert_eq(value_of(true, 8, b"\xff\x7f"), 32767)
  assert_eq(value_of(true, 8, b"\x00\x80"), -32768)
  assert_eq(value_of(true, 8, b"\xfe\xff"), -2)
  assert_eq(value_of(false, 8, b"\x80\x00"), -32768)
  assert_eq(value_of(true, 9, b"\xff\xff\xff\x7f"), 2147483647)
  assert_eq(value_of(true, 9, b"\x00\x00\x00\x80"), -2147483648)
  assert_eq(value_of(false, 9, b"\xff\xff\xff\xfe"), -2)
  assert_eq(value_of(true, 17, b"\x02\x00\x00\x00\x01\x00\x00\x00"), 4294967298)
  assert_eq(
    value_of(true, 17, b"\x00\x00\x00\x00\x00\x00\x00\x80"),
    -9223372036854775808,
  )
  assert_eq(
    value_of(false, 17, b"\x80\x00\x00\x00\x00\x00\x00\x00"),
    -9223372036854775808,
  )
}

///|
test "value reads small negative SLONG8 values exactly, as geotiff's getInt64 does" {
  assert_eq(value_of(true, 17, b"\xff\xff\xff\xff\xff\xff\xff\xff"), -1)
  assert_eq(value_of(false, 17, b"\xff\xff\xff\xff\xff\xff\xff\xfe"), -2)
  assert_eq(value_of(true, 17, b"\x18\xfc\xff\xff\xff\xff\xff\xff"), -1000)
  assert_eq(value_of(true, 17, b"\x00\xff\xff\xff\xff\xff\xff\xff"), -256)
  assert_eq(
    value_of(false, 17, b"\xff\xe0\x00\x00\x00\x00\x00\x00"),
    -9007199254740992,
  )
  assert_eq(
    value_of(true, 17, b"\xff\xff\xff\xff\xff\xff\xff\x7f"),
    9223372036854775807,
  )
}

///|
test "value reads rationals as quotients and floats by their bits" {
  assert_eq(value_of(true, 5, b"\x03\x00\x00\x00\x04\x00\x00\x00"), 0.75)
  assert_eq(value_of(false, 5, b"\x00\x00\x00\x03\x00\x00\x00\x04"), 0.75)
  assert_eq(value_of(true, 10, b"\xfd\xff\xff\xff\x04\x00\x00\x00"), -0.75)
  assert_eq(value_of(true, 10, b"\x03\x00\x00\x00\xfc\xff\xff\xff"), -0.75)
  assert_eq(value_of(false, 10, b"\xff\xff\xff\xfd\x00\x00\x00\x04"), -0.75)
  assert_eq(value_of(true, 11, b"\x00\x00\xc0\x3f"), 1.5)
  assert_eq(value_of(true, 11, b"\x00\x00\x20\xc0"), -2.5)
  assert_eq(value_of(false, 11, b"\x3f\xc0\x00\x00"), 1.5)
  assert_eq(value_of(true, 12, b"\x9a\x99\x99\x99\x99\x99\xb9\x3f"), 0.1)
  assert_eq(value_of(false, 12, b"\x3f\xb9\x99\x99\x99\x99\x99\x9a"), 0.1)
  assert_eq(value_of(false, 12, b"\xc0\x04\x00\x00\x00\x00\x00\x00"), -2.5)
}

///|
test "value is zero for field types TIFF does not define" {
  for t in [0, 14, 15, 19] {
    assert_eq(value_of(true, t, b"\x01\x02\x03\x04\x05\x06\x07\x08"), 0)
  }
}

///|
test "type_size gives the bytes of field types 1 to 13 and 16 to 18, else zero" {
  assert_eq(Array::makei(20, t => type_size(t)), [
    0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8, 4, 0, 0, 8, 8, 8, 0,
  ])
}

///|
fn needed(at : Double, n : Double) -> Double {
  let tiff : Tiff = {
    b: b"12345678",
    little: true,
    big: false,
    values: 0,
    max_values: 0,
  }
  try tiff.need(at, n) catch {
    Truncated(need) => need
    Invalid(_, _) => -99
  } noraise {
    _ => 0
  }
}

///|
test "need takes ranges ending at the last byte and names the end of longer ones" {
  assert_eq(needed(0, 8), 0)
  assert_eq(needed(8, 0), 0)
  assert_eq(needed(3, 5), 0)
  assert_eq(needed(0, 9), 9)
  assert_eq(needed(8, 1), 9)
  assert_eq(needed(-2, 1), -1)
  assert_eq(needed(4, -1), 3)
}

///|
test "geo_keys takes a directory shorter than its header as empty" {
  assert_eq(geo_keys([]), (0, 0))
  assert_eq(geo_keys([1, 1, 0]), (0, 0))
}

///|
test "geo_keys reads the projected, geographic and raster type keys" {
  assert_eq(
    geo_keys([1, 1, 0, 3, 1025, 0, 1, 2, 2048, 0, 1, 4612, 3072, 0, 1, 6677]),
    (6677, 2),
  )
  assert_eq(geo_keys([1, 1, 0, 1, 2048, 0, 1, 4612]), (4612, 0))
  assert_eq(geo_keys([1, 1, 0, 1, 1024, 0, 1, 4612]), (0, 0))
  assert_eq(geo_keys([1, 1, 0, 1, 1025, 0, 1, 1]), (0, 1))
}

///|
test "geo_keys passes over keys whose value lies in another tag" {
  assert_eq(geo_keys([1, 1, 0, 1, 3072, 34736, 1, 4326]), (0, 0))
  assert_eq(
    geo_keys([1, 1, 0, 2, 3072, 34737, 1, 6677, 2048, 0, 1, 4612]),
    (4612, 0),
  )
}

///|
test "geo_keys takes codes 1 to 32766, a projected one first" {
  let code = (projected : Double, geographic : Double) => {
    geo_keys([1, 1, 0, 2, 2048, 0, 1, geographic, 3072, 0, 1, projected]).0
  }
  assert_eq(code(1, 4612), 1)
  assert_eq(code(32766, 4612), 32766)
  assert_eq(code(32767, 4612), 0)
  assert_eq(code(40000, 0), 0)
  assert_eq(code(-5, 4612), 0)
  assert_eq(code(0, 1), 1)
  assert_eq(code(0, 32766), 32766)
  assert_eq(code(0, 32767), 0)
  assert_eq(code(0, 40000), 0)
  assert_eq(code(0, -5), 0)
  assert_eq(code(0, 0), 0)
}
