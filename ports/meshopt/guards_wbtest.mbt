///|
test "decode_vertex_buffer refuses an empty slice" {
  let target : FixedArray[Byte] = []
  assert_false(decode_vertex_buffer(target, 0, 4, [], 0, 0))
  assert_false(decode_vertex_buffer(target, 0, 4, [0xa1], 1, 1))
}

///|
test "decode_index_buffer refuses a slice shorter than its codes and table" {
  let target = FixedArray::make(6, b'\x00')
  assert_false(decode_index_buffer(target, 3, 2, [0xe1], 0, 1))
  let source = FixedArray::make(17, b'\x00')
  source[0] = b'\xe1'
  source[1] = b'\xf0'
  assert_false(decode_index_buffer(target, 3, 2, source, 0, 17))
}

///|
test "decode_index_sequence refuses a slice shorter than its indices and tail" {
  let target = FixedArray::make(2, b'\x00')
  assert_false(decode_index_sequence(target, 1, 2, [0xd1, 0x04, 0, 0, 0], 0, 5))
  assert_false(decode_index_sequence(target, 1, 2, [0xd1], 0, 1))
}
