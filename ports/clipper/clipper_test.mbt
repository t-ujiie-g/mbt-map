///|
fn square(x : Int64, y : Int64, s : Int64) -> Array[@clipper.Point64] {
  [{ x, y, }, { x: x + s, y, }, { x: x + s, y: y + s, }, { x, y: y + s, }]
}

///|
fn total_area(paths : Array[Array[@clipper.Point64]]) -> Double {
  paths.fold(init=0.0, (s, p) => s + @clipper.area(p))
}

///|
test "collinear points are kept unless told otherwise, and solutions can be reversed" {
  let run = (
    preserve : Bool,
    reverse : Bool,
    paths : Array[Array[@clipper.Point64]],
  ) => {
    let c = @clipper.Clipper64::new()
    c.set_preserve_collinear(preserve)
    c.set_reverse_solution(reverse)
    c.add_subject(paths)
    c.execute(Union, NonZero).unwrap().0
  }
  let bottom = [path([(0, 0), (5, 0), (10, 0), (10, 10), (0, 10)])]
  let plain = [path([(10, 10), (0, 10), (0, 0), (10, 0)])]
  assert_eq(run(true, false, bottom), [
    path([(10, 10), (0, 10), (0, 0), (5, 0), (10, 0)]),
  ])
  assert_eq(run(false, false, bottom), plain)
  let sides = [path([(0, 0), (10, 0), (10, 5), (10, 10), (0, 10), (0, 5)])]
  assert_eq(run(true, false, sides), [
    path([(10, 5), (10, 10), (0, 10), (0, 5), (0, 0), (10, 0)]),
  ])
  assert_eq(run(false, false, sides), plain)
  let slanted = [path([(0, 0), (5, 5), (10, 10), (0, 10)])]
  assert_eq(run(true, false, slanted), [
    path([(5, 5), (10, 10), (0, 10), (0, 0)]),
  ])
  assert_eq(run(false, false, slanted), [path([(10, 10), (0, 10), (0, 0)])])
  let stacked = [
    square(0L, 0L, 10L),
    square(0L, 10L, 10L),
    square(0L, 20L, 10L),
  ]
  assert_eq(run(true, false, stacked).map(p => p.length()), [8])
  assert_eq(run(false, false, stacked), [
    path([(10, 30), (0, 30), (0, 0), (10, 0)]),
  ])
  assert_eq(total_area(run(true, false, bottom)), 100.0)
  assert_eq(total_area(run(true, true, bottom)), -100.0)
  assert_eq(run(false, true, bottom).map(p => p.length()), [4])
}

///|
test "execute_tree nests holes under their outer polygons" {
  let c = @clipper.Clipper64::new()
  let hole = square(2L, 2L, 6L)
  hole.rev_in_place()
  c.add_subject([square(0L, 0L, 10L), hole, square(4L, 4L, 2L)])
  let (root, open) = c.execute_tree(Union, NonZero).unwrap()
  assert_eq(open, [])
  assert_eq(
    (root.level(), root.is_hole(), root.children.length()),
    (0, false, 1),
  )
  let outer = root.children[0]
  assert_eq(
    (outer.level(), outer.is_hole(), @clipper.area(outer.polygon)),
    (1, false, 100.0),
  )
  let inner = outer.children[0]
  assert_eq(
    (inner.level(), inner.is_hole(), @clipper.area(inner.polygon)),
    (2, true, -36.0),
  )
  let island = inner.children[0]
  assert_eq(
    (island.level(), island.is_hole(), island.children.length()),
    (3, false, 0),
  )
  assert_eq(@clipper.PolyPath64::new().children.length(), 0)
}

///|
test "inflate_paths grows and shrinks polygons and buffers lines" {
  let s = [square(0L, 0L, 10L)]
  // Miter joins keep a square's corners.
  assert_eq(total_area(@clipper.inflate_paths(s, 1.0, Miter, Polygon)), 144.0)
  assert_eq(total_area(@clipper.inflate_paths(s, -1.0, Miter, Polygon)), 64.0)
  assert_eq(@clipper.inflate_paths(s, 0.0, Miter, Polygon), s)
  // Round joins approximate quarter circles: 1000² + 4 x 1000 x 100 + π x 100².
  let big = [square(0L, 0L, 1000L)]
  let round = total_area(@clipper.inflate_paths(big, 100.0, Round, Polygon))
  // The arcs are chords within the default tolerance (delta / 500).
  assert_true(round < 1431415.9 && round > 1431415.9 - 200.0)
  // A 10-unit line with butt ends, 2 units each side.
  let line : Array[Array[@clipper.Point64]] = [
    [{ x: 0L, y: 0L, }, { x: 10L, y: 0L, }],
  ]
  assert_eq(
    total_area(@clipper.inflate_paths(line, 2.0, Square, Butt)).abs(),
    40.0,
  )
  // A point becomes a square of side 2 * ceil(delta).
  let point : Array[Array[@clipper.Point64]] = [[{ x: 0L, y: 0L, }]]
  assert_eq(
    total_area(@clipper.inflate_paths(point, 2.5, Square, Polygon)).abs(),
    36.0,
  )
}

///|
test "ClipperOffset offsets several groups at once" {
  let o = @clipper.ClipperOffset::new(miter_limit=3.0)
  o.add_paths([square(0L, 0L, 10L)], Miter, Polygon)
  o.add_paths([square(100L, 0L, 10L)], Miter, Polygon)
  o.add_paths([], Miter, Polygon)
  assert_eq(total_area(o.execute(1.0)), 288.0)
  assert_eq(total_area(o.execute(2.0)), 392.0)
  o.add_paths([path([(0, 100), (10, 100)])], Square, Butt)
  assert_eq(areas(o.execute(1.0)), [20.0, 144.0, 144.0])
  assert_eq(@clipper.ClipperOffset::new().execute(1.0), [])
}
