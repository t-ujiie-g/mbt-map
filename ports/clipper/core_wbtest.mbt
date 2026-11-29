///|
fn pt(x : Int64, y : Int64) -> Point64 {
  { x, y, }
}

///|
test "nearbyint rounds ties to even" {
  let got = [0.4, 0.5, 0.6, 1.5, 2.5, 3.0, -0.4, -0.5, -0.6, -1.5, -2.5].map(
    nearbyint,
  )
  assert_eq(got, [0, 0, 1, 2, 2, 3, 0, 0, -1, -2, -2])
}

///|
test "multiply_u64 gives both halves of the 128-bit product" {
  assert_eq(multiply_u64(3, 5), (15, 0))
  assert_eq(multiply_u64(0x100000000, 0x100000000), (0, 1))
  assert_eq(multiply_u64(0xFFFFFFFF, 0xFFFFFFFF), (0xFFFFFFFE00000001, 0))
  assert_eq(
    multiply_u64(0x100000001, 0xFFFFFFFFFFFFFFFF),
    (0xFFFFFFFEFFFFFFFF, 0x100000000),
  )
  assert_eq(
    multiply_u64(0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF),
    (1, 0xFFFFFFFFFFFFFFFE),
  )
  assert_eq(
    multiply_u64(0x123456789ABCDEF0, 0x0FEDCBA987654321),
    (0x2236D88FE5618CF0, 0x0121FA00AD77D742),
  )
}

///|
test "products_are_equal compares magnitudes beyond 64 bits and signs" {
  assert_true(products_are_equal(2, 3, 3, 2))
  assert_true(products_are_equal(2, 3, -3, -2))
  assert_true(products_are_equal(-2, 3, 3, -2))
  assert_false(products_are_equal(2, 3, -3, 2))
  assert_false(products_are_equal(2, 3, 2, 4))
  assert_true(products_are_equal(0, 5, -7, 0))
  assert_false(products_are_equal(0, 5, 1, 1))
  let k = 1L << 40
  assert_true(products_are_equal(k, k, k * 2, k / 2))
  assert_false(products_are_equal(k, k, k * 2 + 1, k / 2))
  assert_false(products_are_equal(k, k, k, k + 1))
  assert_false(products_are_equal(k, k, k * 2, k))
  assert_true(is_collinear(pt(0, 0), pt(k, k), pt(3 * k, 3 * k)))
  assert_false(is_collinear(pt(0, 0), pt(k, k), pt(3 * k, 3 * k + 1)))
  assert_true(is_collinear(pt(0, 0), pt(2, 1), pt(-4, -2)))
}

///|
test "cross_product_sign is exact for either turn, small and large" {
  assert_eq(cross_product_sign(pt(0, 0), pt(1, 0), pt(1, 1)), 1)
  assert_eq(cross_product_sign(pt(0, 0), pt(1, 1), pt(2, 0)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(1, 1), pt(2, 2)), 0)
  assert_eq(cross_product_sign(pt(0, 0), pt(2, 1), pt(3, 3)), 1)
  assert_eq(cross_product_sign(pt(0, 0), pt(1, 2), pt(3, 3)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(2, 1), pt(1, -1)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(1, 2), pt(-1, 1)), 1)
  assert_eq(cross_product_sign(pt(0, 0), pt(0, 1), pt(1, 1)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(0, 1), pt(-1, 1)), 1)
  let k = 1L << 40
  assert_eq(cross_product_sign(pt(0, 0), pt(2 * k, k), pt(3 * k, 3 * k)), 1)
  assert_eq(cross_product_sign(pt(0, 0), pt(k, 2 * k), pt(3 * k, 3 * k)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(k, k), pt(2 * k, 2 * k + 1)), 1)
  assert_eq(cross_product_sign(pt(0, 0), pt(k, k), pt(2 * k + 1, 2 * k)), -1)
  assert_eq(cross_product_sign(pt(0, 0), pt(k, k), pt(2 * k, 2 * k)), 0)
  assert_eq(cross_product_sign(pt(0, 0), pt(k, -k), pt(2 * k, -2 * k - 1)), -1)
}

