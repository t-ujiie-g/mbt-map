///|
/// Each path's point count and area, and (min x, min y, max x, max y) overall.
fn summary(
  paths : Array[Array[@clipper.Point64]],
) -> (Array[Int32], Array[Double], (Int64, Int64, Int64, Int64)) {
  let mut b = (
    @int64.MAX_VALUE,
    @int64.MAX_VALUE,
    @int64.MIN_VALUE,
    @int64.MIN_VALUE,
  )
  for p in paths {
    for pt in p {
      b = (
        @cmp.minimum(b.0, pt.x),
        @cmp.minimum(b.1, pt.y),
        @cmp.maximum(b.2, pt.x),
        @cmp.maximum(b.3, pt.y),
      )
    }
  }
  (paths.map(p => p.length()), areas(paths), b)
}

///|
test "each join type on a square's corners" {
  let s = [square(0L, 0L, 100L)]
  assert_eq(@clipper.inflate_paths(s, 10.0, Miter, Polygon), [
    path([(110, 110), (-10, 110), (-10, -10), (110, -10)]),
  ])
  assert_eq(@clipper.inflate_paths(s, 10.0, Square, Polygon), [
    path([
      (110, -4),
      (110, 104),
      (104, 110),
      (-4, 110),
      (-10, 104),
      (-10, -4),
      (-4, -10),
      (104, -10),
    ]),
  ])
  assert_eq(
    summary(@clipper.inflate_paths(s, 10.0, Bevel, Polygon)),
    ([8], [14200.0], (-10, -10, 110, 110)),
  )
  assert_eq(
    summary(@clipper.inflate_paths(s, 10.0, Round, Polygon)),
    ([24], [14308.0], (-10, -10, 110, 110)),
  )
  for join in [@clipper.JoinType::Miter, Square, Bevel, Round] {
    assert_eq(@clipper.inflate_paths(s, -10.0, join, Polygon), [
      path([(90, 10), (90, 90), (10, 90), (10, 10)]),
    ])
  }
}

///|
test "a delta under a half only merges the paths" {
  let s = [square(0L, 0L, 10L)]
  let same = [path([(10, 10), (0, 10), (0, 0), (10, 0)])]
  assert_eq(@clipper.inflate_paths(s, 0.4, Miter, Polygon), same)
  assert_eq(@clipper.inflate_paths(s, 0.49, Miter, Polygon), same)
  assert_eq(@clipper.inflate_paths(s, -0.4, Miter, Polygon), same)
  assert_eq(@clipper.inflate_paths(s, 0.5, Miter, Polygon), [
    path([(11, 11), (-1, 11), (-1, -1), (11, -1)]),
  ])
  assert_eq(@clipper.inflate_paths(s, -0.5, Miter, Polygon), [
    path([(10, 10), (1, 10), (1, 1), (10, 1)]),
  ])
  assert_eq(
    areas(
      @clipper.inflate_paths(
        [square(0L, 0L, 10L), square(5L, 5L, 10L)],
        0.4,
        Miter,
        Polygon,
      ),
    ),
    [175.0],
  )
}

///|
test "shrinking a square by half its width or more leaves nothing" {
  let s = [square(0L, 0L, 10L)]
  assert_eq(@clipper.inflate_paths(s, -4.0, Miter, Polygon), [
    path([(6, 4), (6, 6), (4, 6), (4, 4)]),
  ])
  assert_eq(@clipper.inflate_paths(s, -4.9, Miter, Polygon), [])
  assert_eq(@clipper.inflate_paths(s, -5.0, Miter, Polygon), [])
  assert_eq(@clipper.inflate_paths(s, -6.0, Miter, Polygon), [])
}

///|
test "clockwise polygons grow outwards and stay clockwise" {
  let s = [reversed(square(0L, 0L, 10L))]
  assert_eq(@clipper.inflate_paths(s, 1.0, Miter, Polygon), [
    path([(-1, -1), (-1, 11), (11, 11), (11, -1)]),
  ])
  assert_eq(@clipper.inflate_paths(s, -1.0, Miter, Polygon), [
    path([(9, 1), (1, 1), (1, 9), (9, 9)]),
  ])
}

