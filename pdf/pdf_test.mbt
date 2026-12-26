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

///|
test "content: text in the font's glyphs, turned upright, with its color and opacity" {
  assert_eq(
    drawn([12, 2.54, 25.4, 50.8, 1, 0, 0.5, 1, 3, 1, 255, 65535]),
    HEAD +
    "1 0 0.5 rg\nBT\n/T0 7.2 Tf\n1 0 0 -1 72 144 Tm\n<000100FFFFFF> Tj\nET\n",
  )
  let c = @pdf.content(
    [12, 2.54, 0, 0, 0, 0, 0, 0.5, 2, 7, 9, 12, 1, 0, 0, 0, 0, 0, 0.5, 1, 9],
    127.0,
    0,
    glyph=g => g - 7,
  ).unwrap()
  assert_eq(c.text, true)
  assert_eq(c.fill_alphas, [128])
  assert_eq(
    text(c.bytes),
    HEAD +
    "/F128 gs\n0 0 0 rg\nBT\n/T0 7.2 Tf\n1 0 0 -1 0 0 Tm\n<00000002> Tj\nET\n" +
    "0 0 0 rg\nBT\n/T0 2.834646 Tf\n1 0 0 -1 0 0 Tm\n<0002> Tj\nET\n",
  )
  assert_eq(@pdf.content([], 127.0, 0).unwrap().text, false)
}

///|
test "content: refuses text it cannot write" {
  let text = (numbers : Array[Double]) => drawn([12, ..numbers])
  let wrong = "error: operation 0: invalid"
  assert_eq(text([0, 0, 0, 0, 0, 0, 1, 1, 5]), wrong)
  assert_eq(text([1, 0, 0, 2, 0, 0, 1, 1, 5]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1.5, 1, 5]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 0]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 1.5, 5, 6]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 2, 5]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 4097, ..Array::make(4097, 5.0)]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 1, 65536]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 1, 5.5]), wrong)
  assert_eq(text([1, 0, 0, 0, 0, 0, 1, 1, -1]), wrong)
  assert_eq(
    text([1, 0, 0, 0, 0, 0, 1]),
    "error: operation 0: unknown or cut short",
  )
  assert_eq(
    drawn([1, 0, 0, 12, 1, 0, 0, 0, 0, 0, 1, 1, 5]),
    "error: operation 3: invalid",
  )
  // A glyph the page's font does not hold.
  let unknown = @pdf.content([12, 1, 0, 0, 0, 0, 0, 1, 1, 5], 127.0, 0, glyph=_ => {
    -1
  })
  assert_true(unknown is Err("operation 0: invalid"))
  assert_true(
    text([1, 0, 0, 0, 0, 0, 1, 4096, ..Array::make(4096, 5.0)]).has_prefix(HEAD),
  )
}

///|
test "text_glyphs: every text's glyphs in order, up to what is not a drawing" {
  assert_eq(@pdf.text_glyphs([]), [])
  assert_eq(
    @pdf.text_glyphs([
      5, 0, 0, 1, 1, 6, 0, 0, 0, 1, 0, 12, 1, 0, 0, 0, 0, 0, 1, 2, 9, 7, 9, 10, 12,
      1, 0, 0, 0, 0, 0, 1, 1, 9,
    ]),
    [9, 7, 9],
  )
  assert_eq(@pdf.text_glyphs([12, 1, 0, 0, 0, 0, 0, 1, 2, 9, 70000, 8, 5]), [9])
  assert_eq(@pdf.text_glyphs([12, 1, 0, 0, 0, 0, 0, 1, 3, 9, 7]), [])
  assert_eq(@pdf.text_glyphs([12, 1, 0, 0, 0, 0, 0, 1, 0, 12]), [])
  assert_eq(@pdf.text_glyphs([12, 1, 0, 0, 0, 0, 0, 1]), [])
}