///|
test "dot_product, perpendic_dist_from_line_sqrd and area_triangle on small triangles" {
  assert_eq(dot_product(pt(0, 0), pt(1, 0), pt(1, 1)), 0.0)
  assert_eq(dot_product(pt(0, 0), pt(2, 3), pt(5, 7)), 18.0)
  assert_eq(dot_product(pt(1, 1), pt(3, 4), pt(1, 1)), -13.0)
  assert_eq(perpendic_dist_from_line_sqrd(pt(0, 5), pt(0, 0), pt(10, 0)), 25.0)
  assert_eq(perpendic_dist_from_line_sqrd(pt(4, -3), pt(0, 0), pt(3, 4)), 25.0)
  assert_eq(perpendic_dist_from_line_sqrd(pt(5, 6), pt(1, 1), pt(4, 5)), 0.04)
  assert_eq(perpendic_dist_from_line_sqrd(pt(4, 3), pt(1, 1), pt(1, 1)), 0.0)
  assert_eq(perpendic_dist_from_line_sqrd(pt(4, 3), pt(1, 1), pt(1, 9)), 9.0)
  assert_eq(area_triangle(pt(0, 0), pt(10, 0), pt(0, 10)), 100.0)
  assert_eq(area_triangle(pt(0, 0), pt(0, 10), pt(10, 0)), -100.0)
  assert_eq(area_triangle(pt(1, 2), pt(4, 3), pt(2, 7)), 14.0)
}

///|
test "area of odd and even point counts, and of fewer than three points" {
  let p = [pt(0, 0), pt(4, 0), pt(4, 3), pt(2, 5), pt(0, 3)]
  assert_eq(area(p), 16.0)
  assert_eq(area(p[:4]), 13.0)
  assert_eq(area(p[:3]), 6.0)
  assert_eq(area(p[:2]), 0.0)
  assert_eq(area(p[:0]), 0.0)
  assert_eq(area([pt(1, 2), pt(4, 3), pt(2, 7)]), 7.0)
  assert_eq(area([pt(2, 7), pt(4, 3), pt(1, 2)]), -7.0)
}

///|
test "get_line_intersect_pt clamps to the first segment and truncates" {
  let o = pt(0, 0)
  assert_eq(
    get_line_intersect_pt(o, pt(10, 10), pt(0, 10), pt(10, 0)),
    Some(pt(5, 5)),
  )
  assert_eq(get_line_intersect_pt(o, pt(10, 0), pt(0, 5), pt(10, 5)), None)
  assert_eq(get_line_intersect_pt(o, pt(10, 0), pt(3, 0), pt(7, 0)), None)
  assert_eq(get_line_intersect_pt(o, pt(10, 0), pt(-5, -5), pt(-5, 5)), Some(o))
  assert_eq(
    get_line_intersect_pt(o, pt(10, 0), pt(15, -5), pt(15, 5)),
    Some(pt(10, 0)),
  )
  assert_eq(
    get_line_intersect_pt(o, pt(10, 5), pt(3, -9), pt(3, 9)),
    Some(pt(3, 1)),
  )
  assert_eq(
    get_line_intersect_pt(o, pt(10, -5), pt(3, 9), pt(3, -9)),
    Some(pt(3, -1)),
  )
  assert_eq(
    get_line_intersect_pt(pt(2, 1), pt(8, 4), pt(4, 6), pt(8, 0)),
    Some(pt(6, 3)),
  )
}

