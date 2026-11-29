///|
fn reader(bytes : Bytes) -> @pbf.Reader {
  @pbf.Reader::new(bytes)
}

///|
test "read_varint32 decodes 1 to 5 byte varints from their wire bytes" {
  let cases : Array[(Bytes, Int32)] = [
    (b"\x00", 0),
    (b"\x01", 1),
    (b"\x7f", 127),
    (b"\x80\x01", 128),
    (b"\xac\x02", 300),
    (b"\xff\x7f", 16383),
    (b"\x80\x80\x01", 16384),
    (b"\xff\xff\x7f", 2097151),
    (b"\xff\xff\xff\x7f", 268435455),
    (b"\xff\xff\xff\xff\x07", 0x7fffffff),
  ]
  for c in cases {
    let r = reader(c.0)
    assert_eq(r.read_varint32(), c.1)
    assert_true(r.at_end() && !r.failed())
    let w = @pbf.Writer::new()
    w.write_varint32(c.1)
    assert_eq(w.to_bytes(), c.0)
  }
}

///|
test "read_varint32 keeps the low 32 bits of a 10-byte negative int32" {
  for v in [-2, -0x12345678, -0x80000000] {
    let w = @pbf.Writer::new()
    w.write_varint32(v)
    let b = w.to_bytes()
    assert_eq(b.length(), 10)
    let r = reader(b)
    assert_eq(r.read_varint32(), v)
    assert_true(r.at_end() && !r.failed())
  }
}

///|
test "varints longer than 10 bytes record VarintTooLong" {
  let b : Bytes = [
    0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x01,
  ]
  let r = reader(b)
  assert_eq(r.read_varint32(), 0)
  assert_eq(r.error(), Some(VarintTooLong(pos=0)))
  let r64 = reader(b)
  assert_eq(r64.read_varint64(), 0UL)
  assert_eq(r64.error(), Some(VarintTooLong(pos=0)))
}

///|
test "a failed read stops at the end and keeps the first error" {
  let b : Bytes = [0x05, 0x80, 0x80]
  // A view that ends before the varint terminates.
  let r = @pbf.Reader::new(b[1:3])
  assert_eq(r.read_varint32(), 0)
  assert_true(r.at_end())
  ignore(r.read_fixed32())
  assert_eq(r.error(), Some(UnexpectedEof(pos=3)))
  let short = reader([0x01, 0x02])
  assert_eq(short.read_fixed32(), 0U)
  assert_eq(short.error(), Some(UnexpectedEof(pos=0)))
  let long : Bytes = [
    0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x01,
  ]
  let first = reader(long)
  ignore(first.read_varint32())
  ignore(first.read_fixed32())
  assert_eq(first.error(), Some(VarintTooLong(pos=0)))
}

///|
test "a varint cut off by the end of the buffer is UnexpectedEof" {
  let r64 = reader(b"\x80\x80")
  assert_eq(r64.read_varint64(), 0UL)
  assert_eq(r64.error(), Some(UnexpectedEof(pos=2)))
  let empty = reader(b"\x05")
  assert_eq(empty.read_varint32(), 5)
  assert_eq(empty.read_varint32(), 0)
  assert_eq(empty.error(), Some(UnexpectedEof(pos=1)))
}

///|
test "fixed-width fields may end exactly at the end of the buffer" {
  let r = reader(b"\x01\x02\x03\x04")
  assert_eq(r.read_fixed32(), 0x04030201U)
  assert_true(r.at_end() && !r.failed())
  let r64 = reader(b"\x01\x02\x03\x04\x05\x06\x07\x08")
  assert_eq(r64.read_fixed64(), 0x0807060504030201UL)
  assert_true(r64.at_end() && !r64.failed())
}

///|
test "tags and wire types have protobuf's values" {
  assert_eq(
    (@pbf.WIRE_VARINT, @pbf.WIRE_FIXED64, @pbf.WIRE_LEN, @pbf.WIRE_FIXED32),
    (0, 1, 2, 5),
  )
  assert_eq(@pbf.tag(3, @pbf.WIRE_LEN), 0x1a)
  let w = @pbf.Writer::new()
  w.write_tag(3, @pbf.WIRE_LEN)
  w.write_tag(1, @pbf.WIRE_FIXED32)
  assert_eq(w.to_bytes(), b"\x1a\x0d")
}

