///|
fn text(bytes : Bytes) -> String {
  String::from_array(bytes.to_array().map(b => b.to_int().unsafe_to_char()))
}

///|
/// A page 127 mm (360 points) high.
fn drawn(ops : Array[Double], images~ : Int32 = 0) -> String {
  match @pdf.content(ops, 127.0, images) {
    Ok(c) => text(c.bytes)
    Err(message) => "error: " + message
  }
}

///|
const HEAD : String = "1 0 0 -1 0 360 cm\n"

///|
test "content: an empty page is turned to run from its top-left corner" {
  assert_eq(drawn([]), HEAD)
}

///|
test "content: paths, a fill and a stroke, lengths in points" {
  assert_eq(
    drawn([
      1, 25.4, 12.7, 2, 50.8, 12.7, 3, 50.8, 25.4, 25.4, 38.1, 2.54, 38.1, 4, 6,
      1, 0.5, 0, 1, 0, 5, 2.54, 5.08, 7.62, 10.16, 7, 0, 0, 1, 1, 0.254, 1, 2,
    ]),
    HEAD +
    "72 36 m\n144 36 l\n144 72 72 108 7.2 108 c\nh\n1 0.5 0 rg\nf\n" +
    "7.2 14.4 21.6 28.8 re\n0 0 1 RG\n0.72 w\n1 J\n2 j\nS\n",
  )
  assert_eq(
    drawn([5, 0, 0, 25.4, 25.4, 6, 0, 0, 0, 1, 1]),
    HEAD + "0 0 72 72 re\n0 0 0 rg\nf*\n",
  )
  assert_eq(
    drawn([5, 0, 0, 247.29722222222222, 1, 6, 0, 0, 0, 1, 0]).contains(" 701 "),
    true,
  )
}

///|
test "content: an opacity is set when it changes, and again after a restore" {
  let ops : Array[Double] = []
  let rect = [5.0, 0, 0, 25.4, 25.4]
  for alpha in [0.5, 0.5, 1.0] {
    ops.append(rect)
    ops.append([6, 0, 0, 0, alpha, 0])
  }
  ops.push(9)
  ops.append(rect)
  ops.append([7, 0, 0, 0, 0.2, 25.4, 0, 0])
  ops.push(10)
  ops.append(rect)
  ops.append([7, 0, 0, 0, 0.2, 25.4, 0, 0])
  ops.append(rect)
  ops.append([6, 0, 0, 0, 1, 0])
  let c = @pdf.content(ops, 127.0, 0).unwrap()
  let r = "0 0 72 72 re\n"
  let stroke = "0 0 0 RG\n72 w\n0 J\n0 j\nS\n"
  assert_eq(
    text(c.bytes),
    HEAD +
    r +
    "/F128 gs\n0 0 0 rg\nf\n" +
    r +
    "0 0 0 rg\nf\n" +
    r +
    "/F255 gs\n0 0 0 rg\nf\n" +
    "q\n" +
    r +
    "/S51 gs\n" +
    stroke +
    "Q\n" +
    r +
    "/S51 gs\n" +
    stroke +
    r +
    "/F255 gs\n0 0 0 rg\nf\n",
  )
  assert_eq(c.fill_alphas, [128, 255])
  assert_eq(c.stroke_alphas, [51])
}

///|
test "content: an image is placed upright and opaque; a clip ends its path" {
  assert_eq(
    drawn(
      [5, 0, 0, 25.4, 25.4, 6, 0, 0, 0, 0, 0, 8, 1, 25.4, 50.8, 76.2, 101.6],
      images=2,
    ),
    HEAD +
    "0 0 72 72 re\n/F0 gs\n0 0 0 rg\nf\n/F255 gs\nq\n216 0 0 -288 72 432 cm\n/I1 Do\nQ\n",
  )
  assert_eq(
    drawn([9, 5, 0, 0, 127, 127, 11, 0, 5, 0, 0, 25.4, 25.4, 11, 1, 10]),
    HEAD + "q\n0 0 360 360 re\nW\nn\n0 0 72 72 re\nW*\nn\nQ\n",
  )
}

