///|
fn path(pts : Array[(Int64, Int64)]) -> Array[@clipper.Point64] {
  pts.map(p => { x: p.0, y: p.1, })
}

///|
fn reversed(p : Array[@clipper.Point64]) -> Array[@clipper.Point64] {
  let r = p.copy()
  r.rev_in_place()
  r
}

///|
fn areas(paths : Array[Array[@clipper.Point64]]) -> Array[Double] {
  paths.map(p => @clipper.area(p))
}

///|
fn total(a : Array[Double]) -> Double {
  a.fold(init=0.0, (s, v) => s + v)
}

///|
fn clip_areas(
  a : Array[Array[@clipper.Point64]],
  b : Array[Array[@clipper.Point64]],
  fill : @clipper.FillRule,
) -> Array[Array[Double]] {
  [
    areas(@clipper.intersect(a, b, fill)),
    areas(@clipper.union(a, b, fill)),
    areas(@clipper.difference(a, b, fill)),
    areas(@clipper.xor(a, b, fill)),
  ]
}

///|
test "counter-clockwise squares fill under every rule but Negative" {
  let a = [square(0L, 0L, 10L)]
  let b = [square(5L, 5L, 10L)]
  for fill in [@clipper.FillRule::EvenOdd, NonZero, Positive] {
    assert_eq(clip_areas(a, b, fill), [[25.0], [175.0], [75.0], [75.0, 75.0]])
  }
  assert_eq(clip_areas(a, b, Negative), [[], [], [], []])
}

///|
test "clockwise squares fill under every rule but Positive, and come out counter-clockwise" {
  let a = [reversed(square(0L, 0L, 10L))]
  let b = [reversed(square(5L, 5L, 10L))]
  for fill in [@clipper.FillRule::EvenOdd, NonZero, Negative] {
    assert_eq(clip_areas(a, b, fill), [[25.0], [175.0], [75.0], [75.0, 75.0]])
  }
  assert_eq(clip_areas(a, b, Positive), [[], [], [], []])
}

///|
test "each operation on two overlapping squares, point by point; NoClip gives nothing" {
  let a = [square(0L, 0L, 10L)]
  let b = [square(5L, 5L, 10L)]
  let a_only = path([(10, 5), (5, 5), (5, 10), (0, 10), (0, 0), (10, 0)])
  let b_only = path([(15, 15), (5, 15), (5, 10), (10, 10), (10, 5), (15, 5)])
  assert_eq(@clipper.union(a, b, EvenOdd), [
    path([
      (10, 5),
      (15, 5),
      (15, 15),
      (5, 15),
      (5, 10),
      (0, 10),
      (0, 0),
      (10, 0),
    ]),
  ])
  assert_eq(@clipper.difference(a, b, EvenOdd), [a_only])
  assert_eq(@clipper.difference(b, a, EvenOdd), [b_only])
  assert_eq(@clipper.xor(a, b, EvenOdd), [b_only, a_only])
  assert_eq(@clipper.intersect(a, b, EvenOdd), [
    path([(10, 10), (5, 10), (5, 5), (10, 5)]),
  ])
  assert_eq(@clipper.boolean_op(NoClip, EvenOdd, a, b), [])
}

///|
test "squares sharing an edge merge; sharing a corner or nothing, they stay apart" {
  let a = [square(0L, 0L, 10L)]
  let out_a = path([(10, 10), (0, 10), (0, 0), (10, 0)])
  let beside = [square(10L, 0L, 10L)]
  let merged = [path([(10, 0), (20, 0), (20, 10), (10, 10), (0, 10), (0, 0)])]
  assert_eq(@clipper.union(a, beside, NonZero), merged)
  assert_eq(@clipper.xor(a, beside, NonZero), merged)
  assert_eq(@clipper.intersect(a, beside, NonZero), [])
  assert_eq(@clipper.union(a, [square(10L, 10L, 10L)], NonZero), [
    path([(20, 20), (10, 20), (10, 10), (20, 10)]),
    out_a,
  ])
  let apart = [square(20L, 0L, 10L)]
  let both = [out_a, path([(30, 10), (20, 10), (20, 0), (30, 0)])]
  assert_eq(@clipper.union(a, apart, NonZero), both)
  assert_eq(@clipper.xor(a, apart, NonZero), both)
  assert_eq(@clipper.difference(a, apart, NonZero), [out_a])
  assert_eq(@clipper.intersect(a, apart, NonZero), [])
}