///|
test "a hole shrinks as its outer polygon grows, and closes" {
  let s = [square(0L, 0L, 20L), reversed(square(5L, 5L, 10L))]
  assert_eq(@clipper.inflate_paths(s, 1.0, Miter, Polygon), [
    path([(21, 21), (-1, 21), (-1, -1), (21, -1)]),
    path([(6, 6), (6, 14), (14, 14), (14, 6)]),
  ])
  assert_eq(@clipper.inflate_paths(s, -1.0, Miter, Polygon), [
    path([(19, 1), (19, 19), (1, 19), (1, 1)]),
    path([(4, 16), (16, 16), (16, 4), (4, 4)]),
  ])
  assert_eq(@clipper.inflate_paths(s, 5.0, Miter, Polygon), [
    path([(25, 25), (-5, 25), (-5, -5), (25, -5)]),
  ])
}

///|
test "the path with the lowest point sets which way a group grows" {
  let grow = (paths : Array[Array[@clipper.Point64]]) => {
    areas(@clipper.inflate_paths(paths, 1.0, Miter, Polygon))
  }
  let up = square(0L, 0L, 10L)
  assert_eq(grow([reversed(square(0L, 20L, 10L)), up]), [
    -144.0, -1.0, -1.0, -1.0, -1.0,
  ])
  assert_eq(grow([square(0L, 20L, 10L), reversed(up)]), [
    144.0, 1.0, 1.0, 1.0, 1.0,
  ])
  assert_eq(grow([square(20L, 0L, 10L), reversed(up)]), [
    -144.0, -1.0, -1.0, -1.0, -1.0,
  ])
  assert_eq(grow([path([(0, 30), (5, 30), (10, 30)]), reversed(up)]), [
    -24.0, -144.0,
  ])
}

///|
test "grown squares that meet are merged" {
  let two = [square(0L, 0L, 10L), square(12L, 0L, 10L)]
  let merged = [path([(23, -1), (23, 11), (-1, 11), (-1, -1)])]
  assert_eq(@clipper.inflate_paths(two, 1.0, Miter, Polygon), merged)
  assert_eq(@clipper.inflate_paths(two, 0.9, Miter, Polygon), merged)
}

///|
test "the miter limit squares off corners sharper than it allows" {
  let grow = (p : Array[(Int64, Int64)], miter_limit : Double) => {
    summary(
      @clipper.inflate_paths([path(p)], 10.0, Miter, Polygon, miter_limit~),
    )
  }
  let s : Array[(Int64, Int64)] = [(0, 0), (100, 0), (100, 100), (0, 100)]
  let squared = ([8], [14328.0], (-10L, -10L, 110L, 110L))
  let mitered = ([4], [14400.0], (-10L, -10L, 110L, 110L))
  assert_eq(grow(s, 0.5), squared)
  assert_eq(grow(s, 1.0), squared)
  assert_eq(grow(s, 1.4), squared)
  assert_eq(grow(s, 1.5), mitered)
  assert_eq(grow(s, 2.0), mitered)
  let t : Array[(Int64, Int64)] = [(0, 0), (100, 0), (0, 100)]
  assert_eq(grow(t, 1.0), ([6], [8756.0], (-10, -10, 112, 112)))
  assert_eq(grow(t, 2.0), ([5], [8774.0], (-10, -10, 112, 112)))
  assert_eq(grow(t, 2.5), ([5], [8774.0], (-10, -10, 112, 112)))
  assert_eq(grow(t, 2.7), ([3], [8978.0], (-10, -10, 124, 124)))
  assert_eq(
    @clipper.inflate_paths([path(t)], 10.0, Miter, Polygon, miter_limit=2.0),
    [path([(112, 2), (2, 112), (-10, 107), (-10, -10), (107, -10)])],
  )
}

///|
test "the arc tolerance sets how many points round a corner" {
  let round = (delta : Double, arc_tolerance : Double) => {
    summary(
      @clipper.inflate_paths(
        [square(0L, 0L, 100L)],
        delta,
        Round,
        Polygon,
        arc_tolerance~,
      ),
    )
  }
  let b = (-10L, -10L, 110L, 110L)
  assert_eq(round(10.0, 0.0), ([24], [14308.0], b))
  assert_eq(round(10.0, 1.0e-13), ([24], [14308.0], b))
  assert_eq(round(10.0, 0.01), ([24], [14308.0], b))
  assert_eq(round(10.0, 0.25), ([16], [14304.0], b))
  assert_eq(round(10.0, 1.0), ([12], [14280.0], b))
  assert_eq(round(10.0, 5.0), ([8], [14200.0], b))
  assert_eq(round(10.0, 10.0), ([8], [14200.0], b))
  assert_eq(round(10.0, 100.0), ([8], [14200.0], b))
  assert_eq(round(1.0, 0.0), ([8], [10402.0], (-1, -1, 101, 101)))
  assert_eq(
    @clipper.inflate_paths([square(0L, 0L, 100L)], 2.0, Round, Polygon),
    [
      path([
        (102, -1),
        (102, 100),
        (101, 102),
        (0, 102),
        (-2, 101),
        (-2, 0),
        (-1, -2),
        (100, -2),
      ]),
    ],
  )
}