///|
test "content: refuses what is not a drawing" {
  let rect = [5.0, 0, 0, 1, 1]
  let bad : Array[Array[Double]] = [
    [0],
    [12],
    [1.5],
    [-1],
    [0.0 / 0.0],
    [1, 0],
    [3, 0, 0, 0, 0, 0],
    [6, 0, 0, 0, 1],
    [1, 0, 1.0 / 0.0],
    [1, 0, 2.0e7],
    [2, 0, 0],
    [3, 0, 0, 0, 0, 0, 0],
    [4],
    [6, 0, 0, 0, 1, 0],
    [7, 0, 0, 0, 1, 1, 0, 0],
    [11, 0],
    rect + [6, 1.5, 0, 0, 1, 0],
    rect + [6, 0, -0.1, 0, 1, 0],
    rect + [6, 0, 0, 2, 1, 0],
    rect + [6, 0, 0, 0, 1.1, 0],
    rect + [6, 0, 0, 0, 1, 2],
    rect + [7, 0, 0, 0, 1, -1, 0, 0],
    rect + [7, 0, 0, 0, 1, 1, 3, 0],
    rect + [7, 0, 0, 0, 1, 1, 0, 0.5],
    rect + [7, 0, 0, 2, 1, 1, 0, 0],
    rect + [11, 2],
    [8, 0, 0, 0, 1, 1],
    [8, -1, 0, 0, 1, 1],
    [8, 0.5, 0, 0, 1, 1],
    rect + [8, 0, 0, 0, 1, 1],
    [10],
    [9],
    rect,
    rect + [9],
    [9] + rect + [10],
    [1, 0, 0, 6, 0, 0, 0, 1, 0, 2, 1, 1],
  ]
  for ops in bad {
    assert_true(
      drawn(ops, images=0).has_prefix("error: "),
      msg="\{ops.length()} numbers from \{ops[0]}",
    )
  }
  assert_true(drawn([8, 0, 0, 0, 0, 1], images=1).has_prefix("error: "))
  assert_true(drawn([8, 0, 0, 0, 1, 0], images=1).has_prefix("error: "))
  assert_true(drawn([8, 1, 0, 0, 1, 1], images=1).has_prefix("error: "))
  assert_eq(
    drawn([1, 0, 0, 2, 1, 1]),
    "error: unfinished path or save at the end",
  )
  assert_eq(drawn([9, 9, 12]), "error: operation 2: unknown or cut short")
  assert_eq(
    drawn([1, 0, 0, 2, 0.0 / 0.0, 1]),
    "error: operation 3: invalid number",
  )
  assert_eq(drawn([9, 10, 10]), "error: operation 2: invalid")
  let deep : Array[Double] = Array::make(@pdf.MAX_SAVES, 9.0)
  assert_true(
    @pdf.content(deep + Array::make(@pdf.MAX_SAVES, 10.0), 100.0, 0) is Ok(_),
  )
  assert_true(@pdf.content([9.0] + deep, 100.0, 0) is Err(_))
  for height in [0.0, -1.0, 0.0 / 0.0, 2.0e7] {
    assert_true(@pdf.content([], height, 0) is Err("invalid page height"))
  }
}

///|
/// The file `frame` and `streams` make.
fn joined(frame : @pdf.Frame, streams : Array[String]) -> String {
  let whole = text(frame.bytes)
  let parts = StringBuilder()
  let mut from = 0
  for i, at in frame.splits {
    parts.write_string(whole.unsafe_substring(start=from, end=at))
    parts.write_string(streams[i])
    from = at
  }
  parts.write_string(whole.unsafe_substring(start=from, end=whole.length()))
  parts.to_string()
}

///|
test "document: a page of content alone" {
  let c = @pdf.content([], 100.0, 0).unwrap()
  let frame = @pdf.document(210.0, 297.0, c, 5L, false, []).unwrap()
  assert_eq(frame.splits.length(), 1)
  assert_eq(
    joined(frame, ["hello"]),
    "%PDF-1.4\n%\u{E2}\u{E2}\u{E2}\u{E2}\n" +
    "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n" +
    "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n" +
    "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.275591 841.889764 ] /Group << /S /Transparency /CS /DeviceRGB >> /Contents 4 0 R /Resources << >> >>\nendobj\n" +
    "4 0 obj\n<< /Length 5 >>\nstream\nhello\nendstream\nendobj\n" +
    "5 0 obj\n<< /Producer (mbt-map) >>\nendobj\n" +
    "xref\n0 6\n0000000000 65535 f \n0000000015 00000 n \n0000000064 00000 n \n0000000121 00000 n \n0000000285 00000 n \n0000000339 00000 n \n" +
    "trailer\n<< /Size 6 /Root 1 0 R /Info 5 0 R >>\nstartxref\n380\n%%EOF\n",
  )
}