///|
test "a square clipped with itself and with a square inside it" {
  let a = [square(0L, 0L, 10L)]
  let out_a = path([(10, 10), (0, 10), (0, 0), (10, 0)])
  assert_eq(@clipper.intersect(a, a, NonZero), [out_a])
  assert_eq(@clipper.union(a, a, NonZero), [out_a])
  assert_eq(@clipper.difference(a, a, NonZero), [])
  assert_eq(@clipper.xor(a, a, NonZero), [])
  let inside = [square(2L, 2L, 6L)]
  let holed = [out_a, path([(2, 2), (2, 8), (8, 8), (8, 2)])]
  assert_eq(@clipper.difference(a, inside, NonZero), holed)
  assert_eq(@clipper.xor(a, inside, NonZero), holed)
  assert_eq(@clipper.union(a, inside, NonZero), [out_a])
  assert_eq(@clipper.intersect(a, inside, NonZero), [
    path([(8, 8), (2, 8), (2, 2), (8, 2)]),
  ])
  assert_eq(@clipper.difference(inside, a, NonZero), [])
}

///|
test "winding numbers of nested and overlapping subjects under each fill rule" {
  let a = square(0L, 0L, 10L)
  let inner = square(2L, 2L, 6L)
  let b = square(5L, 5L, 10L)
  let merge = (paths : Array[Array[@clipper.Point64]], fill : @clipper.FillRule) => {
    areas(@clipper.union(paths, [], fill))
  }
  assert_eq(merge([a, inner], EvenOdd), [100.0, -36.0])
  assert_eq(merge([a, inner], NonZero), [100.0])
  assert_eq(merge([a, inner], Positive), [100.0])
  assert_eq(merge([a, inner], Negative), [])
  assert_eq(merge([a, reversed(inner)], EvenOdd), [100.0, -36.0])
  assert_eq(merge([a, reversed(inner)], NonZero), [100.0, -36.0])
  assert_eq(merge([a, reversed(inner)], Positive), [100.0, -36.0])
  assert_eq(merge([a, reversed(inner)], Negative), [])
  assert_eq(merge([a, b], EvenOdd), [75.0, 75.0])
  assert_eq(merge([a, b], NonZero), [175.0])
  assert_eq(merge([a, b], Positive), [175.0])
  assert_eq(merge([a, b], Negative), [])
  assert_eq(merge([a, reversed(b)], NonZero), [75.0, 75.0])
  assert_eq(@clipper.union([a, reversed(b)], [], Positive), [
    path([(10, 5), (5, 5), (5, 10), (0, 10), (0, 0), (10, 0)]),
  ])
  assert_eq(@clipper.union([a, reversed(b)], [], Negative), [
    path([(15, 5), (15, 15), (5, 15), (5, 10), (10, 10), (10, 5)]),
  ])
}

///|
test "paths without area contribute nothing; duplicate points and spikes are dropped" {
  let merge = (p : Array[(Int64, Int64)]) => {
    @clipper.union([path(p)], [], NonZero)
  }
  let out_a = path([(10, 10), (0, 10), (0, 0), (10, 0)])
  assert_eq(merge([]), [])
  assert_eq(merge([(0, 0)]), [])
  assert_eq(merge([(0, 0), (10, 0)]), [])
  assert_eq(merge([(0, 0), (5, 0), (10, 0)]), [])
  assert_eq(merge([(0, 0), (5, 5), (10, 10)]), [])
  assert_eq(merge([(3, 3), (3, 3), (3, 3), (3, 3)]), [])
  assert_eq(
    merge([(0, 0), (0, 0), (10, 0), (10, 0), (10, 10), (0, 10), (0, 10), (0, 0)]),
    [out_a],
  )
  assert_eq(@clipper.union([[], square(0L, 0L, 10L)], [], NonZero), [out_a])
  assert_eq(
    merge([(0, 0), (10, 0), (10, 10), (5, 10), (5, 20), (5, 10), (0, 10)]),
    [path([(10, 10), (5, 10), (0, 10), (0, 0), (10, 0)])],
  )
}