///|
test "each end type on a single segment" {
  let line = [path([(0, 0), (10, 0)])]
  let butt = [path([(10, 2), (0, 2), (0, -2), (10, -2)])]
  let squared = [path([(12, 2), (-2, 2), (-2, -2), (12, -2)])]
  let rounded = ([8], [52.0], (-2L, -2L, 12L, 2L))
  for join in [@clipper.JoinType::Miter, Square, Bevel, Round] {
    assert_eq(@clipper.inflate_paths(line, 2.0, join, Butt), butt)
    assert_eq(@clipper.inflate_paths(line, 2.0, join, Square), squared)
    assert_eq(summary(@clipper.inflate_paths(line, 2.0, join, Round)), rounded)
  }
  for join in [@clipper.JoinType::Miter, Square, Bevel] {
    assert_eq(@clipper.inflate_paths(line, 2.0, join, Joined), squared)
  }
  assert_eq(summary(@clipper.inflate_paths(line, 2.0, Round, Joined)), rounded)
  assert_eq(@clipper.inflate_paths(line, 2.0, Miter, Polygon), squared)
  assert_eq(@clipper.inflate_paths(line, 2.0, Square, Polygon), squared)
  assert_eq(summary(@clipper.inflate_paths(line, 2.0, Round, Polygon)), rounded)
  assert_eq(@clipper.inflate_paths(line, -2.0, Miter, Butt), butt)
  assert_eq(@clipper.inflate_paths(line, -2.0, Miter, Joined), squared)
}

///|
test "each end type on an elbow" {
  let elbow = [path([(0, 0), (10, 0), (10, 10)])]
  assert_eq(@clipper.inflate_paths(elbow, 2.0, Miter, Butt), [
    path([(12, 10), (8, 10), (8, 2), (0, 2), (0, -2), (12, -2)]),
  ])
  assert_eq(@clipper.inflate_paths(elbow, 2.0, Miter, Square), [
    path([(12, 12), (8, 12), (8, 2), (-2, 2), (-2, -2), (12, -2)]),
  ])
  assert_eq(
    summary(@clipper.inflate_paths(elbow, 2.0, Miter, Round)),
    ([10], [92.0], (-2, -2, 12, 12)),
  )
  let outline = path([(12, 11), (10, 12), (-2, 0), (-1, -2), (12, -2)])
  assert_eq(@clipper.inflate_paths(elbow, 2.0, Miter, Polygon), [outline])
  assert_eq(@clipper.inflate_paths(elbow, 2.0, Miter, Joined), [
    outline,
    path([(4, 2), (8, 6), (8, 2)]),
  ])
  assert_eq(@clipper.inflate_paths(elbow, 2.0, Square, Butt), [
    path([(12, -1), (12, 10), (8, 10), (8, 2), (0, 2), (0, -2), (11, -2)]),
  ])
  assert_eq(
    summary(@clipper.inflate_paths(elbow, 2.0, Round, Butt)),
    ([7], [79.0], (0, -2, 12, 10)),
  )
  assert_eq(
    summary(@clipper.inflate_paths(elbow, 2.0, Bevel, Butt)),
    ([7], [78.0], (0, -2, 12, 10)),
  )
}

///|
test "a closed square offset as a line: both sides when Joined, a gap when Butt" {
  let s = [square(0L, 0L, 10L)]
  assert_eq(@clipper.inflate_paths(s, 1.0, Miter, Joined), [
    path([(11, 11), (-1, 11), (-1, -1), (11, -1)]),
    path([(1, 1), (1, 9), (9, 9), (9, 1)]),
  ])
  assert_eq(@clipper.inflate_paths(s, 1.0, Miter, Butt), [
    path([(11, 11), (0, 11), (0, 9), (9, 9), (9, 1), (0, 1), (0, -1), (11, -1)]),
  ])
}

