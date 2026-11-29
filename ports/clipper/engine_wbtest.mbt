///|
/// The first OutPt of a ring holding `pts` in order.
fn ring(pts : Array[(Int64, Int64)]) -> OutPt {
  let outrec = Clipper64::new().new_outrec()
  let first = OutPt::new(pt(pts[0].0, pts[0].1), outrec)
  let mut last = first
  for p in pts[1:] {
    let op = OutPt::new(pt(p.0, p.1), outrec)
    last.next = Some(op)
    op.prev = Some(last)
    last = op
  }
  last.next = Some(first)
  first.prev = Some(last)
  first
}

///|
/// Point in polygon by exact ray casting, for simple polygons.
fn ray_cast(p : Point64, poly : Array[(Int64, Int64)]) -> PointInPolygonResult {
  let mut inside = false
  for i, a in poly {
    let b = poly[(i + 1) % poly.length()]
    let d = (p.y - a.1) * (b.0 - a.0) - (p.x - a.0) * (b.1 - a.1)
    if d == 0 &&
      p.x >= @cmp.minimum(a.0, b.0) &&
      p.x <= @cmp.maximum(a.0, b.0) &&
      p.y >= @cmp.minimum(a.1, b.1) &&
      p.y <= @cmp.maximum(a.1, b.1) {
      return IsOn
    }
    if (a.1 > p.y) != (b.1 > p.y) && (d > 0) == (b.1 > a.1) {
      inside = !inside
    }
  }
  if inside {
    IsInside
  } else {
    IsOutside
  }
}

///|
test "point_in_polygon and point_in_op_polygon agree with ray casting on every grid point" {
  let shapes : Array[Array[(Int64, Int64)]] = [
    [(0, 0), (10, 0), (10, 10), (0, 10)],
    [(5, 0), (10, 5), (5, 10), (0, 5)],
    [(0, 0), (12, 3), (4, 12)],
    [(0, 0), (5, 0), (10, 0), (10, 10), (5, 10), (0, 10), (0, 5)],
    [(0, 0), (12, 0), (12, 12), (8, 12), (8, 4), (4, 4), (4, 12), (0, 12)],
    [(0, 0), (12, 0), (12, 4), (8, 4), (8, 8), (4, 8), (4, 12), (0, 12)],
    [(0, 6), (3, 0), (6, 6), (9, 0), (12, 6), (6, 12)],
    [(2, 0), (10, 0), (12, 6), (10, 12), (2, 12), (0, 6), (6, 6)],
  ]
  for shape in shapes {
    for turn in 0..<shape.length() {
      let poly = [..shape[turn:], ..shape[:turn]]
      for flip in [false, true] {
        if flip {
          poly.rev_in_place()
        }
        let points = poly.map(p => pt(p.0, p.1))
        let ops = ring(poly)
        for x in -1L..<14L {
          for y in -1L..<14L {
            let expected = ray_cast(pt(x, y), poly)
            assert_eq(point_in_polygon(pt(x, y), points), expected)
            assert_eq(point_in_op_polygon(pt(x, y), ops), expected)
          }
        }
      }
    }
  }
}

///|
test "point_in_op_polygon is outside every ring of fewer than three points or without height" {
  assert_eq(point_in_op_polygon(pt(0, 0), ring([(0, 0)])), IsOutside)
  assert_eq(point_in_op_polygon(pt(5, 0), ring([(0, 0), (10, 0)])), IsOutside)
  assert_eq(point_in_op_polygon(pt(5, 5), ring([(0, 0), (10, 10)])), IsOutside)
  assert_eq(
    point_in_op_polygon(pt(5, 0), ring([(0, 0), (10, 0), (20, 0)])),
    IsOutside,
  )
}

///|
test "area_op is the signed area of a ring" {
  assert_eq(area_op(ring([(0, 0), (10, 0), (10, 10), (0, 10)])), 100.0)
  assert_eq(area_op(ring([(0, 10), (10, 10), (10, 0), (0, 0)])), -100.0)
  assert_eq(area_op(ring([(1, 2), (4, 3), (2, 7)])), 7.0)
  assert_eq(area_op(ring([(0, 0), (4, 0), (4, 3), (2, 5), (0, 3)])), 16.0)
}

///|
test "is_very_small_triangle needs three points with any two within a unit" {
  assert_true(is_very_small_triangle(ring([(0, 0), (1, 1), (9, 9)])))
  assert_true(is_very_small_triangle(ring([(0, 0), (9, 9), (1, 1)])))
  assert_true(is_very_small_triangle(ring([(9, 9), (0, 0), (1, 1)])))
  assert_false(is_very_small_triangle(ring([(0, 0), (2, 0), (0, 2)])))
  assert_false(is_very_small_triangle(ring([(0, 0), (1, 0), (1, 1), (0, 1)])))
}

///|
test "is_valid_closed_path needs three points that are not a very small triangle" {
  assert_false(is_valid_closed_path(None))
  assert_false(is_valid_closed_path(Some(ring([(0, 0)]))))
  assert_false(is_valid_closed_path(Some(ring([(0, 0), (9, 9)]))))
  assert_false(is_valid_closed_path(Some(ring([(0, 0), (1, 1), (9, 9)]))))
  assert_true(is_valid_closed_path(Some(ring([(0, 0), (9, 0), (0, 9)]))))
  assert_true(
    is_valid_closed_path(Some(ring([(0, 0), (1, 0), (1, 1), (0, 1)]))),
  )
}