///|
test "segments_intersect: crossings, touching ends only when inclusive, misses, in every direction" {
  let o = pt(0, 0)
  let e = pt(10, 0)
  let cases : Array[(Point64, Point64, Point64, Point64, Bool, Bool)] = [
    (o, pt(10, 10), pt(0, 10), pt(10, 0), true, true),
    (o, e, pt(5, -5), pt(5, 5), true, true),
    (o, e, pt(5, 0), pt(5, 10), false, true),
    (o, e, pt(5, -10), pt(5, 0), false, true),
    (o, e, pt(0, -5), pt(0, 5), false, true),
    (o, e, pt(10, -5), pt(10, 5), false, true),
    (o, e, pt(10, 0), pt(10, 5), false, true),
    (o, e, pt(5, 1), pt(5, 10), false, false),
    (o, e, pt(5, -10), pt(5, -1), false, false),
    (o, e, pt(15, -5), pt(15, 5), false, false),
    (o, e, pt(-5, -5), pt(-5, 5), false, false),
    (o, e, pt(11, -5), pt(11, 5), false, false),
    (o, e, pt(-1, -5), pt(-1, 5), false, false),
    (o, e, pt(0, 5), pt(10, 5), false, false),
    (o, e, pt(5, 0), pt(15, 0), false, false),
    (o, pt(10, 10), pt(12, 0), pt(20, 21), false, false),
  ]
  for c in cases {
    let (a, b, p, q, strict, inclusive) = c
    for s in [(a, b, p, q), (b, a, p, q), (a, b, q, p), (b, a, q, p)] {
      assert_eq(segments_intersect(s.0, s.1, s.2, s.3), strict)
      assert_eq(
        segments_intersect(s.0, s.1, s.2, s.3, inclusive=true),
        inclusive,
      )
      assert_eq(segments_intersect(s.2, s.3, s.0, s.1), strict)
      assert_eq(
        segments_intersect(s.2, s.3, s.0, s.1, inclusive=true),
        inclusive,
      )
    }
  }
}

///|
test "get_closest_point_on_segment projects, clamps to the ends and rounds ties to even" {
  let o = pt(0, 0)
  assert_eq(get_closest_point_on_segment(pt(5, 5), o, pt(10, 0)), pt(5, 0))
  assert_eq(get_closest_point_on_segment(pt(-5, 5), o, pt(10, 0)), o)
  assert_eq(get_closest_point_on_segment(pt(15, 5), o, pt(10, 0)), pt(10, 0))
  assert_eq(
    get_closest_point_on_segment(pt(9, 9), pt(3, 4), pt(3, 4)),
    pt(3, 4),
  )
  assert_eq(get_closest_point_on_segment(pt(0, 5), o, pt(10, 10)), pt(2, 2))
  assert_eq(get_closest_point_on_segment(pt(0, 7), o, pt(10, 10)), pt(4, 4))
  assert_eq(
    get_closest_point_on_segment(pt(4, 9), pt(1, 2), pt(1, 12)),
    pt(1, 9),
  )
  assert_eq(
    get_closest_point_on_segment(pt(8, 3), pt(2, 5), pt(12, 5)),
    pt(8, 5),
  )
}