///|
fn a_font() -> @pdf.EmbeddedFont {
  {
    name: "Test-Font1",
    flags: 4,
    bbox: (-50, -200, 900, 800),
    italic_angle: -12.5,
    ascent: 800,
    descent: -200,
    cap_height: 700,
    widths: [500, 600, 1000],
    unicode: [0, 0x41, 0x1F600],
    length: 3L,
    raw_length: 40L,
  }
}

///|
test "document: a font for the page's text, with the characters of its glyphs" {
  let c = @pdf.content([12, 1, 0, 0, 0, 0, 0, 1, 1, 1], 100.0, 1).unwrap()
  let image : @pdf.Image = {
    width: 1,
    height: 1,
    kind: Rgb,
    length: 2L,
    mask: -1,
  }
  let frame = @pdf.document(100.0, 100.0, c, 1L, false, [image], font=a_font()).unwrap()
  assert_eq(frame.splits.length(), 3)
  let file = joined(frame, ["C", "II", "FFF"])
  assert_true(
    file.contains("/XObject << /I0 6 0 R >> /Font << /T0 7 0 R >> >> >>"),
  )
  let name = "/AWRDIA+Test-Font1"
  assert_true(
    file.contains(
      "7 0 obj\n<< /Type /Font /Subtype /Type0 /BaseFont \{name} /Encoding /Identity-H /DescendantFonts [8 0 R ] /ToUnicode 10 0 R >>\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "8 0 obj\n<< /Type /Font /Subtype /CIDFontType2 /BaseFont \{name} /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor 9 0 R /CIDToGIDMap /Identity /W [0 [500 600 1000 ]] >>\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "9 0 obj\n<< /Type /FontDescriptor /FontName \{name} /Flags 4 /FontBBox [-50 -200 900 800 ] /ItalicAngle -12.5 /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile2 11 0 R >>\nendobj\n",
    ),
  )
  assert_true(
    file.contains(
      "2 beginbfchar\n<0001> <0041>\n<0002> <D83DDE00>\nendbfchar\nendcmap\n",
    ),
  )
  assert_true(
    file.contains(
      "11 0 obj\n<< /Filter /FlateDecode /Length1 40 /Length 3 >>\nstream\nFFF\nendstream\nendobj\nxref\n0 12\n",
    ),
  )
  // The character map's stream is as long as it says, and every object is where the table says.
  let cmap = file.find("10 0 obj\n<< /Length ").unwrap() + 20
  let length = file.find(" >>\nstream\n/CIDInit").unwrap()
  let mut n = 0
  for c in file[cmap:length] {
    n = n * 10 + (c.to_int() - '0')
  }
  assert_eq(
    file.find("endstream\nendobj\n11 0 obj").unwrap() - (length + 11),
    n,
  )
  let table = file.find("xref\n").unwrap()
  for i in 1..<12 {
    let row = table + 10 + 20 * i
    let mut offset = 0
    for c in file[row:row + 10] {
      offset = offset * 10 + (c.to_int() - '0')
    }
    assert_true(file[offset:].has_prefix("\{i} 0 obj\n"))
  }
}

///|
test "document: the characters of many glyphs come in blocks of a hundred" {
  let c = @pdf.content([], 100.0, 0).unwrap()
  let font = {
    ..a_font(),
    widths: Array::make(251, 500),
    unicode: Array::makei(251, i => i),
  }
  let file = joined(
    @pdf.document(100.0, 100.0, c, 0L, false, [], font~).unwrap(),
    ["", ""],
  )
  assert_true(file.contains("100 beginbfchar\n<0001> <0001>\n"))
  assert_true(
    file.contains("<0064> <0064>\nendbfchar\n100 beginbfchar\n<0065>"),
  )
  assert_true(file.contains("endbfchar\n50 beginbfchar\n<00C9> <00C9>\n"))
  assert_true(file.contains("<00FA> <00FA>\nendbfchar\nendcmap"))
}

