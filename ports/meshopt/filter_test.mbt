// Expected outputs come from meshoptimizer 1.3.0's npm MeshoptDecoder on the same streams.

///|
/// One element as a version 1 stream whose byte lanes are all literal (control 3) on XOR
/// channels over a zero baseline: the filter gets `element` as it is.
fn literal(element : FixedArray[Byte]) -> FixedArray[Byte] {
  let size = element.length()
  let lanes = size / 4
  let tail = size + lanes
  let pad = if tail < 24 { 24 - tail } else { 0 }
  let source = FixedArray::make(1 + lanes + size + pad + tail, b'\x00')
  source[0] = b'\xa1'
  for i in 0..<lanes {
    source[1 + i] = b'\xff'
    source[source.length() - 1 - i] = b'\x02'
  }
  for i in 0..<size {
    source[1 + lanes + i] = element[i]
  }
  source
}

///|
fn filtered(
  element : FixedArray[Byte],
  filter : @meshopt.Filter,
) -> FixedArray[Byte]? {
  decoded(1, element.length(), literal(element), Attributes, filter~)
}

///|
test "octahedral filter of 4 bytes keeps an axis and w" {
  assert_eq(filtered([0, 0, 127, 5], Octahedral), Some([0, 0, 127, 5]))
  assert_eq(filtered([127, 0, 127, 200], Octahedral), Some([127, 0, 0, 200]))
  assert_eq(filtered([0, 129, 127, 0], Octahedral), Some([0, 129, 0, 0]))
}

///|
test "octahedral filter of 4 bytes scales to length 127" {
  assert_eq(filtered([3, 4, 20, 0], Octahedral), Some([27, 36, 119, 0]))
  assert_eq(filtered([100, 27, 127, 0], Octahedral), Some([123, 33, 0, 0]))
}

///|
test "octahedral filter of 4 bytes folds the lower hemisphere by the signs of x and y" {
  assert_eq(filtered([192, 64, 127, 1], Octahedral), Some([166, 90, 255, 1]))
  assert_eq(filtered([64, 192, 127, 1], Octahedral), Some([90, 166, 255, 1]))
  assert_eq(filtered([255, 0, 1, 0], Octahedral), Some([129, 0, 0, 0]))
  assert_eq(filtered([128, 128, 128, 0], Octahedral), Some([62, 62, 164, 0]))
}

///|
test "octahedral filter gives 0 for the zero vector" {
  assert_eq(filtered([0, 0, 0, 9], Octahedral), Some([0, 0, 0, 9]))
  assert_eq(
    filtered([0, 0, 0, 0, 0, 0, 1, 0], Octahedral),
    Some([0, 0, 0, 0, 0, 0, 1, 0]),
  )
}

///|
test "octahedral filter of 8 bytes reads signed x and y and the low 15 bits of z" {
  assert_eq(
    filtered([0, 0, 0, 0, 255, 127, 7, 0], Octahedral),
    Some([0, 0, 0, 0, 255, 127, 7, 0]),
  )
  assert_eq(
    filtered([212, 254, 200, 0, 232, 3, 254, 255], Octahedral),
    Some([181, 193, 135, 41, 210, 103, 254, 255]),
  )
  assert_eq(
    filtered([0, 64, 0, 192, 255, 127, 0, 0], Octahedral),
    Some([130, 90, 126, 165, 255, 255, 0, 0]),
  )
  assert_eq(
    filtered([0, 0, 0, 0, 100, 128, 3, 0], Octahedral),
    Some([0, 0, 0, 0, 255, 127, 3, 0]),
  )
  assert_eq(
    filtered([1, 0, 2, 0, 255, 255, 0, 0], Octahedral),
    Some([1, 0, 2, 0, 255, 127, 0, 0]),
  )
  assert_eq(
    filtered([0, 128, 255, 127, 0, 0, 0, 0], Octahedral),
    Some([65, 52, 191, 203, 126, 151, 0, 0]),
  )
}