///|
test "a bow tie splits at its crossing; triangles of either winding come out counter-clockwise" {
  let bow = [path([(0, 0), (10, 10), (10, 0), (0, 10)])]
  let halves = [
    path([(5, 5), (0, 10), (0, 0)]),
    path([(10, 10), (5, 5), (10, 0)]),
  ]
  assert_eq(@clipper.union(bow, [], EvenOdd), halves)
  assert_eq(@clipper.union(bow, [], NonZero), halves)
  assert_eq(@clipper.union([path([(0, 0), (10, 0), (0, 10)])], [], NonZero), [
    path([(0, 10), (0, 0), (10, 0)]),
  ])
  assert_eq(@clipper.union([path([(0, 0), (0, 10), (10, 0)])], [], NonZero), [
    path([(10, 0), (0, 10), (0, 0)]),
  ])
}

///|
test "operations with subjects or clips missing" {
  let a = [square(0L, 0L, 10L)]
  let out_a = [path([(10, 10), (0, 10), (0, 0), (10, 0)])]
  assert_eq(@clipper.union([], [], NonZero), [])
  assert_eq(@clipper.union([], a, NonZero), out_a)
  assert_eq(@clipper.intersect([], a, NonZero), [])
  assert_eq(@clipper.intersect(a, [], NonZero), [])
  assert_eq(@clipper.difference(a, [], NonZero), out_a)
  assert_eq(@clipper.difference([], a, NonZero), [])
  assert_eq(@clipper.xor(a, [], NonZero), out_a)
  assert_eq(@clipper.boolean_op(Union, NonZero, a, []), out_a)
  assert_eq(@clipper.boolean_op(Difference, NonZero, a, a), [])
}

///|
fn clip_open(
  open : Array[Array[(Int64, Int64)]],
  clip_type : @clipper.ClipType,
  subjects~ : Array[Array[@clipper.Point64]] = [],
  clips~ : Array[Array[@clipper.Point64]] = [square(0L, 0L, 10L)],
  fill~ : @clipper.FillRule = NonZero,
) -> (Array[Array[@clipper.Point64]], Array[Array[@clipper.Point64]]) {
  let c = @clipper.Clipper64::new()
  c.add_subject(subjects)
  c.add_open_subject(open.map(path))
  c.add_clip(clips)
  c.execute(clip_type, fill).unwrap()
}

///|
test "an open path crossing a square under each clip type" {
  let line : Array[Array[(Int64, Int64)]] = [[(-5, 5), (15, 5)]]
  let sq = [path([(10, 10), (0, 10), (0, 0), (10, 0)])]
  let outside = [path([(-5, 5), (0, 5)]), path([(10, 5), (15, 5)])]
  assert_eq(clip_open(line, Intersection), ([], [path([(0, 5), (10, 5)])]))
  assert_eq(clip_open(line, Difference), ([], outside))
  assert_eq(clip_open(line, Union), (sq, outside))
  assert_eq(clip_open(line, Xor), (sq, outside))
  assert_eq(clip_open(line, NoClip), ([], []))
}

///|
test "open paths keep their direction and vertices, and need a clip to intersect" {
  assert_eq(clip_open([[(15, 5), (-5, 5)]], Intersection).1, [
    path([(10, 5), (0, 5)]),
  ])
  assert_eq(clip_open([[(5, -5), (5, 15)]], Intersection).1, [
    path([(5, 0), (5, 10)]),
  ])
  let bent : Array[Array[(Int64, Int64)]] = [[(-5, 5), (5, 5), (5, 15)]]
  assert_eq(clip_open(bent, Intersection).1, [path([(0, 5), (5, 5), (5, 10)])])
  assert_eq(clip_open(bent, Difference).1, [
    path([(5, 10), (5, 15)]),
    path([(-5, 5), (0, 5)]),
  ])
  let within : Array[Array[(Int64, Int64)]] = [[(2, 5), (8, 5)]]
  assert_eq(clip_open(within, Intersection).1, [path([(2, 5), (8, 5)])])
  assert_eq(clip_open(within, Difference).1, [])
  assert_eq(clip_open([[(2, 5), (2, 5), (8, 5), (8, 5)]], Intersection).1, [
    path([(2, 5), (8, 5)]),
  ])
  let ring : Array[Array[(Int64, Int64)]] = [[(2, 2), (8, 2), (8, 8), (2, 2)]]
  assert_eq(clip_open(ring, Intersection), ([], ring.map(path)))
  let line : Array[Array[(Int64, Int64)]] = [[(-5, 5), (15, 5)]]
  assert_eq(clip_open(line, Union, clips=[]), ([], line.map(path)))
  assert_eq(clip_open(line, Intersection, clips=[]), ([], []))
  assert_eq(clip_open([[(-5, 0), (15, 0)]], Intersection), ([], []))
  assert_eq(clip_open([[(-5, -5), (15, 15)]], Intersection).1, [
    path([(0, 0), (10, 10)]),
  ])
  assert_eq(
    clip_open([[(5, 5)]], Union),
    ([path([(10, 10), (0, 10), (0, 0), (10, 0)])], []),
  )
}

