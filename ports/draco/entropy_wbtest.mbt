///|
test "BitDecoder::start: the state is the last one to three bytes, as the last byte's top bits say" {
  let d = BitDecoder::new([])
  assert_true(d.start(buffer_of([0, 2, 0x34, 0x52])))
  assert_eq((d.state, d.offset), (0x2234, 0))
  assert_true(d.start(buffer_of([0, 4, 0xaa, 0x56, 0x34, 0x82])))
  assert_eq((d.state, d.offset), (0x024456, 1))
  assert_false(d.start(buffer_of([0, 1, 0x40])))
  assert_false(d.start(buffer_of([0, 2, 0x00, 0x80])))
}

///|
test "BitDecoder::start: refuses a state of ANS_L_BASE * 256 or more" {
  let d = BitDecoder::new([])
  assert_true(d.start(buffer_of([0, 3, 0xff, 0xef, 0x8f])))
  assert_eq(d.state, 0xfffff)
  assert_false(d.start(buffer_of([0, 3, 0x00, 0xf0, 0x8f])))
}

///|
test "BitDecoder::start: the size is a u32 before bitstream 2.2" {
  let b = buffer_of([0, 1, 0, 0, 0, 0x05])
  b.version = bitstream(2, 1)
  let d = BitDecoder::new(b.data)
  assert_true(d.start(b))
  assert_eq(b.pos, 6)
  assert_eq(d.state, 4096 + 5)
}

///|
test "SymbolDecoder::create: refuses a buffer of no version, probabilities cut short and sums other than the precision" {
  let unversioned : FixedArray[Byte] = [1, 0, 0, 0, 1, 0x40]
  assert_false(
    SymbolDecoder::new(unversioned, 2).create(Buffer::new(unversioned, 0, 6)),
  )
  let create = fn(bytes : Array[Int32]) {
    SymbolDecoder::new([], 2).create(buffer_of(bytes))
  }
  assert_true(create([1, 1, 0x40]))
  assert_false(create([1, 1]))
  assert_false(create([1, 1, 0x3f]))
  assert_false(create([2, 1, 0x40, 4]))
  assert_true(create([2, 0xfd, 0x3f, 4]))
}

///|
test "SymbolDecoder::create: a run token skips symbols of no probability" {
  let d = SymbolDecoder::new([], 2)
  assert_true(d.create(buffer_of([4, 11, 1, 0x40])))
  assert_eq(d.probs, [0, 0, 0, 4096])
}

///|
/// A table of `n` symbols (2^14 to 2^21 - 1), the first with all the probability.
fn symbol_table(n : Int32) -> Buffer {
  let data = FixedArray::make(n + 4, b'\x00')
  data[0] = ((n & 0x7f) | 0x80).to_byte()
  data[1] = (((n >> 7) & 0x7f) | 0x80).to_byte()
  data[2] = (n >> 14).to_byte()
  data[3] = b'\x01'
  data[4] = b'\x40'
  let b = Buffer::new(data, 0, data.length())
  b.version = bitstream(2, 2)
  b
}

///|
test "SymbolDecoder::create: MAX_SYMBOLS symbols at most" {
  let d = SymbolDecoder::new([], 2)
  assert_true(d.create(symbol_table(MAX_SYMBOLS)))
  assert_eq(d.num_symbols, MAX_SYMBOLS)
  assert_false(d.create(symbol_table(MAX_SYMBOLS + 1)))
}

///|
test "SymbolDecoder::start: the state is the last one to four bytes, below 256 times its base" {
  let d = SymbolDecoder::new([], 2)
  assert_true(d.start(buffer_of([2, 0x34, 0x52])))
  assert_eq((d.state, d.offset), (0x5234, 0))
  assert_true(d.start(buffer_of([4, 0xaa, 0x56, 0x34, 0x82])))
  assert_eq((d.state, d.offset), (0x027456, 1))
  let four = buffer_of([4, 0x78, 0x56, 0x3b, 0xc0])
  assert_true(d.start(four))
  assert_eq((d.state, d.offset), (0x3b9678, 0))
  assert_eq(four.pos, 5)
  assert_true(d.start(buffer_of([4, 0xff, 0xbf, 0x3f, 0xc0])))
  assert_eq(d.state, 0x3fffff)
  assert_false(d.start(buffer_of([4, 0x00, 0xc0, 0x3f, 0xc0])))
}

///|
test "SymbolDecoder::start: refuses an empty stream and one shorter than its last byte says" {
  let d = SymbolDecoder::new([], 2)
  assert_false(d.start(buffer_of([0])))
  assert_false(d.start(buffer_of([1, 0x40])))
  assert_false(d.start(buffer_of([2, 0x00, 0x80])))
}

///|
test "SymbolDecoder::start: a four-byte state reads the bytes before a shorter stream, never before the input" {
  let d = SymbolDecoder::new([], 2)
  let b = buffer_of([0x78, 0x56, 0x3c, 2, 0x00, 0xc0])
  b.pos = 3
  assert_true(d.start(b))
  assert_eq((d.state, d.offset), (0x423c, -2))
  assert_false(d.start(buffer_of([1, 0xc0])))
}

///|
test "decode_symbols: raw symbols of a one-symbol table" {
  let out = FixedArray::make(4, -1)
  let b = buffer_of([1, 1, 3, 7, 1, 0x40, 1, 0x00, 9])
  assert_true(decode_symbols(3, 1, b, out))
  assert_eq(out, [2, 2, 2, -1])
  assert_eq(b.pos, 8)
  assert_false(
    decode_symbols(5, 1, buffer_of([1, 1, 3, 7, 1, 0x40, 1, 0x00]), out),
  )
}

///|
test "decode_symbols: tagged values of the bit length their tag gives, per component" {
  let out = FixedArray::make(4, -1)
  let b = buffer_of([0, 5, 15, 1, 0x40, 1, 0x00, 0x5a, 9])
  assert_true(decode_symbols(2, 1, b, out))
  assert_eq(out, [0xa, 0x5, -1, -1])
  assert_eq(b.pos, 8)
  let pairs = [0, 5, 15, 1, 0x40, 1, 0x00, 0x5a, 0x3c, 0]
  assert_true(decode_symbols(4, 2, buffer_of(pairs), out))
  assert_eq(out, [0xa, 0x5, 0xc, 0x3])
  assert_false(decode_symbols(6, 2, buffer_of(pairs), out))
}

///|
test "decode_symbols: tagged values of 32 bits at most" {
  let out = FixedArray::make(1, 0)
  let value = [1, 0x40, 1, 0x00, 0x78, 0x56, 0x34, 0x12]
  assert_true(decode_symbols(1, 1, buffer_of([0, 33, 127] + value), out))
  assert_eq(out, [0x12345678])
  assert_false(decode_symbols(1, 1, buffer_of([0, 34, 131] + value), out))
}
