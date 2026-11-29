///|
/// The faces and the number of points of an edgebreaker connectivity of bitstream 2.2 with the
/// standard traversal and no attribute seams: `counts` (encoded vertices, faces, symbols), the
/// symbols' bits in one byte, then the start faces' probability of a zero bit.
fn connectivity(
  counts : (Int32, Int32, Int32),
  symbols : Int32,
  start_faces~ : Int32 = 0,
) -> (FixedArray[Int32], Int32)? {
  let bytes = [
    counts.0,
    counts.1,
    0,
    counts.2,
    0,
    0,
    1,
    symbols,
    start_faces,
    1,
    0x00,
  ]
  decode_edgebreaker(buffer_of(bytes), TRAVERSAL_STANDARD).map(r => (r.1, r.2))
}

///|
test "decode_edgebreaker: E starts a triangle, R and L add one on its right and left, C closes a fan" {
  assert_eq(connectivity((3, 1, 1), 0b111), Some(([0, 1, 2], 3)))
  assert_eq(connectivity((4, 2, 2), 0b101_111), Some(([0, 1, 2, 2, 1, 3], 4)))
  assert_eq(connectivity((4, 2, 2), 0b011_111), Some(([0, 1, 2, 1, 3, 2], 4)))
  assert_eq(connectivity((3, 2, 2), 0b0_111), Some(([0, 1, 2, 1, 0, 2], 3)))
}

///|
test "decode_edgebreaker: leaves the buffer after the traversal's streams" {
  let b = buffer_of([3, 1, 0, 1, 0, 0, 1, 0b111, 0, 1, 0x00, 9, 9])
  assert_true(decode_edgebreaker(b, TRAVERSAL_STANDARD) is Some(_))
  assert_eq((b.head(), b.remaining()), (11, 2))
}

///|
test "decode_edgebreaker: refuses C, S, R and L with no active corner" {
  assert_true(connectivity((3, 1, 1), 0b0) is None)
  assert_true(connectivity((3, 1, 1), 0b001) is None)
  assert_true(connectivity((3, 1, 1), 0b101) is None)
  assert_true(connectivity((3, 1, 1), 0b011) is None)
}

///|
test "decode_edgebreaker: refuses more vertices than declared and a start face with no face left" {
  assert_true(connectivity((2, 1, 1), 0b111) is None)
  assert_true(connectivity((3, 2, 2), 0b101_111) is None)
  assert_true(connectivity((3, 1, 1), 0b111, start_faces=1) is None)
}

///|
test "decode_edgebreaker: refuses more vertices than the faces have corners and more symbols than faces" {
  assert_true(connectivity((4, 1, 1), 0b111) is None)
  assert_true(connectivity((3, 1, 2), 0b101_111) is None)
}

///|
test "decode_edgebreaker: refuses more split symbols than symbols, more topology splits than faces and streams past the end" {
  let decode = fn(bytes : Array[Int32]) {
    decode_edgebreaker(buffer_of(bytes), TRAVERSAL_STANDARD)
  }
  assert_true(decode([3, 1, 0, 1, 0, 0, 1, 0b111, 0, 1, 0x00]) is Some(_))
  assert_true(decode([3, 1, 0, 1, 2, 0, 1, 0b111, 0, 1, 0x00]) is None)
  assert_true(decode([3, 1, 0, 1, 0, 2, 1, 0b111, 0, 1, 0x00]) is None)
  assert_true(decode([3, 1, 0, 1, 0, 0, 5, 0b111, 0, 1, 0x00]) is None)
  assert_true(decode([3, 1, 0, 1, 0, 0, 1, 0b111, 0, 2, 0x00]) is None)
  assert_true(decode([3, 1, 0, 1, 0, 0, 1, 0b111]) is None)
}

///|
test "Traversal::decode_symbol: a valence context's symbols from its last, invalid past the five symbols and when none is left" {
  let tr = Traversal::new(TRAVERSAL_VALENCE, buffer_of([]))
  assert_eq(tr.decode_symbol(), TOPOLOGY_E)
  tr.active_context = 3
  tr.context_symbols[3] = [3, 5, 1, 0, 2, 4]
  tr.context_counters[3] = 6
  let symbols = []
  for _ in 0..<7 {
    symbols.push(tr.decode_symbol())
  }
  assert_eq(symbols, [
    TOPOLOGY_E,
    TOPOLOGY_L,
    TOPOLOGY_C,
    TOPOLOGY_S,
    TOPOLOGY_INVALID,
    TOPOLOGY_R,
    TOPOLOGY_INVALID,
  ])
}

///|
test "Traversal::new_active_corner: each symbol's valences, the next vertex's (2 to 7) as the context" {
  let tr = Traversal::new(TRAVERSAL_VALENCE, buffer_of([]))
  tr.valences = FixedArray::make(3, 0)
  let ct = CornerTable::new(1)
  for c in 0..<3 {
    ct.c2v[c] = c
  }
  let after = fn(symbol : Int32) {
    tr.last_symbol = symbol
    tr.new_active_corner(ct, 0)
    (tr.valences[0], tr.valences[1], tr.valences[2], tr.active_context)
  }
  assert_eq(after(TOPOLOGY_INVALID), (0, 0, 0, 0))
  assert_eq(after(TOPOLOGY_E), (2, 2, 2, 0))
  assert_eq(after(TOPOLOGY_L), (3, 4, 3, 2))
  assert_eq(after(TOPOLOGY_R), (4, 5, 5, 3))
  assert_eq(after(TOPOLOGY_C), (4, 6, 6, 4))
  assert_eq(after(TOPOLOGY_S), (4, 7, 7, 5))
  assert_eq(after(TOPOLOGY_E), (6, 9, 9, 5))
}