///|
test "document: refuses text without a font, and fonts it cannot write" {
  let c = @pdf.content([12, 1, 0, 0, 0, 0, 0, 1, 1, 1], 100.0, 0).unwrap()
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, []) is Err("text without a font"),
  )
  let refused = (font : @pdf.EmbeddedFont) => {
    @pdf.document(100.0, 100.0, c, 0L, false, [], font~) is Err("invalid font")
  }
  let f = a_font()
  assert_false(refused(f))
  assert_true(refused({ ..f, name: "", }))
  assert_true(refused({ ..f, name: "A B", }))
  assert_true(refused({ ..f, name: "(x)", }))
  assert_true(refused({ ..f, name: String::make(64, 'a'), }))
  assert_false(refused({ ..f, name: String::make(63, 'z'), }))
  assert_true(refused({ ..f, widths: [], unicode: [], }))
  assert_true(refused({ ..f, widths: [500, 600], }))
  assert_true(refused({ ..f, widths: [500, -1, 0], }))
  assert_true(refused({ ..f, widths: [500, 100_001, 0], }))
  assert_true(refused({ ..f, unicode: [0, 0xD800, 0], }))
  assert_true(refused({ ..f, unicode: [0, 0x110000, 0], }))
  assert_true(refused({ ..f, unicode: [0, -1, 0], }))
  assert_true(refused({ ..f, bbox: (0, 0, 0, 100_001), }))
  assert_true(refused({ ..f, bbox: (-100_001, 0, 0, 0), }))
  assert_true(refused({ ..f, ascent: 100_001, }))
  assert_true(refused({ ..f, descent: -100_001, }))
  assert_true(refused({ ..f, cap_height: 100_001, }))
  assert_true(refused({ ..f, italic_angle: 0.0 / 0.0, }))
  assert_true(refused({ ..f, flags: -1, }))
  assert_true(refused({ ..f, length: -1L, }))
  assert_true(refused({ ..f, raw_length: 10_000_000_000L, }))
  assert_true(
    refused({
      ..f,
      widths: Array::make(65536, 0),
      unicode: Array::make(65536, 0),
    }),
  )
}

///|
test "content: a transform sets the units of lengths until its save is restored" {
  assert_eq(
    drawn([
      9, 13, 2, 0, 0, 2, 25.4, 0, 9, 13, 1, 0, 0, -1, 0, 4, 1, 1, 1, 2, 2, 2, 7,
      0, 0, 0, 1, 0.5, 0, 0, 10, 10, 1, 1, 1, 2, 2, 1, 7, 0, 0, 0, 1, 0.254, 0, 0,
    ]),
    HEAD +
    "q\n5.669291 0 0 5.669291 72 0 cm\nq\n1 0 0 -1 0 4 cm\n1 1 m\n2 2 l\n0 0 0 RG\n0.5 w\n0 J\n0 j\nS\nQ\n" +
    "Q\n2.834646 2.834646 m\n5.669291 2.834646 l\n/S255 gs\n0 0 0 RG\n0.72 w\n0 J\n0 j\nS\n",
  )
}

///|
test "content: dashes and a miter limit in the units in force, then a solid line" {
  assert_eq(
    drawn([
      14, 2.54, 3, 25.4, 0, 12.7, 15, 4, 9, 13, 1, 0, 0, 1, 0, 0, 14, 1, 2, 3, 0,
      10, 14, 0, 0,
    ]),
    HEAD +
    "[72 0 36 ] 7.2 d\n4 M\nq\n2.834646 0 0 2.834646 0 0 cm\n[3 0 ] 1 d\nQ\n[] 0 d\n",
  )
  assert_eq(
    @pdf.text_glyphs([14, 0, 2, 12, 1, 12, 1, 0, 0, 0, 0, 0, 1, 1, 5]),
    [5],
  )
  // Dash counts `content` refuses end the walk as they end the list there.
  let text = [12.0, 1, 0, 0, 0, 0, 0, 1, 1, 5]
  assert_eq(@pdf.text_glyphs([14.0, 0, 1.5, 12, 1] + text), [])
  assert_eq(@pdf.text_glyphs([14.0, 0, 65] + text), [])
}