///|
test "point_in_polygon on edges, vertices, a concave polygon and degenerate input" {
  let s = [pt(0, 0), pt(10, 0), pt(10, 10), pt(0, 10)]
  let on : Array[(Int64, Int64)] = [
    (0, 0),
    (10, 10),
    (5, 0),
    (5, 10),
    (0, 5),
    (10, 5),
    (0, 10),
    (10, 0),
  ]
  for p in on {
    assert_eq(point_in_polygon(pt(p.0, p.1), s), IsOn)
  }
  let outside : Array[(Int64, Int64)] = [
    (-1, 5),
    (11, 5),
    (5, -1),
    (5, 11),
    (-1, 0),
    (11, 0),
    (-1, 10),
    (11, 10),
    (-1, -1),
    (11, 11),
  ]
  for p in outside {
    assert_eq(point_in_polygon(pt(p.0, p.1), s), IsOutside)
  }
  for start in 0..<4 {
    let r = [..s[start:], ..s[:start]]
    let cw = r.copy()
    cw.rev_in_place()
    for poly in [r, cw] {
      assert_eq(point_in_polygon(pt(5, 5), poly), IsInside)
      assert_eq(point_in_polygon(pt(1, 9), poly), IsInside)
      assert_eq(point_in_polygon(pt(10, 5), poly), IsOn)
      assert_eq(point_in_polygon(pt(5, 10), poly), IsOn)
      assert_eq(point_in_polygon(pt(0, 0), poly), IsOn)
      assert_eq(point_in_polygon(pt(11, 5), poly), IsOutside)
      assert_eq(point_in_polygon(pt(-1, 5), poly), IsOutside)
      assert_eq(point_in_polygon(pt(5, 11), poly), IsOutside)
    }
  }
  let diamond = [pt(5, 0), pt(10, 5), pt(5, 10), pt(0, 5)]
  assert_eq(point_in_polygon(pt(5, 5), diamond), IsInside)
  assert_eq(point_in_polygon(pt(2, 2), diamond), IsOutside)
  assert_eq(point_in_polygon(pt(8, 8), diamond), IsOutside)
  assert_eq(point_in_polygon(pt(2, 3), diamond), IsOn)
  assert_eq(point_in_polygon(pt(8, 7), diamond), IsOn)
  assert_eq(point_in_polygon(pt(3, 3), diamond), IsInside)
  assert_eq(point_in_polygon(pt(7, 7), diamond), IsInside)
  assert_eq(point_in_polygon(pt(0, 5), diamond), IsOn)
  assert_eq(point_in_polygon(pt(-1, 5), diamond), IsOutside)
  assert_eq(point_in_polygon(pt(11, 5), diamond), IsOutside)
  let u = [
    pt(0, 0),
    pt(30, 0),
    pt(30, 30),
    pt(20, 30),
    pt(20, 10),
    pt(10, 10),
    pt(10, 30),
    pt(0, 30),
  ]
  assert_eq(point_in_polygon(pt(5, 20), u), IsInside)
  assert_eq(point_in_polygon(pt(15, 20), u), IsOutside)
  assert_eq(point_in_polygon(pt(25, 20), u), IsInside)
  assert_eq(point_in_polygon(pt(15, 5), u), IsInside)
  assert_eq(point_in_polygon(pt(15, 10), u), IsOn)
  assert_eq(point_in_polygon(pt(5, 10), u), IsInside)
  assert_eq(point_in_polygon(pt(25, 10), u), IsInside)
  assert_eq(point_in_polygon(pt(15, 30), u), IsOutside)
  assert_eq(point_in_polygon(pt(35, 10), u), IsOutside)
  assert_eq(point_in_polygon(pt(-5, 30), u), IsOutside)
  assert_eq(point_in_polygon(pt(5, 5), s[:2]), IsOutside)
  assert_eq(point_in_polygon(pt(5, 0), s[:2]), IsOutside)
  assert_eq(
    point_in_polygon(pt(5, 0), [pt(0, 0), pt(10, 0), pt(20, 0)]),
    IsOutside,
  )
}

///|
test "stable_sort orders by the key and keeps equal keys in input order" {
  let sorted = (keys : Array[Int32]) => {
    let items = keys.mapi((i, k) => (k, i))
    stable_sort(items, (a, b) => a.0 < b.0)
    items
  }
  assert_eq(sorted([]), [])
  assert_eq(sorted([7]), [(7, 0)])
  assert_eq(sorted([2, 1]), [(1, 1), (2, 0)])
  assert_eq(sorted([1, 1]), [(1, 0), (1, 1)])
  assert_eq(sorted([3, 2, 1]), [(1, 2), (2, 1), (3, 0)])
  assert_eq(sorted([3, 1, 3, 2, 1, 2, 3, 1, 2]), [
    (1, 1),
    (1, 4),
    (1, 7),
    (2, 3),
    (2, 5),
    (2, 8),
    (3, 0),
    (3, 2),
    (3, 6),
  ])
  assert_eq(sorted([5, 4, 3, 2, 1, 5, 4, 3]), [
    (1, 4),
    (2, 3),
    (3, 2),
    (3, 7),
    (4, 1),
    (4, 6),
    (5, 0),
    (5, 5),
  ])
}