///|
test "open paths are cut by the clips alone, next to closed subjects" {
  let line : Array[Array[(Int64, Int64)]] = [[(-5, 5), (15, 5)]]
  let a = [square(0L, 0L, 10L)]
  assert_eq(
    clip_open(line, Intersection, subjects=a, clips=[square(5L, 0L, 10L)]),
    ([path([(10, 10), (5, 10), (5, 0), (10, 0)])], [path([(5, 5), (15, 5)])]),
  )
  assert_eq(
    clip_open(line, Union, subjects=a, clips=[]),
    (
      [path([(10, 10), (0, 10), (0, 0), (10, 0)])],
      [path([(-5, 5), (0, 5)]), path([(10, 5), (15, 5)])],
    ),
  )
}

///|
test "a Clipper64 can run again, take more paths between runs, and be cleared" {
  let c = @clipper.Clipper64::new()
  c.add_subject([square(0L, 0L, 10L)])
  let alone = Some(([path([(10, 10), (0, 10), (0, 0), (10, 0)])], []))
  assert_eq(c.execute(Union, NonZero), alone)
  assert_eq(c.execute(Union, NonZero), alone)
  c.add_clip([square(5L, 5L, 10L)])
  assert_eq(
    c.execute(Intersection, NonZero),
    Some(([path([(10, 10), (5, 10), (5, 5), (10, 5)])], [])),
  )
  assert_eq(areas(c.execute(Union, NonZero).unwrap().0), [175.0])
  c.add_open_subject([path([(-5, 5), (15, 5)])])
  c.clear()
  assert_eq(c.execute(Union, NonZero), Some(([], [])))
  c.add_subject([square(20L, 20L, 2L)])
  assert_eq(areas(c.execute(Union, NonZero).unwrap().0), [4.0])
}

///|
fn tree_shape(node : @clipper.PolyPath64) -> String {
  let kids = node.children.map(tree_shape).join(",")
  let hole = if node.is_hole() { "h" } else { "" }
  "\{@clipper.area(node.polygon)}\{hole}@\{node.level()}[\{kids}]"
}

///|
test "execute_tree: siblings, holes cut by a difference, and an empty tree" {
  let run = (
    clip_type : @clipper.ClipType,
    subjects : Array[Array[@clipper.Point64]],
    clips : Array[Array[@clipper.Point64]],
  ) => {
    let c = @clipper.Clipper64::new()
    c.add_subject(subjects)
    c.add_clip(clips)
    c.execute_tree(clip_type, NonZero).unwrap().0
  }
  let apart = run(Union, [square(0L, 0L, 10L), square(20L, 0L, 10L)], [])
  assert_eq(tree_shape(apart), "0@0[100@1[],100@1[]]")
  assert_eq(apart.children.map(c => c.polygon), [
    path([(10, 10), (0, 10), (0, 0), (10, 0)]),
    path([(30, 10), (20, 10), (20, 0), (30, 0)]),
  ])
  let holed = run(Difference, [square(0L, 0L, 20L)], [
    square(2L, 2L, 4L),
    square(10L, 10L, 4L),
  ])
  assert_eq(tree_shape(holed), "0@0[400@1[-16h@2[],-16h@2[]]]")
  assert_eq(holed.children[0].children.map(c => c.polygon), [
    path([(10, 10), (10, 14), (14, 14), (14, 10)]),
    path([(2, 2), (2, 6), (6, 6), (6, 2)]),
  ])
  assert_eq(
    tree_shape(run(Xor, [square(0L, 0L, 20L)], [square(5L, 5L, 10L)])),
    "0@0[400@1[-100h@2[]]]",
  )
  assert_eq(tree_shape(run(Union, [], [])), "0@0[]")
  assert_eq(
    tree_shape(
      run(Difference, [square(0L, 0L, 10L)], [
        path([(3, 0), (6, 3), (3, 6), (0, 3)]),
      ]),
    ),
    "0@0[100@1[-18h@2[]]]",
  )
  assert_eq(tree_shape(run(NoClip, [square(0L, 0L, 10L)], [])), "0@0[]")
}