///|
test "content: refuses transforms, dashes and miter limits it cannot write" {
  let rect = [5.0, 0, 0, 1, 1]
  let bad : Array[Array[Double]] = [
    [13, 1, 0, 0, 1, 0, 0],
    [9, 13, 1, 2, 2, 4, 0, 0, 10],
    [9] + rect + [13, 1, 0, 0, 1, 0, 0, 6, 0, 0, 0, 1, 0, 10],
    [14, -1, 0],
    [14, 0, -1],
    [14, 0, 1.5, 1, 1],
    [14, 0, 65] + Array::make(65, 1.0),
    [14, 0, 2, 1],
    [14, 0, 2, 0, 0],
    [14, 0, 2, 1, -1],
    [14, 0, 1, 0.0 / 0.0],
    rect + [14, 0, 0],
    [15, 0.5],
    rect + [15, 2],
  ]
  for ops in bad {
    assert_true(
      drawn(ops).has_prefix("error: "),
      msg="\{ops.length()} numbers from \{ops[0]}",
    )
  }
  assert_true(drawn([14, 0, 64] + Array::make(64, 1.0)).has_prefix(HEAD + "["))
}

///|
test "content: strokes take every cap and join, a zero width and their own color; a line may follow a rectangle" {
  let rect = [5.0, 0, 0, 25.4, 25.4]
  assert_eq(
    drawn(rect + [2, 50.8, 0, 7, 0.2, 0.4, 0.6, 1, 0, 2, 1]),
    HEAD + "0 0 72 72 re\n144 0 l\n0.2 0.4 0.6 RG\n0 w\n2 J\n1 j\nS\n",
  )
  assert_eq(
    drawn(rect + [7, 0, 0, 0, 1, 0, 0, 2]),
    HEAD + "0 0 72 72 re\n0 0 0 RG\n0 w\n0 J\n2 j\nS\n",
  )
}

///|
test "content: only whole codes from 1 to 15 are operations; a path or point ends where its paint does" {
  let rect = [5.0, 0, 0, 1, 1]
  let stroke = [7.0, 0, 0, 0, 1, 1, 0, 0]
  let bad : Array[Array[Double]] = [
    [0, 0, 0],
    [-1, 0, 0],
    [1.5, 0, 0],
    [16, 0, 0],
    rect + [7, 1.5, 0, 0, 1, 1, 0, 0],
    rect + [7, 0, 1.5, 0, 1, 1, 0, 0],
    rect + stroke + [2, 1, 1],
    rect + [11, 0, 2, 1, 1],
    rect + [9, 6, 0, 0, 0, 1, 0, 10],
  ]
  for ops in bad {
    assert_true(
      drawn(ops).has_prefix("error: "),
      msg="\{ops.length()} numbers from \{ops[0]}",
    )
  }
}

///|
test "content: saves nest 24 deep, no deeper" {
  let nested = (depth : Int32) => {
    @pdf.content(Array::make(depth, 9.0) + Array::make(depth, 10.0), 100.0, 0)
  }
  assert_true(nested(24) is Ok(_))
  assert_true(nested(25) is Err("operation 24: invalid"))
}

///|
test "content: a restore forgets the opacity, so the next paint sets it even to zero" {
  let rect = [5.0, 0, 0, 25.4, 25.4]
  let fill = [6.0, 0, 0, 0, 0, 0]
  let stroke = [7.0, 0, 0, 0, 0, 25.4, 0, 0]
  assert_eq(
    drawn(rect + fill + [9, 10] + rect + fill),
    HEAD +
    "0 0 72 72 re\n/F0 gs\n0 0 0 rg\nf\nq\nQ\n0 0 72 72 re\n/F0 gs\n0 0 0 rg\nf\n",
  )
  let s = "0 0 0 RG\n72 w\n0 J\n0 j\nS\n"
  assert_eq(
    drawn(rect + stroke + [9, 10] + rect + stroke),
    HEAD + "0 0 72 72 re\n/S0 gs\n" + s + "q\nQ\n0 0 72 72 re\n/S0 gs\n" + s,
  )
}