///|
test "build_path64 walks a ring from its second point, or backwards from its first" {
  let run = (pts : Array[(Int64, Int64)], reverse : Bool, is_open : Bool) => {
    let out = [pt(-1, -1)]
    if build_path64(Some(ring(pts)), reverse, is_open, out) {
      Some(out.map(p => (p.x, p.y)))
    } else {
      None
    }
  }
  let s : Array[(Int64, Int64)] = [(0, 0), (9, 0), (9, 9), (0, 9)]
  assert_eq(run(s, false, false), Some([(9, 0), (9, 9), (0, 9), (0, 0)]))
  assert_eq(run(s, true, false), Some([(0, 0), (0, 9), (9, 9), (9, 0)]))
  assert_eq(
    run([(0, 0), (9, 0), (9, 0), (9, 9)], false, false),
    Some([(9, 0), (9, 9), (0, 0)]),
  )
  assert_eq(
    run([(0, 0), (9, 0), (9, 0), (9, 9)], true, false),
    Some([(0, 0), (9, 9), (9, 0)]),
  )
  assert_eq(run([(0, 0)], false, false), None)
  assert_eq(run([(0, 0)], false, true), None)
  assert_eq(run([(0, 0), (9, 0)], false, false), None)
  assert_eq(run([(0, 0), (9, 0)], true, false), None)
  assert_eq(run([(0, 0), (9, 0)], false, true), Some([(9, 0), (0, 0)]))
  assert_eq(run([(0, 0), (9, 0)], true, true), Some([(0, 0), (9, 0)]))
  assert_eq(run([(0, 0), (1, 0), (0, 9)], false, false), None)
  assert_eq(
    run([(0, 0), (1, 0), (0, 9)], false, true),
    Some([(1, 0), (0, 9), (0, 0)]),
  )
  assert_eq(
    run([(0, 0), (2, 0), (0, 9)], false, false),
    Some([(2, 0), (0, 9), (0, 0)]),
  )
  assert_false(build_path64(None, false, false, []))
}

///|
test "get_clean_path drops points inside horizontal and vertical runs only" {
  let clean = (pts : Array[(Int64, Int64)]) => {
    get_clean_path(ring(pts)).map(p => (p.x, p.y))
  }
  assert_eq(clean([(0, 0), (5, 0), (9, 0), (9, 9), (0, 9)]), [
    (0, 0),
    (9, 0),
    (9, 9),
    (0, 9),
  ])
  assert_eq(clean([(5, 0), (9, 0), (9, 9), (0, 9), (0, 0)]), [
    (9, 0),
    (9, 9),
    (0, 9),
    (0, 0),
  ])
  assert_eq(clean([(0, 0), (9, 0), (9, 4), (9, 9), (0, 9), (0, 4)]), [
    (0, 0),
    (9, 0),
    (9, 9),
    (0, 9),
  ])
  assert_eq(clean([(0, 0), (4, 4), (9, 9), (0, 9)]), [
    (0, 0),
    (4, 4),
    (9, 9),
    (0, 9),
  ])
}

///|
test "path2_contains_path1_op for rings inside, outside and sharing an edge" {
  let outer : Array[(Int64, Int64)] = [(0, 0), (10, 0), (10, 10), (0, 10)]
  let inside = (pts : Array[(Int64, Int64)]) => {
    path2_contains_path1_op(ring(pts), ring(outer))
  }
  assert_true(inside([(2, 2), (8, 2), (5, 8)]))
  assert_false(inside([(12, 2), (18, 2), (15, 8)]))
  assert_true(inside([(2, 0), (8, 0), (5, 8)]))
  assert_false(inside([(2, 0), (8, 0), (5, -8)]))
  assert_false(inside([(0, 0), (10, 0), (10, -5), (0, -5)]))
  assert_false(
    path2_contains_path1_op(ring(outer), ring([(2, 2), (8, 2), (5, 8)])),
  )
}

///|
test "OutPt rings: duplicate_op inserts on either side, dispose_out_pt unlinks" {
  let points = (op : OutPt) => {
    let out = []
    let mut o = op
    while true {
      out.push((o.pt.x, o.pt.y))
      assert_true(physical_equal(o.n().p(), o))
      o = o.n()
      if physical_equal(o, op) {
        break
      }
    }
    out
  }
  let a = ring([(0, 0), (9, 0), (9, 9)])
  let after = duplicate_op(a, true)
  assert_true(physical_equal(a.n(), after))
  assert_eq(points(a), [(0, 0), (0, 0), (9, 0), (9, 9)])
  let before = duplicate_op(a, false)
  assert_true(physical_equal(a.p(), before))
  assert_eq(points(a), [(0, 0), (0, 0), (9, 0), (9, 9), (0, 0)])
  assert_true(physical_equal(dispose_out_pt(a.n().n()), a.n().n()))
  assert_eq(points(a), [(0, 0), (0, 0), (9, 9), (0, 0)])
}