///|
test "a single point becomes a square, or a circle with round joins" {
  let pt = [path([(3, 4)])]
  let box = [path([(6, 7), (0, 7), (0, 1), (6, 1)])]
  for end in [@clipper.EndType::Polygon, Joined, Butt, Square, Round] {
    assert_eq(@clipper.inflate_paths(pt, 2.5, Miter, end), box)
    assert_eq(@clipper.inflate_paths(pt, 2.5, Square, end), box)
    assert_eq(@clipper.inflate_paths(pt, 2.5, Bevel, end), box)
    assert_eq(
      summary(@clipper.inflate_paths(pt, 2.5, Round, end)),
      ([6], [20.0], (1, 2, 6, 7)),
    )
  }
  assert_eq(@clipper.inflate_paths(pt, 0.9, Miter, Polygon), [])
  assert_eq(@clipper.inflate_paths(pt, 1.0, Miter, Polygon), [
    path([(4, 5), (2, 5), (2, 3), (4, 3)]),
  ])
  let box2 = [path([(5, 6), (1, 6), (1, 2), (5, 2)])]
  assert_eq(@clipper.inflate_paths(pt, -2.0, Miter, Polygon), box2)
  assert_eq(@clipper.inflate_paths(pt, -2.0, Miter, Butt), box2)
  assert_eq(@clipper.inflate_paths(pt, 1.0, Round, Polygon), [
    path([(4, 4), (3, 5), (2, 4), (3, 3)]),
  ])
  assert_eq(@clipper.inflate_paths(pt, 4.0, Round, Polygon), [
    path([
      (7, 2),
      (7, 6),
      (3, 8),
      (2, 8),
      (0, 7),
      (-1, 5),
      (-1, 3),
      (0, 1),
      (2, 0),
      (3, 0),
    ]),
  ])
  let circle = ([50], [31332.0], (-97L, -96L, 103L, 104L))
  assert_eq(summary(@clipper.inflate_paths(pt, 100.0, Round, Polygon)), circle)
  assert_eq(summary(@clipper.inflate_paths(pt, 100.0, Round, Round)), circle)
  assert_eq(
    summary(@clipper.inflate_paths(pt, 100.0, Square, Round)),
    ([4], [40000.0], (-97, -96, 103, 104)),
  )
}

///|
test "offsetting drops duplicate points and treats flat polygons as lines" {
  let grow = (p : Array[(Int64, Int64)], end : @clipper.EndType) => {
    @clipper.inflate_paths([path(p)], 2.0, Miter, end)
  }
  assert_eq(grow([(3, 4), (3, 4), (3, 4)], Polygon), [
    path([(5, 6), (1, 6), (1, 2), (5, 2)]),
  ])
  assert_eq(grow([(0, 0), (10, 0), (10, 10), (0, 10), (0, 0)], Polygon), [
    path([(12, 12), (-2, 12), (-2, -2), (12, -2)]),
  ])
  assert_eq(grow([(0, 0), (10, 0), (10, 0)], Butt), [
    path([(10, 2), (0, 2), (0, -2), (10, -2)]),
  ])
  assert_eq(grow([(0, 0), (5, 0), (10, 0)], Polygon), [
    path([(12, 2), (-2, 2), (-2, -2), (12, -2)]),
  ])
  assert_eq(grow([], Polygon), [])
  assert_eq(@clipper.inflate_paths([], 2.0, Miter, Polygon), [])
}

///|
test "concave corners move in with the edges; collinear points vanish" {
  let l = [path([(0, 0), (20, 0), (20, 10), (10, 10), (10, 20), (0, 20)])]
  assert_eq(@clipper.inflate_paths(l, 1.0, Miter, Polygon), [
    path([(21, 11), (11, 11), (11, 21), (-1, 21), (-1, -1), (21, -1)]),
  ])
  assert_eq(@clipper.inflate_paths(l, -1.0, Miter, Polygon), [
    path([(19, 1), (19, 9), (9, 9), (9, 19), (1, 19), (1, 1)]),
  ])
  assert_eq(
    summary(@clipper.inflate_paths(l, 2.0, Square, Polygon)),
    ([11], [473.5], (-2, -2, 22, 22)),
  )
  let mid = [path([(0, 0), (5, 0), (10, 0), (10, 10), (0, 10)])]
  assert_eq(@clipper.inflate_paths(mid, 1.0, Miter, Polygon), [
    path([(11, 11), (-1, 11), (-1, -1), (11, -1)]),
  ])
  assert_eq(@clipper.inflate_paths(mid, 1.0, Round, Polygon), [
    path([
      (11, 0),
      (11, 10),
      (10, 11),
      (0, 11),
      (-1, 10),
      (-1, 0),
      (0, -1),
      (10, -1),
    ]),
  ])
}