///|
test "content: a shear is a transform; a dash may not be negative; a miter limit may be 1" {
  assert_eq(
    drawn([9, 13, 1, 0, 1, 1, 0, 0, 10]),
    HEAD + "q\n2.834646 0 2.834646 2.834646 0 0 cm\nQ\n",
  )
  assert_true(drawn([14, 0, 2, 2, -1]).has_prefix("error: "))
  assert_eq(drawn([15, 1]), HEAD + "1 M\n")
}

///|
test "content: text glyphs run from 0 to 65535; its green and blue are checked" {
  let text = (numbers : Array[Double]) => drawn([12, ..numbers])
  assert_eq(
    text([1, 0, 0, 0, 0, 0, 1, 2, 0, 65535]),
    HEAD + "0 0 0 rg\nBT\n/T0 2.834646 Tf\n1 0 0 -1 0 0 Tm\n<0000FFFF> Tj\nET\n",
  )
  assert_true(text([1, 0, 0, 0, 2, 0, 1, 1, 5]).has_prefix("error: "))
  assert_true(text([1, 0, 0, 0, 0, 2, 1, 1, 5]).has_prefix("error: "))
}

///|
test "text_glyphs: walks past other operations, dash lists up to 64 and texts up to 4096 glyphs" {
  let text = [12.0, 1, 0, 0, 0, 0, 0, 1, 2, 0, 65535]
  assert_eq(@pdf.text_glyphs([1.0, 0, 0] + text), [0, 65535])
  assert_eq(@pdf.text_glyphs([14.0, 0, 0] + text), [0, 65535])
  assert_eq(@pdf.text_glyphs([14.0, 0, 64] + Array::make(64, 1.0) + text), [
    0, 65535,
  ])
  assert_eq(@pdf.text_glyphs([14.0, 0, 65] + Array::make(65, 1.0) + text), [])
  // What is not an operation ends the walk, whatever could follow it.
  for prefix in [[0.0, 0, 0], [-1.0, 0, 0], [1.5, 0, 0], [16.0, 0, 0]] {
    assert_eq(@pdf.text_glyphs(prefix + text), [], msg="\{prefix[0]}")
  }
  let many = @pdf.text_glyphs(
    [12.0, 1, 0, 0, 0, 0, 0, 1, 4096] + Array::make(4096, 3.0),
  )
  assert_eq(many.length(), 4096)
  assert_eq(
    @pdf.text_glyphs([12.0, 1, 0, 0, 0, 0, 0, 1, 4097] + Array::make(4097, 3.0)),
    [],
  )
}