///|
test "execute_tree returns open paths beside the tree and honours reverse_solution" {
  let c = @clipper.Clipper64::new()
  c.set_reverse_solution(true)
  c.add_open_subject([path([(-5, 5), (15, 5)])])
  c.add_subject([square(20L, 0L, 4L)])
  c.add_clip([square(0L, 0L, 10L)])
  let (tree, open) = c.execute_tree(Union, NonZero).unwrap()
  assert_eq(tree_shape(tree), "0@0[-100@1[],-16@1[]]")
  assert_eq(open, [path([(0, 5), (-5, 5)]), path([(15, 5), (10, 5)])])
}

///|
test "slanted edges are cut where they cross" {
  let diamond = [path([(5, -2), (12, 5), (5, 12), (-2, 5)])]
  let a = [square(0L, 0L, 10L)]
  assert_eq(@clipper.intersect(diamond, a, NonZero), [
    path([(10, 3), (10, 7), (7, 10), (3, 10), (0, 7), (0, 3), (3, 0), (7, 0)]),
  ])
  assert_eq(@clipper.difference(diamond, a, NonZero), [
    path([(5, 12), (3, 10), (7, 10)]),
    path([(0, 7), (-2, 5), (0, 3)]),
    path([(12, 5), (10, 7), (10, 3)]),
    path([(7, 0), (3, 0), (5, -2)]),
  ])
  for fill in [@clipper.FillRule::EvenOdd, NonZero, Positive] {
    assert_eq(clip_areas(diamond, a, fill).map(total), [82.0, 116.0, 16.0, 34.0])
    assert_eq(@clipper.xor(diamond, a, fill).length(), 8)
  }
  let cw = [reversed(diamond[0])]
  assert_eq(clip_areas(cw, [reversed(a[0])], Negative).map(total), [
    82.0, 116.0, 16.0, 34.0,
  ])
  assert_eq(clip_areas(cw, a, NonZero).map(total), [82.0, 116.0, 16.0, 34.0])
  assert_eq(clip_areas(cw, a, Positive).map(total), [0.0, 100.0, 0.0, 100.0])
  assert_eq(clip_areas(cw, a, Negative).map(total), [0.0, 98.0, 98.0, 98.0])
  assert_eq(
    @clipper.intersect(
      [path([(0, 0), (10, 0), (5, 9)])],
      [path([(0, 6), (5, -3), (10, 6)])],
      NonZero,
    ),
    [path([(8, 3), (7, 6), (3, 6), (1, 3), (3, 0), (7, 0)])],
  )
}

///|
test "two crossing bars: one outline under NonZero, four arms under EvenOdd" {
  let bars = [
    path([(0, 4), (12, 4), (12, 8), (0, 8)]),
    path([(4, 0), (8, 0), (8, 12), (4, 12)]),
  ]
  assert_eq(@clipper.union(bars, [], NonZero), [
    path([
      (8, 4),
      (12, 4),
      (12, 8),
      (8, 8),
      (8, 12),
      (4, 12),
      (4, 8),
      (0, 8),
      (0, 4),
      (4, 4),
      (4, 0),
      (8, 0),
    ]),
  ])
  let arms = [
    path([(8, 12), (4, 12), (4, 8), (8, 8)]),
    path([(4, 8), (0, 8), (0, 4), (4, 4)]),
    path([(12, 8), (8, 8), (8, 4), (12, 4)]),
    path([(8, 4), (4, 4), (4, 0), (8, 0)]),
  ]
  assert_eq(@clipper.union(bars, [], EvenOdd), arms)
  let c = @clipper.Clipper64::new()
  c.add_subject(bars)
  let tree = c.execute_tree(Union, EvenOdd).unwrap().0
  assert_eq(tree.children.map(n => (n.polygon, n.children.length())), [
    (arms[0], 0),
    (arms[1], 0),
    (arms[2], 0),
    (arms[3], 0),
  ])
}