///|
test "ClipperOffset keeps collinear points or reverses its output when asked" {
  let mid = [path([(0, 0), (5, 0), (10, 0), (10, 10), (0, 10)])]
  let run = (preserve_collinear : Bool, reverse_solution : Bool) => {
    let o = @clipper.ClipperOffset::new(preserve_collinear~, reverse_solution~)
    o.add_paths(mid, Miter, Polygon)
    o.execute(1.0)
  }
  assert_eq(summary(run(false, false)).0, [4])
  assert_eq(summary(run(true, false)), ([5], [144.0], (-1, -1, 11, 11)))
  assert_eq(run(false, true), [path([(11, -1), (-1, -1), (-1, 11), (11, 11)])])
  let o = @clipper.ClipperOffset::new(reverse_solution=true)
  o.add_paths([reversed(mid[0])], Miter, Polygon)
  assert_eq(areas(o.execute(1.0)), [144.0])
}

///|
test "caps and joins on slanted edges; a nearly straight corner gets one point" {
  let line = [path([(0, 0), (30, 40)])]
  assert_eq(@clipper.inflate_paths(line, 5.0, Miter, Butt), [
    path([(34, 37), (26, 43), (-4, 3), (4, -3)]),
  ])
  assert_eq(@clipper.inflate_paths(line, 5.0, Miter, Square), [
    path([(37, 41), (29, 47), (-7, -1), (1, -7)]),
  ])
  let cut = [path([(0, 0), (40, 0), (70, 30), (70, 70), (0, 70)])]
  assert_eq(@clipper.inflate_paths(cut, 10.0, Miter, Polygon), [
    path([(80, 26), (80, 80), (-10, 80), (-10, -10), (44, -10)]),
  ])
  assert_eq(@clipper.inflate_paths(cut, 10.0, Square, Polygon), [
    path([
      (46, -8),
      (78, 24),
      (80, 28),
      (80, 74),
      (74, 80),
      (-4, 80),
      (-10, 74),
      (-10, -4),
      (-4, -10),
      (42, -10),
    ]),
  ])
  let bent = [path([(0, 0), (100, 0), (200, 1), (200, 100), (0, 100)])]
  assert_eq(@clipper.inflate_paths(bent, 10.0, Square, Polygon), [
    path([
      (204, -9),
      (210, -3),
      (210, 104),
      (204, 110),
      (-4, 110),
      (-10, 104),
      (-10, -4),
      (-4, -10),
      (100, -10),
    ]),
  ])
  assert_eq(
    summary(@clipper.inflate_paths(bent, 10.0, Round, Polygon)),
    ([26], [26248.0], (-10, -10, 210, 110)),
  )
  let wide = [path([(0, 0), (1000, 0), (2000, 40), (2000, 3000), (0, 3000)])]
  assert_eq(@clipper.inflate_paths(wide, 500.0, Square, Polygon), [
    path([
      (2221, -452),
      (2500, -161),
      (2500, 3207),
      (2207, 3500),
      (-207, 3500),
      (-500, 3207),
      (-500, -207),
      (-207, -500),
      (1010, -500),
    ]),
  ])
  assert_eq(summary(@clipper.inflate_paths(wide, 500.0, Bevel, Polygon)).0, [9])
}

///|
fn round(
  p : Array[@clipper.Point64],
  delta : Double,
  end : @clipper.EndType,
  arc_tolerance~ : Double = 0.0,
) -> (Array[Int32], Array[Double], (Int64, Int64, Int64, Int64)) {
  summary(@clipper.inflate_paths([p], delta, Round, end, arc_tolerance~))
}