///|
test "document: takes pages, images, masks, titles and files at their limits" {
  let c = @pdf.content([], 100.0, 0).unwrap()
  let image : @pdf.Image = {
    width: 1,
    height: 1,
    kind: Rgb,
    length: 0L,
    mask: -1,
  }
  let gray : @pdf.Image = { ..image, kind: Gray, }
  for size in [(1.0, 5080.0), (5080.0, 1.0)] {
    assert_true(@pdf.document(size.0, size.1, c, 0L, false, []) is Ok(_))
  }
  let side = 1 << 20
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, [
      { ..image, width: side, height: side, },
    ])
    is Ok(_),
  )
  for bad in [{ ..image, width: side + 1, }, { ..image, height: 0, }] {
    assert_true(
      @pdf.document(100.0, 100.0, c, 0L, false, [bad])
      is Err("image 0: invalid"),
    )
  }
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, Array::make(4096, image)) is Ok(_),
  )
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, Array::make(4097, image))
    is Err("too many images"),
  )
  let masked = joined(
    @pdf.document(100.0, 100.0, c, 0L, false, [gray, { ..image, mask: 0, }]).unwrap(),
    ["", "", ""],
  )
  assert_true(masked.contains("/FlateDecode /SMask 6 0 R /Length 0 >>"))
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, [], title=String::make(1000, 'a'))
    is Ok(_),
  )
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, [], title=String::make(1001, 'a'))
    is Err("title too long"),
  )
  // The table may start at the last offset ten digits hold, and not one byte after.
  let ten = 1_000_000_000L
  let file = text(@pdf.document(100.0, 100.0, c, ten, false, []).unwrap().bytes)
  let at = file.find("startxref\n").unwrap() + 10
  let mut table = 0L
  for d in file[at:file.length() - 7] {
    table = table * 10L + (d.to_int() - '0').to_int64()
  }
  let longest = 9_999_999_999L - (table - ten)
  assert_true(
    @pdf.document(100.0, 100.0, c, longest, false, []) is Ok(frame) &&
    text(frame.bytes).contains("\n9999999999\n%%EOF"),
  )
  assert_true(
    @pdf.document(100.0, 100.0, c, longest + 1L, false, [])
    is Err("file too large"),
  )
}

///|
test "document: opacities of strokes alone, or of one fill, are declared" {
  let declared = (ops : Array[Double]) => {
    let c = @pdf.content(ops, 100.0, 0).unwrap()
    text(@pdf.document(100.0, 100.0, c, 0L, false, []).unwrap().bytes).contains(
      "/ExtGState",
    )
  }
  assert_true(declared([5, 0, 0, 1, 1, 7, 0, 0, 0, 0.5, 1, 0, 0]))
  assert_true(declared([5, 0, 0, 1, 1, 6, 0, 0, 0, 0.5, 0]))
  assert_false(declared([]))
}

///|
test "document: takes fonts at the edges of their names, metrics, glyphs and characters" {
  let c = @pdf.content([12, 1, 0, 0, 0, 0, 0, 1, 1, 1], 100.0, 0).unwrap()
  let taken = (font : @pdf.EmbeddedFont) => {
    @pdf.document(100.0, 100.0, c, 0L, false, [], font~) is Ok(_)
  }
  let f = a_font()
  assert_true(taken({ ..f, name: "A", }))
  assert_true(taken({ ..f, widths: [0], unicode: [0], }))
  assert_true(taken({ ..f, widths: [100_000, 0, 0], }))
  assert_true(
    taken({
      ..f,
      widths: Array::make(65535, 0),
      unicode: Array::make(65535, 0),
    }),
  )
  assert_true(taken({ ..f, unicode: [0x10FFFF, 0xE000, 0xD7FF], }))
  assert_true(taken({ ..f, bbox: (-100_000, -100_000, 100_000, 100_000), }))
  assert_true(taken({ ..f, flags: 0, length: 0L, raw_length: 0L, }))
  assert_true(taken({ ..f, raw_length: 9_999_999_999L, }))
  let font = { ..f, length: 9_999_999_999L, }
  assert_true(
    @pdf.document(100.0, 100.0, c, 0L, false, [], font~)
    is Err("file too large"),
  )
  assert_false(taken({ ..f, unicode: [0, 0xDFFF, 0], }))
  assert_false(taken({ ..f, length: 10_000_000_000L, }))
  assert_false(taken({ ..f, raw_length: -1L, }))
  let mapped = text(
    @pdf.document(100.0, 100.0, c, 0L, false, [], font={
      ..f,
      unicode: [0, 0x10000, 0xFFFF],
    }).unwrap().bytes,
  )
  assert_true(mapped.contains("<0001> <D800DC00>\n<0002> <FFFF>\n"))
}