///|
test "triangles with two points a unit apart are dropped; coordinates near 2^40 stay exact" {
  let merge = (p : Array[(Int64, Int64)]) => {
    @clipper.union([path(p)], [], NonZero)
  }
  assert_eq(merge([(0, 0), (1, 0), (0, 1)]), [])
  assert_eq(merge([(0, 0), (2, 0), (0, 1)]), [])
  assert_eq(merge([(0, 0), (2, 0), (0, 2)]), [path([(0, 2), (0, 0), (2, 0)])])
  assert_eq(merge([(0, 0), (1, 0), (1, 1), (0, 1)]), [
    path([(1, 1), (0, 1), (0, 0), (1, 0)]),
  ])
  let k = 1L << 40
  assert_eq(
    @clipper.intersect([square(-k, -k, 2 * k)], [square(0, 0, 4 * k)], NonZero),
    [path([(k, k), (0, k), (0, 0), (k, 0)])],
  )
}

///|
test "open paths see the clips' winding under each fill rule, and never the subjects'" {
  let line : Array[Array[(Int64, Int64)]] = [[(-5, 5), (15, 5)]]
  let outer = square(0L, 0L, 10L)
  let inner = square(2L, 2L, 6L)
  let whole = [path([(0, 5), (10, 5)])]
  let rim = [path([(0, 5), (2, 5)]), path([(8, 5), (10, 5)])]
  let cut = (clips : Array[Array[@clipper.Point64]], fill : @clipper.FillRule) => {
    clip_open(line, Intersection, clips~, fill~).1
  }
  assert_eq(cut([outer, inner], EvenOdd), rim)
  assert_eq(cut([outer, inner], NonZero), whole)
  assert_eq(cut([outer, inner], Positive), whole)
  assert_eq(cut([outer, inner], Negative), [])
  assert_eq(cut([outer, reversed(inner)], EvenOdd), rim)
  assert_eq(cut([outer, reversed(inner)], NonZero), rim)
  assert_eq(cut([outer, reversed(inner)], Positive), rim)
  assert_eq(cut([outer, reversed(inner)], Negative), [])
  assert_eq(cut([reversed(outer)], EvenOdd), whole)
  assert_eq(cut([reversed(outer)], NonZero), whole)
  assert_eq(cut([reversed(outer)], Positive), [])
  assert_eq(cut([reversed(outer)], Negative), whole)
  let pieces = [
    path([(-5, 5), (0, 5)]),
    path([(2, 5), (8, 5)]),
    path([(10, 5), (15, 5)]),
  ]
  assert_eq(
    clip_open(line, Difference, clips=[outer, inner], fill=EvenOdd).1,
    pieces,
  )
  assert_eq(
    clip_open(line, Difference, clips=[reversed(outer)], fill=Positive).1,
    line.map(path),
  )
  for fill in [@clipper.FillRule::EvenOdd, NonZero, Positive, Negative] {
    assert_eq(
      clip_open(line, Intersection, subjects=[outer], clips=[], fill~).1,
      [],
    )
    assert_eq(
      clip_open(line, Difference, subjects=[outer], clips=[], fill~).1,
      line.map(path),
    )
  }
  let outside = [path([(-5, 5), (0, 5)]), path([(10, 5), (15, 5)])]
  assert_eq(
    clip_open(line, Union, subjects=[outer], clips=[], fill=Positive).1,
    outside,
  )
  assert_eq(
    clip_open(line, Union, subjects=[outer], clips=[], fill=Negative),
    ([], line.map(path)),
  )
  assert_eq(
    clip_open(line, Union, subjects=[reversed(outer)], clips=[], fill=Negative).1,
    outside,
  )
}

///|
test "shapes spanning -MAX_COORD to MAX_COORD clip exactly" {
  let m = @clipper.MAX_COORD
  assert_eq(m, @int64.MAX_VALUE >> 2)
  let all = [square(-m, -m, 2 * m)]
  let quarter = [square(0, 0, m)]
  assert_eq(@clipper.intersect(all, quarter, NonZero), [
    path([(m, m), (0, m), (0, 0), (m, 0)]),
  ])
  assert_eq(@clipper.union([square(-m, -m, m)], quarter, NonZero), [
    path([(m, m), (0, m), (0, 0), (m, 0)]),
    path([(0, 0), (-m, 0), (-m, -m), (0, -m)]),
  ])
  assert_eq(@clipper.difference(all, quarter, NonZero), [
    path([(m, 0), (0, 0), (0, m), (-m, m), (-m, -m), (m, -m)]),
  ])
  assert_eq(
    @clipper.intersect([path([(-m, -m), (m, -m), (0, m)])], all, NonZero),
    [path([(0, m), (-m, -m), (m, -m)])],
  )
  let half = [path([(-m, -m), (m, -m), (-m, m)])]
  assert_eq(
    @clipper.intersect(half, [path([(m, m), (-m, m), (m, -m)])], NonZero),
    [],
  )
  assert_eq(
    @clipper.intersect(half, [path([(m, m), (-m, 0), (m, -m)])], NonZero),
    [path([(-768614336404564736, 768614336404564736), (-m, 0), (m, -m)])],
  )
}