///|
test "path2_contains_path1 for paths inside, outside and touching the boundary" {
  let outer = [pt(0, 0), pt(10, 0), pt(10, 10), pt(0, 10)]
  assert_true(path2_contains_path1([pt(2, 2), pt(8, 2), pt(5, 8)], outer))
  assert_false(path2_contains_path1([pt(12, 2), pt(18, 2), pt(15, 8)], outer))
  assert_false(path2_contains_path1(outer, [pt(2, 2), pt(8, 2), pt(5, 8)]))
  assert_true(path2_contains_path1([pt(2, 0), pt(8, 0), pt(5, 8)], outer))
  assert_false(path2_contains_path1([pt(2, 0), pt(8, 0), pt(5, -8)], outer))
  assert_true(path2_contains_path1([pt(0, 0), pt(10, 0), pt(5, 5)], outer))
  assert_false(
    path2_contains_path1([pt(5, 0), pt(10, 5), pt(5, 10), pt(0, 5)], outer),
  )
  let far = [pt(20, 20), pt(30, 20), pt(30, 30), pt(20, 30)]
  assert_true(path2_contains_path1([pt(22, 20), pt(28, 20), pt(25, 28)], far))
}

///|
test "bounds_of, Rect64::contains_rect and rect_is_empty" {
  let b = bounds_of([pt(3, -2), pt(-4, 7), pt(5, 1)])
  assert_eq((b.left, b.top, b.right, b.bottom), (-4, -2, 5, 7))
  let one = bounds_of([pt(3, 4)])
  assert_eq((one.left, one.top, one.right, one.bottom), (3, 4, 3, 4))
  assert_true(rect_is_empty(one))
  assert_true(rect_is_empty(bounds_of([])))
  assert_false(rect_is_empty(b))
  assert_true(rect_is_empty(bounds_of([pt(0, 0), pt(5, 0)])))
  assert_true(rect_is_empty(bounds_of([pt(0, 0), pt(0, 5)])))
  let r : Rect64 = { left: 0, top: 0, right: 10, bottom: 10, }
  assert_true(r.contains_rect(r))
  assert_true(r.contains_rect({ left: 1, top: 1, right: 9, bottom: 9, }))
  assert_false(r.contains_rect({ left: -1, top: 1, right: 9, bottom: 9, }))
  assert_false(r.contains_rect({ left: 1, top: -1, right: 9, bottom: 9, }))
  assert_false(r.contains_rect({ left: 1, top: 1, right: 11, bottom: 9, }))
  assert_false(r.contains_rect({ left: 1, top: 1, right: 9, bottom: 11, }))
}

///|
test "get_dx is the inverse slope, with horizontals at the ends of the range" {
  assert_eq(get_dx(pt(0, 0), pt(10, 5)), 2.0)
  assert_eq(get_dx(pt(0, 0), pt(-10, 5)), -2.0)
  assert_eq(get_dx(pt(3, 9), pt(3, 1)), 0.0)
  assert_eq(get_dx(pt(0, 0), pt(10, 0)), -@double.max_value)
  assert_eq(get_dx(pt(10, 0), pt(0, 0)), @double.max_value)
  assert_eq(get_dx(pt(4, 4), pt(4, 4)), @double.max_value)
}

///|
test "pts_really_close is within one unit on both axes" {
  assert_true(pts_really_close(pt(5, 5), pt(5, 5)))
  assert_true(pts_really_close(pt(5, 5), pt(6, 4)))
  assert_true(pts_really_close(pt(5, 5), pt(4, 6)))
  assert_false(pts_really_close(pt(5, 5), pt(7, 5)))
  assert_false(pts_really_close(pt(5, 5), pt(5, 3)))
  assert_false(pts_really_close(pt(5, 5), pt(3, 5)))
  assert_false(pts_really_close(pt(5, 5), pt(5, 7)))
}

///|
test "the scanline heap pops each y once, largest first" {
  let c = Clipper64::new()
  assert_eq(c.pop_scanline(), None)
  for y in [5L, 3, 9, 9, 1, 7, 3, 8, 2, 9] {
    c.insert_scanline(y)
  }
  let got = []
  while c.pop_scanline() is Some(y) {
    got.push(y)
  }
  assert_eq(got, [9, 8, 7, 5, 3, 2, 1])
}
