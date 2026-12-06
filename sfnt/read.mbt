///|
/// A font file's bytes read big-endian. Errors are sticky: a read outside the bytes gives 0 and
/// turns `ok` false.
priv struct Data {
  bytes : Bytes
  mut ok : Bool
}

///|
fn Data::u8(self : Data, at : Int32) -> Int32 {
  guard at >= 0 && at < self.bytes.length() else {
    self.ok = false
    return 0
  }
  self.bytes[at].to_int()
}

///|
fn Data::u16(self : Data, at : Int32) -> Int32 {
  (self.u8(at) << 8) | self.u8(at + 1)
}

///|
fn Data::i16(self : Data, at : Int32) -> Int32 {
  let v = self.u16(at)
  if v >= 0x8000 {
    v - 0x10000
  } else {
    v
  }
}

///|
/// The 32 bits at `at`, as they are (negative from 0x80000000).
fn Data::bits32(self : Data, at : Int32) -> Int32 {
  (self.u16(at) << 16) | self.u16(at + 2)
}

///|
/// An offset or count of 32 bits; one that no file this size holds fails the read.
fn Data::u32(self : Data, at : Int32) -> Int32 {
  let v = self.bits32(at)
  guard v >= 0 && v <= self.bytes.length() else {
    self.ok = false
    return 0
  }
  v
}

///|
/// A table: where it starts in the file and its length; `len` is -1 for a table the font lacks.
priv struct Span {
  start : Int32
  len : Int32
}

///|
let absent : Span = { start: 0, len: -1, }

///|
/// Bytes being written big-endian.
priv struct Out {
  buf : Array[Byte]
}

///|
fn Out::u16(self : Out, v : Int32) -> Unit {
  self.buf.push((v >> 8).to_byte())
  self.buf.push(v.to_byte())
}

///|
fn Out::u32(self : Out, v : Int32) -> Unit {
  self.u16(v >> 16)
  self.u16(v)
}

///|
fn Out::copy(self : Out, data : Data, start : Int32, len : Int32) -> Unit {
  for i in start..<(start + len) {
    self.buf.push(data.bytes[i])
  }
}

///|
fn Out::align(self : Out, to : Int32) -> Unit {
  while self.buf.length() % to != 0 {
    self.buf.push(b'\x00')
  }
}

///|
/// The sum of `bytes` as 32-bit words, the last padded with zeros (wrapping).
fn checksum(bytes : ArrayView[Byte]) -> Int32 {
  let mut sum = 0
  for i, b in bytes {
    sum += b.to_int() << (24 - 8 * (i % 4))
  }
  sum
}