///|
test "execute_tree: an island with every vertex on its hole's edge is listed beside the hole" {
  let run = (subjects : Array[Array[@clipper.Point64]]) => {
    let c = @clipper.Clipper64::new()
    c.add_subject(subjects)
    tree_shape(c.execute_tree(Union, EvenOdd).unwrap().0)
  }
  assert_eq(
    run([
      square(0L, 0L, 20L),
      square(5L, 5L, 10L),
      path([(10, 5), (15, 10), (10, 15), (5, 10)]),
    ]),
    "0@0[400@1[-100h@2[],50h@2[]]]",
  )
  assert_eq(
    run([
      square(0L, 0L, 40L),
      path([(20, 4), (36, 20), (20, 36), (4, 20)]),
      square(12L, 12L, 16L),
    ]),
    "0@0[1600@1[-512h@2[],256h@2[]]]",
  )
  assert_eq(
    run([square(0L, 0L, 40L), square(4L, 4L, 32L), square(12L, 12L, 16L)]),
    "0@0[1600@1[-1024h@2[256@3[]]]]",
  )
}

///|
test "open paths that start inside a clip or a closed subject" {
  let up : Array[Array[(Int64, Int64)]] = [[(5, 5), (5, 15)]]
  let outer = square(0L, 0L, 10L)
  let inner = square(2L, 2L, 6L)
  let inside = [path([(5, 5), (5, 10)])]
  let beyond = [path([(5, 10), (5, 15)])]
  let cut = (clips : Array[Array[@clipper.Point64]], fill : @clipper.FillRule) => {
    clip_open(up, Intersection, clips~, fill~).1
  }
  assert_eq(cut([outer], EvenOdd), inside)
  assert_eq(cut([outer], NonZero), inside)
  assert_eq(cut([outer], Positive), inside)
  assert_eq(cut([outer], Negative), [])
  assert_eq(cut([outer, inner], EvenOdd), [path([(5, 8), (5, 10)])])
  assert_eq(cut([outer, inner], NonZero), inside)
  assert_eq(cut([reversed(outer)], Positive), [])
  assert_eq(cut([reversed(outer)], Negative), inside)
  assert_eq(clip_open(up, Difference, fill=EvenOdd).1, beyond)
  assert_eq(clip_open(up, Difference, fill=Negative).1, up.map(path))
  let merge = (
    subjects : Array[Array[@clipper.Point64]],
    fill : @clipper.FillRule,
  ) => clip_open(up, Union, subjects~, clips=[], fill~).1
  assert_eq(merge([outer], EvenOdd), beyond)
  assert_eq(merge([outer], NonZero), beyond)
  assert_eq(merge([outer, inner], EvenOdd), [
    path([(5, 10), (5, 15)]),
    path([(5, 5), (5, 8)]),
  ])
  assert_eq(merge([outer, inner], NonZero), beyond)
  assert_eq(merge([reversed(outer)], Positive), up.map(path))
  assert_eq(merge([outer], Negative), up.map(path))
  assert_eq(merge([reversed(outer)], Negative), beyond)
  assert_eq(
    clip_open(up, Union, subjects=[square(0L, 0L, 4L)], fill=EvenOdd).1,
    beyond,
  )
  assert_eq(
    clip_open(
      [[(1, 1), (21, 11)]],
      Intersection,
      clips=[outer, inner],
      fill=EvenOdd,
    ).1,
    [path([(8, 4), (10, 5)]), path([(1, 1), (3, 2)])],
  )
  let vee : Array[Array[(Int64, Int64)]] = [[(5, 15), (5, 5), (15, 5)]]
  assert_eq(
    clip_open(vee, Intersection, clips=[outer, inner], fill=EvenOdd).1,
    [path([(5, 10), (5, 8)]), path([(8, 5), (10, 5)])],
  )
  assert_eq(
    clip_open(vee, Union, subjects=[outer, inner], clips=[], fill=EvenOdd).1,
    [
      path([(5, 15), (5, 10)]),
      path([(5, 8), (5, 5), (8, 5)]),
      path([(10, 5), (15, 5)]),
    ],
  )
  assert_eq(clip_open(vee, Intersection).1, [path([(5, 10), (5, 5), (10, 5)])])
}

