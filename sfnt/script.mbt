///|
/// First and last character of the ranges whose text needs more than a glyph a character in
/// reading order: combining marks, right-to-left and joining scripts, the scripts of South and
/// Southeast Asia that reorder or stack, direction controls and variation selectors.
let shaped_ranges : FixedArray[(Int32, Int32)] = [
  (0x0300, 0x036F),
  (0x0590, 0x08FF),
  (0x0900, 0x0DFF),
  (0x0E00, 0x0FFF),
  (0x1000, 0x109F),
  (0x1780, 0x18AF),
  (0x1AB0, 0x1AFF),
  (0x1DC0, 0x1DFF),
  (0x200C, 0x200F),
  (0x202A, 0x202E),
  (0x2066, 0x2069),
  (0x20D0, 0x20FF),
  (0x3099, 0x309A),
  (0xA800, 0xAAFF),
  (0xFB1D, 0xFDFF),
  (0xFE00, 0xFE0F),
  (0xFE20, 0xFE2F),
  (0xFE70, 0xFEFF),
  (0x10800, 0x10FFF),
  (0x11000, 0x11FFF),
  (0x1E800, 0x1EFFF),
  (0xE0100, 0xE01EF),
]

///|
/// Whether text with the character `code` needs shaping, which this package does not do: such
/// text is not laid out from `Font::glyph` and `Font::advance` alone.
pub fn needs_shaping(code : Int32) -> Bool {
  for range in shaped_ranges {
    if code >= range.0 && code <= range.1 {
      return true
    }
  }
  false
}
