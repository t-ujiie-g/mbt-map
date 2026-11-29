///|
test "round_away rounds halves away from zero" {
  let got = [0.49, 0.5, 1.5, 2.5, 2.0, -0.49, -0.5, -1.5, -2.5, -2.0, 0.0].map(
    round_away,
  )
  assert_eq(got, [0, 1, 2, 3, 2, 0, -1, -2, -3, -2, 0])
  assert_eq(point64(2.5, -2.5), pt(3, -3))
}

///|
test "get_unit_normal points to the right of the direction of travel" {
  let n = get_unit_normal(pt(0, 0), pt(10, 0))
  assert_eq((n.x, n.y), (0.0, -1.0))
  let n = get_unit_normal(pt(0, 0), pt(0, 10))
  assert_eq((n.x, n.y), (1.0, 0.0))
  let n = get_unit_normal(pt(1, 1), pt(4, 5))
  assert_eq((n.x, n.y), (0.8, -0.6000000000000001))
  let n = get_unit_normal(pt(4, 5), pt(1, 1))
  assert_eq((n.x, n.y), (-0.8, 0.6000000000000001))
  let n = get_unit_normal(pt(3, 3), pt(3, 3))
  assert_eq((n.x, n.y), (0.0, 0.0))
}

///|
test "normalize_vector scales to length one and zeroes vectors under 0.001" {
  let v = normalize_vector({ x: 3.0, y: 4.0, })
  assert_eq((v.x, v.y), (0.6000000000000001, 0.8))
  let v = normalize_vector({ x: 0.0, y: -2.0, })
  assert_eq((v.x, v.y), (0.0, -1.0))
  let v = normalize_vector({ x: 0.002, y: 0.0, })
  assert_eq((v.x, v.y), (1.0, 0.0))
  let v = normalize_vector({ x: 0.0005, y: 0.0005, })
  assert_eq((v.x, v.y), (0.0, 0.0))
}

///|
test "get_perpendic moves a point along a normal, rounding the result" {
  assert_eq(get_perpendic(pt(3, 4), { x: 0.6, y: -0.8, }, 5.0), pt(6, 0))
  assert_eq(get_perpendic(pt(3, 4), { x: 0.5, y: -0.5, }, 3.0), pt(5, 3))
  let d = get_perpendic_d(pt(3, 4), { x: 0.5, y: -0.5, }, 3.0)
  assert_eq((d.x, d.y), (4.5, 2.5))
}

///|
test "get_line_intersect_pt_d clamps to the first segment and keeps fractions" {
  let cross = (
    a : (Double, Double),
    b : (Double, Double),
    c : (Double, Double),
    d : (Double, Double),
  ) => {
    get_line_intersect_pt_d(
      { x: a.0, y: a.1, },
      { x: b.0, y: b.1, },
      { x: c.0, y: c.1, },
      { x: d.0, y: d.1, },
    ).map(p => (p.x, p.y))
  }
  assert_eq(cross((0, 0), (10, 5), (3, -9), (3, 9)), Some((3.0, 1.5)))
  assert_eq(cross((2, 1), (8, 4), (4, 6), (8, 0)), Some((6.0, 3.0)))
  assert_eq(cross((0, 0), (10, 0), (0, 5), (10, 5)), None)
  assert_eq(cross((0, 0), (10, 0), (-5, -5), (-5, 5)), Some((0.0, 0.0)))
  assert_eq(cross((0, 0), (10, 0), (15, -5), (15, 5)), Some((10.0, 0.0)))
}

///|
test "strip_duplicates drops repeats, and the closing point of closed paths" {
  let a = pt(0, 0)
  let b = pt(5, 0)
  let c = pt(5, 5)
  assert_eq(strip_duplicates([a, a, b, b, c, a, a], true), [a, b, c])
  assert_eq(strip_duplicates([a, a, b, b, c, a, a], false), [a, b, c, a])
  assert_eq(strip_duplicates([a, b, a, b], true), [a, b, a, b])
  assert_eq(strip_duplicates([a, a, a], true), [a])
  assert_eq(strip_duplicates([a, b, a], true), [a, b])
  assert_eq(strip_duplicates([], true), [])
}

///|
test "get_lowest_closed_path_info picks the largest y, then the smallest x, and skips flat paths" {
  let sq = (x : Int64, y : Int64) => {
    [pt(x, y), pt(x + 10, y), pt(x + 10, y + 10), pt(x, y + 10)]
  }
  let cw = (x : Int64, y : Int64) => {
    let r = sq(x, y)
    r.rev_in_place()
    r
  }
  assert_eq(get_lowest_closed_path_info([]), (None, false))
  assert_eq(get_lowest_closed_path_info([sq(0, 0)]), (Some(0), false))
  assert_eq(get_lowest_closed_path_info([cw(0, 0)]), (Some(0), true))
  assert_eq(get_lowest_closed_path_info([sq(0, 0), cw(0, 20)]), (Some(1), true))
  assert_eq(get_lowest_closed_path_info([cw(0, 20), sq(0, 0)]), (Some(0), true))
  assert_eq(
    get_lowest_closed_path_info([sq(0, 20), cw(0, 0)]),
    (Some(0), false),
  )
  assert_eq(
    get_lowest_closed_path_info([cw(0, 0), sq(0, 20)]),
    (Some(1), false),
  )
  assert_eq(get_lowest_closed_path_info([sq(20, 0), cw(0, 0)]), (Some(1), true))
  assert_eq(get_lowest_closed_path_info([cw(0, 0), sq(20, 0)]), (Some(0), true))
  let flat = [pt(0, 30), pt(5, 30), pt(10, 30)]
  assert_eq(get_lowest_closed_path_info([flat]), (None, false))
  assert_eq(get_lowest_closed_path_info([flat, cw(0, 0)]), (Some(1), true))
  assert_eq(get_lowest_closed_path_info([sq(0, 0), flat]), (Some(0), false))
  assert_eq(get_lowest_closed_path_info([[], [pt(1, 1)]]), (None, false))
}

///|
test "ellipse walks a circle counter-clockwise from its rightmost point" {
  assert_eq(ellipse(pt(0, 0), 10.0, 4), [
    pt(10, 0),
    pt(0, 10),
    pt(-10, 0),
    pt(0, -10),
  ])
  assert_eq(ellipse(pt(3, -4), 2.0, 4), [
    pt(5, -4),
    pt(3, -2),
    pt(1, -4),
    pt(3, -6),
  ])
  assert_eq(ellipse(pt(0, 0), 10.0, 3), [pt(10, 0), pt(-5, 9), pt(-5, -9)])
  assert_eq(ellipse(pt(0, 0), 100.0, 2).length(), 31)
  assert_eq(ellipse(pt(0, 0), 100.0, 0).length(), 31)
  assert_eq(ellipse(pt(0, 0), 0.0, 8), [])
  assert_eq(ellipse(pt(0, 0), -1.0, 8), [])
}
