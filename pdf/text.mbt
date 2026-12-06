///|
/// The bytes of a file being written.
priv struct Out {
  buf : Array[Byte]
}

///|
fn Out::new() -> Out {
  { buf: [], }
}

///|
/// `s`, which is ASCII.
fn Out::text(self : Out, s : String) -> Unit {
  for c in s {
    self.buf.push(c.to_int().to_byte())
  }
}

///|
fn Out::int(self : Out, v : Int64) -> Unit {
  if v < 0L {
    self.buf.push(b'-')
  }
  let digits : Array[Byte] = []
  let mut rest = v.abs()
  while true {
    digits.push((rest % 10L).to_int().to_byte() + b'0')
    rest = rest / 10L
    if rest == 0L {
      break
    }
  }
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    self.buf.push(digits[i])
  }
}

///|
/// Largest magnitude of a number in a page: PDF readers keep reals in 32 bits.
pub const MAX_NUMBER : Double = 1.0e7

///|
const DECIMALS : Int64 = 1_000_000L

///|
/// `v` (finite, at most `MAX_NUMBER` in magnitude) with up to six decimals and a space after it.
fn Out::number(self : Out, v : Double) -> Unit {
  let scaled = (v * DECIMALS.to_double()).round().to_int64()
  if scaled < 0L {
    self.buf.push(b'-')
  }
  let whole = scaled.abs() / DECIMALS
  let mut fraction = scaled.abs() % DECIMALS
  self.int(whole)
  if fraction != 0L {
    self.buf.push(b'.')
    let mut place = DECIMALS / 10L
    while fraction != 0L {
      self.buf.push((fraction / place).to_int().to_byte() + b'0')
      fraction = fraction % place
      place = place / 10L
    }
  }
  self.buf.push(b' ')
}

///|
fn usable(v : Double) -> Bool {
  v == v && v.abs() <= MAX_NUMBER
}

///|
fn hex(v : Int32) -> Byte {
  if v < 10 {
    v.to_byte() + b'0'
  } else {
    (v - 10).to_byte() + b'A'
  }
}