///|
test "quaternion filter puts the restored component where the low 2 bits say" {
  assert_eq(
    filtered([100, 0, 200, 0, 44, 1, 252, 3], Quaternion),
    Some([164, 123, 217, 8, 178, 17, 139, 26]),
  )
  assert_eq(
    filtered([100, 0, 200, 0, 44, 1, 253, 3], Quaternion),
    Some([139, 26, 164, 123, 217, 8, 178, 17]),
  )
  assert_eq(
    filtered([100, 0, 200, 0, 44, 1, 254, 3], Quaternion),
    Some([178, 17, 139, 26, 164, 123, 217, 8]),
  )
  assert_eq(
    filtered([0, 0, 0, 0, 0, 0, 255, 7], Quaternion),
    Some([0, 0, 0, 0, 0, 0, 255, 127]),
  )
}

///|
test "quaternion filter reads signed components and a signed scale" {
  assert_eq(
    filtered([88, 250, 0, 0, 0, 0, 255, 7], Quaternion),
    Some([250, 191, 0, 0, 0, 0, 213, 110]),
  )
  assert_eq(
    filtered([5, 0, 250, 255, 7, 0, 252, 255], Quaternion),
    Some([0, 0, 119, 59, 11, 31, 116, 134]),
  )
  assert_eq(
    filtered([1, 0, 2, 0, 3, 0, 4, 0], Quaternion),
    Some([128, 118, 238, 12, 220, 25, 202, 38]),
  )
  assert_eq(
    filtered([0, 0, 0, 0, 0, 0, 0, 128], Quaternion),
    Some([1, 128, 0, 0, 0, 0, 0, 0]),
  )
}

///|
test "quaternion filter restores 0 where the three components exceed the scale" {
  assert_eq(
    filtered([184, 11, 184, 11, 184, 11, 253, 7], Quaternion),
    Some([165, 132, 0, 0, 165, 132, 165, 132]),
  )
  assert_eq(
    filtered([255, 127, 0, 128, 1, 0, 255, 127], Quaternion),
    Some([130, 90, 126, 165, 1, 0, 0, 0]),
  )
}

///|
test "quaternion filter treats a scale of 0 as 3" {
  assert_eq(
    filtered([0, 0, 0, 0, 0, 0, 0, 0], Quaternion),
    Some([255, 127, 0, 0, 0, 0, 0, 0]),
  )
}

///|
test "exponential filter multiplies a signed 24-bit mantissa by 2 to a signed exponent" {
  assert_eq(filtered([1, 0, 0, 0], Exponential), Some([0, 0, 128, 63]))
  assert_eq(filtered([255, 255, 255, 0], Exponential), Some([0, 0, 128, 191]))
  assert_eq(filtered([3, 0, 0, 1], Exponential), Some([0, 0, 192, 64]))
  assert_eq(filtered([3, 0, 0, 255], Exponential), Some([0, 0, 192, 63]))
  assert_eq(
    filtered([255, 255, 127, 233], Exponential),
    Some([254, 255, 127, 63]),
  )
  assert_eq(filtered([0, 0, 128, 233], Exponential), Some([0, 0, 128, 191]))
  assert_eq(filtered([0, 0, 0, 0], Exponential), Some([0, 0, 0, 0]))
}

///|
test "exponential filter at the ends of the exponent range" {
  assert_eq(filtered([1, 0, 0, 127], Exponential), Some([0, 0, 0, 127]))
  assert_eq(
    filtered([255, 255, 127, 105], Exponential),
    Some([254, 255, 127, 127]),
  )
  assert_eq(filtered([255, 255, 255, 104], Exponential), Some([0, 0, 128, 243]))
  assert_eq(filtered([1, 0, 0, 130], Exponential), Some([0, 0, 128, 0]))
  assert_eq(filtered([5, 0, 0, 130], Exponential), Some([0, 0, 160, 1]))
  assert_eq(filtered([1, 0, 0, 129], Exponential), Some([0, 0, 0, 0]))
  assert_eq(filtered([1, 0, 0, 128], Exponential), Some([0, 0, 128, 255]))
}

