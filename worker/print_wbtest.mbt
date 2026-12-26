///|
fn ring_ops(
  coords : Array[Int32],
  start : Int32,
  end : Int32,
  closed : Bool,
) -> Array[Double] {
  let body = PrintBody::new()
  body.ring(coords, start, end, 2.0, closed)
  body.ops
}

///|
test "ring: a closed ring's repeated last point and repeated points are left out, short rings dropped" {
  let drawn : Array[Double] = [1, 0, 0, 2, 20, 0, 2, 20, 20, 4]
  assert_eq(ring_ops([0, 0, 10, 0, 10, 10, 0, 0], 0, 4, true), drawn)
  assert_eq(ring_ops([0, 0, 10, 0, 10, 10], 0, 3, true), drawn)
  assert_eq(ring_ops([0, 0, 0, 0, 10, 0, 10, 0, 10, 10], 0, 5, true), drawn)
  assert_eq(ring_ops([9, 9, 5, 6, 10, 6, 10, 10, 5, 6], 1, 5, true), [
    1, 10, 12, 2, 20, 12, 2, 20, 20, 4,
  ])
  assert_eq(ring_ops([0, 0, 10, 0, 0, 0], 0, 3, false), [
    1, 0, 0, 2, 20, 0, 2, 0, 0,
  ])
  assert_eq(ring_ops([0, 0, 10, 0], 0, 2, false), [1, 0, 0, 2, 20, 0])
  assert_eq(ring_ops([0, 0, 10, 0, 10, 0], 0, 3, true), [])
  assert_eq(ring_ops([0, 0, 0, 0], 0, 2, false), [])
  assert_eq(ring_ops([5, 5], 0, 1, false), [])
}

///|
fn line_ops(line : @core.Line, closed : Bool) -> Array[Double] {
  let body = PrintBody::new()
  body.line(line, closed)
  body.ops
}

///|
test "line: a closed line's repeated last point is left out, short lines dropped" {
  let drawn : Array[Double] = [1, 0, 0, 2, 10, 0, 2, 10, 10, 4]
  assert_eq(line_ops([(0, 0), (10, 0), (10, 10), (0, 0)], true), drawn)
  assert_eq(line_ops([(0, 0), (10, 0), (10, 10)], true), drawn)
  assert_eq(line_ops([(0, 0), (10, 0), (0, 0)], false), [
    1, 0, 0, 2, 10, 0, 2, 0, 0,
  ])
  assert_eq(line_ops([(0, 0), (10, 0), (0, 0)], true), [])
  assert_eq(line_ops([(0, 0), (10, 0)], false), [1, 0, 0, 2, 10, 0])
  assert_eq(line_ops([(0, 0)], false), [])
}

///|
test "pdf_dashes: gaps make dashes, an odd count's last joins the first, long ones draw solid" {
  assert_eq(pdf_dashes([], 1), Some(([], 0)))
  assert_eq(pdf_dashes([0], 1), None)
  assert_eq(pdf_dashes([1, 0], 1), Some(([], 0)))
  assert_eq(pdf_dashes([2, 0], 1), Some(([], 0)))
  assert_eq(pdf_dashes([1, 2], 3), Some(([3, 6], 0)))
  assert_eq(pdf_dashes([1, 0, 1, 2], 1), Some(([1, 0, 1, 2], 0)))
  assert_eq(pdf_dashes([1, 2, 3], 2), Some(([8, 4], 6)))
  assert_eq(pdf_dashes([1, 0, 3], 1), Some(([], 0)))
  let even = Array::make(64, 1.0)
  assert_eq(pdf_dashes(even, 1).map(d => d.0.length()), Some(64))
  assert_eq(pdf_dashes(even + [1, 1], 1), Some(([], 0)))
  // The pattern and its phase must stay under the page's largest number.
  let most = @pdf.MAX_NUMBER
  assert_eq(pdf_dashes([most - 1, 1], 1), Some(([], 0)))
  assert_eq(pdf_dashes([most - 2, 1], 1), Some(([most - 2, 1], 0)))
  assert_eq(pdf_dashes([most / 1000, 1], 1000), Some(([], 0)))
  assert_eq(pdf_dashes([most / 2, 1, most / 2 - 2], 1), Some(([], 0)))
}

///|
test "paint: opaque paths painted alike share their paint, see-through ones do not" {
  let paint : PrintPaint = {
    r: 1,
    g: 0,
    b: 0,
    alpha: 1,
    width: -1,
    cap: 0,
    join: 1,
    dashes: [],
    phase: 0,
  }
  let body = PrintBody::new()
  body.paint(paint)
  body.paint(paint)
  body.paint({ ..paint, alpha: 0.5, })
  body.paint({ ..paint, alpha: 0.5, })
  body.flush()
  assert_eq(body.ops, [6, 1, 0, 0, 1, 0, 6, 1, 0, 0, 0.5, 0, 6, 1, 0, 0, 0.5, 0])
  assert_eq(body.solid, false)
}