///|
test "a subject inside two nested clips is in or out by the clips' winding" {
  let small = [square(4L, 4L, 2L)]
  let outer = square(0L, 0L, 10L)
  let inner = square(2L, 2L, 6L)
  let same = [outer, inner]
  let opposite = [outer, reversed(inner)]
  let ring = [[], [100.0, -36.0, 4.0], [4.0], [100.0, -36.0, 4.0]]
  let solid = [[4.0], [100.0], [], [100.0, -4.0]]
  assert_eq(clip_areas(small, same, EvenOdd), ring)
  assert_eq(clip_areas(small, same, NonZero), solid)
  assert_eq(clip_areas(small, same, Positive), solid)
  assert_eq(clip_areas(small, same, Negative), [[], [], [], []])
  assert_eq(clip_areas(small, opposite, EvenOdd), ring)
  assert_eq(clip_areas(small, opposite, NonZero), ring)
  assert_eq(clip_areas(small, opposite, Positive), ring)
}

///|
test "two overlapping diamonds, as subject and clip and as two subjects" {
  let a = path([(0, 5), (5, 0), (10, 5), (5, 10)])
  let b = path([(4, 5), (9, 0), (14, 5), (9, 10)])
  for fill in [@clipper.FillRule::EvenOdd, NonZero, Positive] {
    assert_eq(clip_areas([a], [b], fill), [[18.0], [82.0], [32.0], [32.0, 32.0]])
  }
  assert_eq(@clipper.intersect([a], [b], NonZero), [
    path([(10, 5), (7, 8), (4, 5), (7, 2)]),
  ])
  let all = [square(0L, 0L, 14L)]
  assert_eq(clip_areas([a, b], all, EvenOdd), [
    [32.0, 32.0],
    [196.0],
    [],
    [196.0, -82.0, 18.0],
  ])
  assert_eq(clip_areas([a, b], all, NonZero), [
    [82.0],
    [196.0],
    [],
    [196.0, -82.0],
  ])
  let low = [square(6L, 0L, 2L)]
  assert_eq(clip_areas([a, b], low, EvenOdd), [
    [],
    [67.0],
    [31.5, 31.5],
    [31.5, 31.5, 3.0],
  ])
  assert_eq(clip_areas([a, b], low, NonZero), [
    [1.0],
    [85.0],
    [81.0],
    [81.0, 3.0],
  ])
}

///|
test "open paths whose lowest point is inside nested clips or subjects" {
  let down : Array[Array[(Int64, Int64)]] = [[(5, 5), (5, -5)]]
  let outer = square(0L, 0L, 10L)
  let inner = square(2L, 2L, 6L)
  let inside = [path([(5, 5), (5, 0)])]
  let beyond = [path([(5, 0), (5, -5)])]
  let cut = (clips : Array[Array[@clipper.Point64]], fill : @clipper.FillRule) => {
    clip_open(down, Intersection, clips~, fill~).1
  }
  assert_eq(cut([outer, inner], EvenOdd), [path([(5, 2), (5, 0)])])
  assert_eq(cut([outer, inner], NonZero), inside)
  assert_eq(cut([outer, inner], Positive), inside)
  assert_eq(cut([outer, inner], Negative), [])
  assert_eq(cut([outer], EvenOdd), inside)
  assert_eq(cut([reversed(outer)], Positive), [])
  assert_eq(cut([reversed(outer)], Negative), inside)
  let merge = (
    subjects : Array[Array[@clipper.Point64]],
    fill : @clipper.FillRule,
  ) => clip_open(down, Union, subjects~, clips=[], fill~).1
  assert_eq(merge([outer, inner], EvenOdd), [
    path([(5, 5), (5, 2)]),
    path([(5, 0), (5, -5)]),
  ])
  assert_eq(merge([outer, inner], NonZero), beyond)
  assert_eq(merge([outer], EvenOdd), beyond)
  assert_eq(merge([reversed(outer)], Positive), down.map(path))
  assert_eq(merge([outer], Negative), down.map(path))
  assert_eq(merge([reversed(outer)], Negative), beyond)
}