///|
test "exponential filter decodes every word of an element" {
  assert_eq(
    filtered([3, 0, 0, 1, 3, 0, 0, 255], Exponential),
    Some([0, 0, 192, 64, 0, 0, 192, 63]),
  )
}

///|
test "color filter of 4 bytes turns YCoCg into RGB at full alpha" {
  assert_eq(filtered([255, 0, 0, 255], Color), Some([255, 255, 255, 255]))
  assert_eq(filtered([128, 127, 0, 255], Color), Some([255, 128, 1, 255]))
  assert_eq(filtered([128, 128, 127, 255], Color), Some([129, 255, 129, 255]))
  assert_eq(filtered([200, 156, 166, 255], Color), Some([190, 110, 134, 255]))
}

///|
test "color filter of 4 bytes scales by the alpha's highest bit" {
  assert_eq(filtered([100, 20, 226, 128], Color), Some([150, 70, 110, 0]))
  assert_eq(filtered([100, 20, 226, 64], Color), Some([45, 141, 221, 0]))
  assert_eq(filtered([100, 20, 226, 65], Color), Some([45, 141, 221, 6]))
  assert_eq(filtered([60, 5, 251, 37], Color), Some([27, 223, 243, 45]))
  assert_eq(filtered([7, 1, 1, 16], Color), Some([58, 66, 41, 0]))
  assert_eq(filtered([7, 1, 1, 8], Color), Some([119, 136, 85, 0]))
  assert_eq(filtered([7, 1, 1, 4], Color), Some([255, 35, 182, 0]))
  assert_eq(filtered([10, 3, 2, 3], Color), Some([167, 252, 169, 255]))
  assert_eq(filtered([10, 3, 2, 2], Color), Some([167, 252, 169, 0]))
  assert_eq(filtered([10, 3, 2, 1], Color), Some([245, 244, 251, 255]))
}

///|
test "color filter gives 0 for an alpha of 0" {
  assert_eq(filtered([10, 3, 2, 0], Color), Some([0, 0, 0, 0]))
  assert_eq(
    filtered([10, 0, 3, 0, 2, 0, 0, 0], Color),
    Some([0, 0, 0, 0, 0, 0, 0, 0]),
  )
}

///|
test "color filter of 8 bytes reads unsigned Y, signed Co and Cg and a 16-bit alpha" {
  assert_eq(
    filtered([255, 255, 0, 0, 0, 0, 255, 255], Color),
    Some([255, 255, 255, 255, 255, 255, 255, 255]),
  )
  assert_eq(
    filtered([64, 156, 224, 177, 152, 58, 255, 255], Color),
    Some([136, 19, 216, 214, 200, 175, 255, 255]),
  )
  assert_eq(
    filtered([232, 3, 200, 0, 212, 254, 0, 128], Color),
    Some([220, 5, 188, 2, 76, 4, 0, 0]),
  )
  assert_eq(
    filtered([232, 3, 200, 0, 212, 254, 1, 64], Color),
    Some([184, 11, 120, 5, 152, 8, 6, 0]),
  )
  assert_eq(
    filtered([232, 3, 200, 0, 212, 254, 1, 1], Color),
    Some([117, 239, 174, 94, 17, 39, 129, 1]),
  )
  assert_eq(
    filtered([232, 3, 200, 0, 212, 254, 0, 1], Color),
    Some([117, 239, 174, 94, 17, 39, 0, 0]),
  )
  assert_eq(
    filtered([244, 1, 30, 0, 20, 0, 3, 2], Color),
    Some([159, 127, 32, 130, 156, 112, 192, 1]),
  )
  assert_eq(
    filtered([244, 1, 30, 0, 20, 0, 0, 16], Color),
    Some([240, 15, 64, 16, 16, 14, 0, 0]),
  )
  assert_eq(
    filtered([244, 1, 30, 0, 20, 0, 16, 0], Color),
    Some([140, 115, 33, 198, 18, 132, 0, 0]),
  )
  assert_eq(
    filtered([10, 0, 3, 0, 2, 0, 1, 0], Color),
    Some([245, 255, 244, 255, 251, 255, 255, 255]),
  )
}