///|
test "zigzag and 64-bit integers round-trip" {
  let w = @pbf.Writer::new()
  for v in [0, -1, 1, -64, 64, 0x7fffffff, -0x80000000] {
    w.write_svarint32(v)
  }
  for v in [0L, -1L, 9007199254740993L, -9223372036854775808L] {
    w.write_sint64(v)
  }
  w.write_varint(18446744073709551615UL)
  let r = reader(w.to_bytes())
  for v in [0, -1, 1, -64, 64, 0x7fffffff, -0x80000000] {
    assert_eq(r.read_svarint32(), v)
  }
  for v in [0L, -1L, 9007199254740993L, -9223372036854775808L] {
    assert_eq(r.read_sint64(), v)
  }
  assert_eq(r.read_int64(), -1L)
  assert_true(r.at_end() && !r.failed())
}

///|
test "fixed-width, float, double and bool fields" {
  let w = @pbf.Writer::new()
  w.write_fixed32(0xdeadbeefU)
  w.write_fixed64(0x0123456789abcdefUL)
  w.write_fixed32((1.5 : Float).reinterpret_as_uint())
  w.write_fixed64((-0.1 : Double).reinterpret_as_uint64())
  w.write_varint(1UL)
  w.write_varint(0UL)
  let r = reader(w.to_bytes())
  assert_eq(r.read_fixed32(), 0xdeadbeefU)
  assert_eq(r.read_fixed64(), 0x0123456789abcdefUL)
  assert_eq(r.read_float(), 1.5)
  assert_eq(r.read_double(), -0.1)
  assert_true(r.read_bool())
  assert_false(r.read_bool())
  assert_false(r.failed())
}

///|
test "strings decode UTF-8 and replace invalid sequences" {
  let w = @pbf.Writer::new()
  w.write_string("東京駅")
  w.write_bytes(([0x61, 0xff, 0x62] : Bytes))
  let r = reader(w.to_bytes())
  assert_eq(r.read_string(), "東京駅")
  assert_eq(r.read_string(), "a\u{FFFD}b")
}

///|
fn nested() -> Bytes {
  let inner = @pbf.Writer::new()
  inner.write_tag(1, @pbf.WIRE_VARINT)
  inner.write_varint(42UL)
  inner.write_tag(2, @pbf.WIRE_VARINT)
  inner.write_varint(43UL)
  let outer = @pbf.Writer::new()
  outer.write_tag(3, @pbf.WIRE_LEN)
  outer.write_bytes(inner.to_bytes())
  outer.write_tag(4, @pbf.WIRE_LEN)
  outer.write_bytes(([7, 8, 9] : Bytes))
  outer.to_bytes()
}

///|
test "read_bytes returns a view over the original buffer" {
  let r = reader(nested())
  r.skip(r.read_tag())
  assert_eq(r.read_tag(), @pbf.tag(4, @pbf.WIRE_LEN))
  let v = r.read_bytes()
  assert_eq(v.start_offset(), 8)
  assert_eq(v.to_owned(), b"\x07\x08\x09")
  assert_true(r.at_end() && !r.failed())
}

///|
test "enter and exit narrow the reader in place, skipping unread fields" {
  let r = reader(nested())
  ignore(r.read_tag())
  let token = r.enter()
  assert_eq(r.remaining(), 4)
  ignore(r.read_tag())
  assert_eq(r.read_varint32(), 42)
  r.exit(token)
  assert_eq(r.read_tag(), @pbf.tag(4, @pbf.WIRE_LEN))
  let bad = reader(b"\x02\x80\x80\x07")
  let outer = bad.enter()
  ignore(bad.read_varint32())
  bad.exit(outer)
  assert_true(bad.at_end() && bad.failed())
}

///|
test "reset repositions a reader and rejects bounds outside the buffer" {
  let r = reader(nested())
  r.reset(3, 4)
  assert_eq(r.read_varint32(), 42)
  assert_true(r.at_end() && !r.failed())
  r.reset(5, 100)
  assert_true(r.at_end())
  assert_eq(r.error(), Some(LengthOutOfRange(pos=5, 95)))
  r.reset(0, 1)
  assert_false(r.failed())
  let n = nested().length()
  r.reset(n - 1, n)
  assert_eq(r.read_varint32(), 9)
  assert_true(r.at_end() && !r.failed())
  r.reset(n, n)
  assert_true(r.at_end() && !r.failed())
  r.reset(n - 1, n + 1)
  assert_eq(r.error(), Some(LengthOutOfRange(pos=n - 1, 2)))
  r.reset(3, 2)
  assert_eq(r.error(), Some(LengthOutOfRange(pos=3, -1)))
  r.reset(-1, 2)
  assert_eq(r.error(), Some(LengthOutOfRange(pos=-1, 3)))
}