///|
test "document: images, opacities, a title and a date; the table points at every object" {
  let ops : Array[Double] = [
    5, 0, 0, 1, 1, 6, 0, 0, 0, 0.5, 0, 5, 0, 0, 1, 1, 7, 0, 0, 0, 0.2, 1, 0, 0, 8,
    0, 0, 0, 1, 1, 8, 2, 0, 0, 1, 1,
  ]
  let c = @pdf.content(ops, 420.0, 3).unwrap()
  let images : Array[@pdf.Image] = [
    { width: 2, height: 1, kind: Rgb, length: 6L, mask: 1, },
    { width: 2, height: 1, kind: Gray, length: 2L, mask: -1, },
    { width: 640, height: 480, kind: Jpeg, length: 4L, mask: -1, },
  ]
  let frame = @pdf.document(
    297.0,
    420.0,
    c,
    7L,
    true,
    images,
    title="地図 A",
    date="D:20261206093000Z",
  ).unwrap()
  let streams = ["content", "rgbrgb", "aa", "JPEG"]
  let file = joined(frame, streams)
  assert_true(
    file.contains(
      "/XObject << /I0 6 0 R /I1 7 0 R /I2 8 0 R >> /ExtGState << /F128 << /ca 0.501961 >> /F255 << /ca 1 >> /S51 << /CA 0.2 >> >> ",
    ),
  )
  assert_true(
    file.contains(
      "4 0 obj\n<< /Filter /FlateDecode /Length 7 >>\nstream\ncontent\nendstream\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "5 0 obj\n<< /Producer (mbt-map) /Title <FEFF573056F300200041> /CreationDate (D:20261206093000Z) >>\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "6 0 obj\n<< /Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /SMask 7 0 R /Length 6 >>\nstream\nrgbrgb\nendstream\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "7 0 obj\n<< /Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode /Length 2 >>\nstream\naa\nendstream\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "8 0 obj\n<< /Type /XObject /Subtype /Image /Width 640 /Height 480 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length 4 >>\nstream\nJPEG\nendstream\nendobj\n",
    ),
  )
  let table = file.find("xref\n0 9\n").unwrap()
  assert_true(file.has_suffix("startxref\n\{table}\n%%EOF\n"))
  for n in 1..<9 {
    let entry = table + 9 + 20 * n
    let digits = file.unsafe_substring(start=entry, end=entry + 10)
    let mut offset = 0
    for d in digits {
      offset = offset * 10 + (d.to_int() - '0'.to_int())
    }
    assert_true(
      file.unsafe_substring(start=offset, end=offset + 8) == "\{n} 0 obj\n",
      msg="object \{n}",
    )
    assert_eq(
      file.unsafe_substring(start=entry + 10, end=entry + 20),
      " 00000 n \n",
    )
  }
}

///|
test "document: refuses pages, lengths, images, titles and dates it cannot write" {
  let c = @pdf.content([], 100.0, 0).unwrap()
  let image : @pdf.Image = {
    width: 1,
    height: 1,
    kind: Rgb,
    length: 3L,
    mask: -1,
  }
  let gray : @pdf.Image = { ..image, kind: Gray, }
  let refused = (r : Result[@pdf.Frame, String], why : String) => {
    assert_true(r is Err(m) && m == why, msg=why)
  }
  for size in [(0.5, 100.0), (100.0, 5081.0), (0.0 / 0.0, 100.0), (100.0, -1.0)] {
    refused(
      @pdf.document(size.0, size.1, c, 0L, false, []),
      "invalid page size",
    )
  }
  refused(
    @pdf.document(100.0, 100.0, c, -1L, false, []),
    "invalid content length",
  )
  refused(
    @pdf.document(100.0, 100.0, c, @pdf.MAX_FILE_BYTES + 1L, false, []),
    "invalid content length",
  )
  refused(
    @pdf.document(
      100.0,
      100.0,
      c,
      0L,
      false,
      [],
      title=String::make(@pdf.MAX_TITLE + 1, 'a'),
    ),
    "title too long",
  )
  refused(
    @pdf.document(100.0, 100.0, c, 0L, false, [], date="2026-12-06"),
    "invalid date",
  )
  let bad : Array[Array[@pdf.Image]] = [
    [{ ..image, width: 0, }],
    [{ ..image, height: @pdf.MAX_IMAGE_SIDE + 1, }],
    [{ ..image, length: -1L, }],
    [{ ..image, length: @pdf.MAX_FILE_BYTES + 1L, }],
    [{ ..image, mask: 0, }],
    [{ ..image, mask: 1, }],
    [{ ..image, mask: -2, }],
    [{ ..image, mask: 1, }, image],
    [{ ..image, mask: 1, }, { ..gray, mask: 2, }, gray],
  ]
  for images in bad {
    refused(
      @pdf.document(100.0, 100.0, c, 0L, false, images),
      "image 0: invalid",
    )
  }
  refused(
    @pdf.document(
      100.0,
      100.0,
      c,
      0L,
      false,
      Array::make(@pdf.MAX_IMAGES + 1, image),
    ),
    "too many images",
  )
  refused(
    @pdf.document(100.0, 100.0, c, @pdf.MAX_FILE_BYTES, false, [
      { ..image, length: @pdf.MAX_FILE_BYTES, },
    ]),
    "file too large",
  )
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, [{ ..image, mask: 1, }, gray])
    is Ok(_),
  )
}