///|
test "round joins and ends: arcs on triangles, lines, shrunk and clockwise shapes" {
  let tri = path([(0, 0), (100, 0), (0, 100)])
  assert_eq(round(tri, 10.0, Polygon), ([21], [8708.0], (-10, -10, 110, 110)))
  let elbow = path([(0, 0), (100, 0), (100, 100)])
  assert_eq(
    round(elbow, 10.0, Joined),
    ([21, 3], [8708.0, -2178.0], (-10, -10, 110, 110)),
  )
  let line = path([(0, 0), (100, 0)])
  assert_eq(round(line, 10.0, Round), ([22], [2309.0], (-10, -10, 110, 10)))
  assert_eq(
    round(line, 10.0, Round, arc_tolerance=1.0),
    ([10], [2278.0], (-10, -10, 110, 10)),
  )
  let l = path([(0, 0), (200, 0), (200, 100), (100, 100), (100, 200), (0, 200)])
  assert_eq(round(l, -10.0, Polygon), ([11], [22423.0], (10, 10, 190, 190)))
  assert_eq(
    round(reversed(l), -10.0, Polygon),
    ([11], [-22423.0], (10, 10, 190, 190)),
  )
  assert_eq(
    round(reversed(square(0L, 0L, 100L)), 10.0, Polygon),
    ([24], [-14308.0], (-10, -10, 110, 110)),
  )
  assert_eq(@clipper.inflate_paths([l], -10.0, Square, Polygon), [
    path([
      (190, 10),
      (190, 90),
      (96, 90),
      (90, 96),
      (90, 190),
      (10, 190),
      (10, 10),
    ]),
  ])
}

///|
test "open rings keep their closing point; polygon spikes are offset on both sides" {
  let ring = [path([(0, 0), (10, 0), (10, 10), (0, 0)])]
  assert_eq(@clipper.inflate_paths(ring, 1.0, Miter, Butt), [
    path([(11, 11), (10, 11), (-1, 1), (0, 0), (0, -1), (11, -1)]),
    path([(3, 1), (9, 7), (9, 1)]),
  ])
  assert_eq(@clipper.inflate_paths(ring, 1.0, Miter, Square), [
    path([(11, 11), (10, 11), (0, 1), (-1, 1), (-1, -1), (11, -1)]),
    path([(2, 1), (9, 7), (9, 1)]),
  ])
  assert_eq(
    @clipper.inflate_paths([path([(0, 0), (10, 0), (0, 0)])], 1.0, Miter, Butt),
    [path([(11, -1), (11, 1), (0, 1), (0, -1)])],
  )
  assert_eq(
    @clipper.inflate_paths(
      [path([(0, 0), (10, 0), (10, 10), (0, 10), (0, 0)])],
      1.0,
      Miter,
      Joined,
    ),
    [
      path([(11, 11), (-1, 11), (-1, -1), (11, -1)]),
      path([(1, 1), (1, 9), (9, 9), (9, 1)]),
    ],
  )
  assert_eq(
    @clipper.inflate_paths(
      [path([(0, 0), (10, 0), (10, 10), (5, 10), (5, 20), (5, 10), (0, 10)])],
      1.0,
      Miter,
      Polygon,
    ),
    [
      path([
        (11, 11),
        (6, 11),
        (6, 21),
        (4, 21),
        (4, 11),
        (-1, 11),
        (-1, -1),
        (11, -1),
      ]),
    ],
  )
}

///|
test "a point's circle falls back to about pi sqrt(r) points once the arc tolerance reaches the delta" {
  let circle = (delta : Double, arc_tolerance : Double) => {
    @clipper.inflate_paths(
      [path([(3, 4)])],
      delta,
      Round,
      Polygon,
      arc_tolerance~,
    )
  }
  let nine = [
    path([
      (11, -2),
      (13, 4),
      (11, 10),
      (5, 14),
      (-2, 13),
      (-6, 7),
      (-6, 1),
      (-2, -5),
      (5, -6),
    ]),
  ]
  assert_eq(circle(10.0, 100.0), nine)
  assert_eq(circle(10.0, 10.0), nine)
  assert_eq(circle(10.0, 9.0), [path([(13, 4), (-2, 13), (-2, -5)])])
  assert_eq(
    summary(circle(100.0, 100.0)),
    ([31], [31177.0], (-96, -96, 103, 104)),
  )
  assert_eq(circle(100.0, 50.0), [path([(103, 4), (-47, 91), (-47, -83)])])
  assert_eq(circle(2.0, 5.0), [path([(5, 4), (3, 6), (1, 4), (3, 2)])])
  assert_eq(circle(1.0, 5.0), [])
}