///|
test "skip handles every wire type" {
  let w = @pbf.Writer::new()
  w.write_tag(1, @pbf.WIRE_VARINT)
  w.write_varint(300UL)
  w.write_tag(2, @pbf.WIRE_FIXED64)
  w.write_fixed64(1UL)
  w.write_tag(3, @pbf.WIRE_LEN)
  w.write_string("skip me")
  w.write_tag(4, @pbf.WIRE_FIXED32)
  w.write_fixed32(1U)
  w.write_tag(5, @pbf.WIRE_VARINT)
  w.write_varint(7UL)
  let r = reader(w.to_bytes())
  for _ in 0..<4 {
    r.skip(r.read_tag())
  }
  assert_eq(r.read_tag(), @pbf.tag(5, @pbf.WIRE_VARINT))
  assert_eq(r.read_varint32(), 7)
  assert_false(r.failed())
}

///|
test "lengths beyond the buffer and group wire types are errors" {
  let r = reader([0x1a, 0x05, 0x01])
  ignore(r.read_tag())
  assert_true(r.read_bytes().is_empty())
  assert_eq(r.error(), Some(LengthOutOfRange(pos=1, 5)))
  let g = reader([0x0b])
  assert_eq(g.read_tag(), 0)
  assert_eq(g.error(), Some(UnsupportedWireType(pos=0, 3)))
  let e = reader([0x1a, 0x05, 0x01])
  ignore(e.read_tag())
  ignore(e.enter())
  assert_true(e.at_end() && e.failed())
}

///|
test "read_len_start skips a length-delimited field and gives its start" {
  let r = reader(b"\x03abc\x07")
  assert_eq(r.read_len_start(), 1)
  assert_eq(r.pos(), 4)
  assert_eq(r.read_varint32(), 7)
  assert_true(r.at_end() && !r.failed())
  // A length past the end fails and stops the reader.
  let bad = reader(b"\x09ab")
  ignore(bad.read_len_start())
  assert_true(bad.failed() && bad.at_end())
  let empty = reader(b"\x00\x07")
  assert_true(empty.read_bytes().is_empty())
  assert_eq(empty.read_varint32(), 7)
  assert_false(empty.failed())
  empty.reset(0, 2)
  assert_eq(empty.read_len_start(), 1)
  assert_eq(empty.pos(), 1)
  empty.reset(0, 2)
  let outer = empty.enter()
  assert_eq(empty.remaining(), 0)
  empty.exit(outer)
  assert_eq(empty.read_varint32(), 7)
  assert_false(empty.failed())
}

///|
test "read_string replaces each malformed subpart as @utf8.decode_lossy does" {
  let cases : Array[Bytes] = [
    b"", b"\xef\xbb\xbfa", b"\xe6\x9d", b"\xe6\x41", b"\xed\xa0\x80", b"\xf4\x90\x80\x80",
    b"\xf0\x9f\x9a\x89z", b"\xc0\xaf", b"\xff", b"\xc2\x80", b"\xc3\xa9", b"\xdf\xbf",
    b"\xc1\xbf", b"\xe0\xa0\x80", b"\xe0\x9f\xbf", b"\xe1\x80\x80", b"\xec\xbf\xbf",
    b"\xed\x9f\xbf", b"\xee\x80\x80", b"\xef\xbf\xbf", b"\xf0\x90\x80\x80", b"\xf0\x8f\xbf\xbf",
    b"\xf1\x80\x80\x80", b"\xf2\xa0\x90\x88", b"\xf3\xbf\xbf\xbf", b"\xf4\x8f\xbf\xbf",
    b"\xf5\x80\x80\x80", b"\xe2\x82", b"\xf0\x9f\x9a", b"\xc2\xc0", b"\xe0\xc0\x80",
    b"\xe1\xc0\x80", b"\xe1\x80\xc0", b"\xf0\xc0\x80\x80", b"\xf1\xc0\x80\x80", b"\xed\x80\x80",
    b"\xf4\x80\x80\x80", b"\xc3\xa9\x80",
  ]
  for bytes in cases {
    let w = @pbf.Writer::new()
    w.write_bytes(bytes)
    let r = @pbf.Reader::new(w.to_bytes())
    assert_eq(r.read_string(), @utf8.decode_lossy(bytes))
  }
}
