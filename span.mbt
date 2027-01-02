///|
/// 1-based source location span referencing a file and inclusive-start / exclusive-end coordinates.
#derive(Eq, Debug)
pub(all) struct SourceSpan {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
priv struct SpanMetrics {
  start : Int32
  end : Int32
  width : Int32
  attach : Int32
}

///|
/// Constructs a `SourceSpan`, clamping line/column numbers to at least 1.
/// When `end_col` is omitted on a single-line span, it defaults to `start_col + 1`.
/// Passing an explicit `end_col` equal to `start_col` produces a zero-width insertion span.
pub fn SourceSpan::new(
  file : String,
  start_line : Int32,
  start_col : Int32,
  end_line? : Int32,
  end_col? : Int32,
) -> SourceSpan {
  let sl = if start_line < 1 { 1 } else { start_line }
  let sc = if start_col < 1 { 1 } else { start_col }
  let el = match end_line {
    None => sl
    Some(raw_el) => if raw_el < sl { sl } else { raw_el }
  }
  let ec = match end_col {
    None => if el == sl { if sc < 2147483647 { sc + 1 } else { sc } } else { 1 }
    Some(raw_ec) =>
      if el == sl {
        if raw_ec < sc {
          sc
        } else {
          raw_ec
        }
      } else if raw_ec < 1 {
        1
      } else {
        raw_ec
      }
  }
  { file, start_line: sl, start_col: sc, end_line: el, end_col: ec, }
}

///|
/// Constructs a single-column point span at `(line, col)`.
pub fn SourceSpan::point(
  file : String,
  line : Int32,
  col : Int32,
) -> SourceSpan {
  SourceSpan::new(file, line, col)
}

///|
/// Constructs a zero-width insertion span at `(line, col)` where `end_col == start_col`.
pub fn SourceSpan::insert(
  file : String,
  line : Int32,
  col : Int32,
) -> SourceSpan {
  let sl = if line < 1 { 1 } else { line }
  let sc = if col < 1 { 1 } else { col }
  SourceSpan::new(file, sl, sc, end_line=sl, end_col=sc)
}

///|
/// Returns `true` when this span crosses more than one source line.
pub fn SourceSpan::is_multiline(self : SourceSpan) -> Bool {
  self.end_line > self.start_line
}

///|
/// Returns `true` when this span starts and ends on the same line.
pub fn SourceSpan::is_single_line(self : SourceSpan) -> Bool {
  self.end_line == self.start_line
}

///|
/// Returns the minimal span covering both `self` and `other` (preserving `self.file`).
pub fn SourceSpan::cover(self : SourceSpan, other : SourceSpan) -> SourceSpan {
  let (sl, sc) = if other.start_line < self.start_line ||
    (other.start_line == self.start_line && other.start_col < self.start_col) {
    (other.start_line, other.start_col)
  } else {
    (self.start_line, self.start_col)
  }
  let (el, ec) = if other.end_line > self.end_line ||
    (other.end_line == self.end_line && other.end_col > self.end_col) {
    (other.end_line, other.end_col)
  } else {
    (self.end_line, self.end_col)
  }
  SourceSpan::new(self.file, sl, sc, end_line=el, end_col=ec)
}

///|
fn span_json_entries(span : SourceSpan) -> Array[(String, Json)] {
  [
    ("file", Json::string(span.file)),
    ("start_line", Json::number(span.start_line.to_double())),
    ("start_col", Json::number(span.start_col.to_double())),
    ("end_line", Json::number(span.end_line.to_double())),
    ("end_col", Json::number(span.end_col.to_double())),
  ]
}

///|
pub impl ToJson for SourceSpan with fn to_json(self) {
  Json::object(Map(span_json_entries(self)))
}

///|
pub extend SourceSpan with ToJson::{to_json}

///|
priv struct CachedFile {
  lines : Array[String]
  line_starts : Array[Int32]
  total_len : Int32
}

///|
/// In-memory cache of source file lines and UTF-16 line-start indices used for
/// diagnostic snippet rendering and offset-to-span conversion.
struct SourceCache {
  files : Map[String, CachedFile]
}

///|
/// Creates an empty `SourceCache`.
pub fn SourceCache::new() -> SourceCache {
  { files: Map([]), }
}

///|
/// Registers or replaces the text content for `path` (supports LF, CRLF, and CR).
pub fn SourceCache::add_file(
  self : SourceCache,
  path : String,
  content : String,
) -> Unit {
  let lines : Array[String] = []
  let line_starts : Array[Int32] = [0]
  let n = content.length()
  let mut line_start : Int32 = 0
  let mut i : Int32 = 0
  while i < n {
    let cu = content.code_unit_at(i).to_int()
    if cu == 0x0a {
      lines.push(content.clamped_view(start=line_start, end=i).to_owned())
      i += 1
      line_start = i
      line_starts.push(line_start)
    } else if cu == 0x0d {
      lines.push(content.clamped_view(start=line_start, end=i).to_owned())
      if i + 1 < n && content.code_unit_at(i + 1).to_int() == 0x0a {
        i += 2
      } else {
        i += 1
      }
      line_start = i
      line_starts.push(line_start)
    } else {
      i += 1
    }
  }
  lines.push(content.clamped_view(start=line_start, end=n).to_owned())
  self.files[path] = { lines, line_starts, total_len: n, }
}

///|
/// Returns `true` when `path` is loaded in this cache.
pub fn SourceCache::has_file(self : SourceCache, path : String) -> Bool {
  self.files.contains(path)
}

///|
/// Returns the number of lines in `path`, or `0` if not loaded.
pub fn SourceCache::line_count(self : SourceCache, path : String) -> Int32 {
  match self.files.get(path) {
    Some(cf) => cf.lines.length()
    None => 0
  }
}

///|
/// Returns the 1-based source line at `line` for `path`, if loaded.
pub fn SourceCache::line_at(
  self : SourceCache,
  path : String,
  line : Int32,
) -> String? {
  guard line >= 1 else { return None }
  match self.files.get(path) {
    Some(cf) => {
      let idx = line - 1
      if idx >= 0 && idx < cf.lines.length() {
        Some(cf.lines[idx])
      } else {
        None
      }
    }
    None => None
  }
}

///|
fn offset_to_line_col_1based(cf : CachedFile, offset : Int32) -> (Int32, Int32) {
  let clamped = if offset < 0 {
    0
  } else if offset > cf.total_len {
    cf.total_len
  } else {
    offset
  }
  let mut lo : Int32 = 0
  let mut hi : Int32 = cf.line_starts.length() - 1
  let mut best : Int32 = 0
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    if cf.line_starts[mid] <= clamped {
      best = mid
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  let line_len = cf.lines[best].length()
  let raw_col = clamped - cf.line_starts[best]
  let col_0 = if raw_col > line_len { line_len } else { raw_col }
  (best + 1, col_0 + 1)
}

///|
/// Converts a 0-based UTF-16 code-unit range `[start_offset, end_offset)` in `path`
/// into a 1-based `SourceSpan`. Returns a zero-width insertion span when
/// `end_offset <= start_offset`, and falls back to a point span at `1:1` if `path`
/// is not loaded in the cache.
pub fn SourceCache::span_from_offsets(
  self : SourceCache,
  path : String,
  start_offset : Int32,
  end_offset : Int32,
) -> SourceSpan {
  match self.files.get(path) {
    None => SourceSpan::point(path, 1, 1)
    Some(cf) => {
      let s_off = if start_offset < 0 { 0 } else { start_offset }
      let e_off = if end_offset < s_off { s_off } else { end_offset }
      let (sl, sc) = offset_to_line_col_1based(cf, s_off)
      if e_off == s_off {
        SourceSpan::insert(path, sl, sc)
      } else {
        let (el, ec) = offset_to_line_col_1based(cf, e_off)
        SourceSpan::new(path, sl, sc, end_line=el, end_col=ec)
      }
    }
  }
}

///|
fn clamp_utf16_start(s : String, raw_idx : Int32) -> Int32 {
  let len = s.length()
  let mut idx = if raw_idx < 0 {
    0
  } else if raw_idx > len {
    len
  } else {
    raw_idx
  }
  if idx > 0 && idx < len {
    let cu = s.code_unit_at(idx).to_int()
    let prev = s.code_unit_at(idx - 1).to_int()
    if cu >= 0xdc00 && cu <= 0xdfff && prev >= 0xd800 && prev <= 0xdbff {
      idx -= 1
    }
  }
  idx
}

///|
fn clamp_utf16_end(s : String, raw_idx : Int32) -> Int32 {
  let len = s.length()
  let mut idx = if raw_idx < 0 {
    0
  } else if raw_idx > len {
    len
  } else {
    raw_idx
  }
  if idx > 0 && idx < len {
    let cu = s.code_unit_at(idx).to_int()
    let prev = s.code_unit_at(idx - 1).to_int()
    if cu >= 0xdc00 && cu <= 0xdfff && prev >= 0xd800 && prev <= 0xdbff {
      idx += 1
    }
  }
  idx
}

///|
fn display_width_prefix(
  line : String,
  limit : Int32,
  tab_width : Int32,
) -> Int32 {
  let tw = if tab_width < 1 { 1 } else { tab_width }
  let mut w : Int32 = 0
  let mut seg_start : Int32 = 0
  let mut i : Int32 = 0
  while i < limit {
    if line.code_unit_at(i).to_int() == 0x09 {
      if i > seg_start {
        w += @width.str_width(line.clamped_view(start=seg_start, end=i))
      }
      w += tw
      i += 1
      seg_start = i
    } else {
      i += 1
    }
  }
  if limit > seg_start {
    w += @width.str_width(line.clamped_view(start=seg_start, end=limit))
  }
  w
}

///|
/// Computes terminal display width of the first `col - 1` UTF-16 code units of `line`
/// using Unicode extended grapheme cluster widths (tabs count as `tab_width` columns).
pub fn display_col_offset(
  line : String,
  col_1based : Int32,
  tab_width~ : Int32 = 2,
) -> Int32 {
  let target = if col_1based <= 1 { 0 } else { col_1based - 1 }
  let limit = clamp_utf16_start(line, target)
  display_width_prefix(line, limit, tab_width)
}

///|
fn display_end_col_offset(
  line : String,
  col_1based : Int32,
  tab_width : Int32,
) -> Int32 {
  let target = if col_1based <= 1 { 0 } else { col_1based - 1 }
  let limit = clamp_utf16_end(line, target)
  display_width_prefix(line, limit, tab_width)
}

///|
/// Computes terminal display width of the slice `[start_col, end_col)` (1-based code-unit columns) in `line`.
pub fn display_span_width(
  line : String,
  start_col : Int32,
  end_col : Int32,
  tab_width~ : Int32 = 2,
) -> Int32 {
  if end_col <= start_col {
    return 1
  }
  let off_s = display_col_offset(line, start_col, tab_width~)
  let off_e = display_end_col_offset(line, end_col, tab_width)
  let diff = off_e - off_s
  if diff < 1 {
    1
  } else {
    diff
  }
}

///|
/// Computes the 0-based terminal display column of the last visual cell strictly before
/// `exclusive_end_col` (1-based), safe for CJK wide characters, combining marks, and ZWJ emoji.
pub fn display_end_caret_offset(
  line : String,
  exclusive_end_col : Int32,
  tab_width~ : Int32 = 2,
) -> Int32 {
  if exclusive_end_col <= 1 {
    return 0
  }
  let off_e = display_end_col_offset(line, exclusive_end_col, tab_width)
  if off_e > 0 {
    off_e - 1
  } else {
    0
  }
}

///|
fn compute_attach(start : Int32, width : Int32, mode : LabelAttach) -> Int32 {
  match mode {
    Start => start
    Middle => start + width / 2
    End => start + width - 1
  }
}

///|
fn measure_span_on_line(
  line : String,
  span : SourceSpan,
  tab_width : Int32,
  attach_mode : LabelAttach,
) -> SpanMetrics {
  let start = display_col_offset(line, span.start_col, tab_width~)
  let width = if span.end_line == span.start_line {
    display_span_width(line, span.start_col, span.end_col, tab_width~)
  } else {
    let rest = line.length() + 1
    display_span_width(line, span.start_col, rest, tab_width~)
  }
  {
    start,
    end: start + width,
    width,
    attach: compute_attach(start, width, attach_mode),
  }
}

///|
/// Replaces tab characters (`\t`) with `tab_width` ASCII spaces so rendered
/// source lines match `display_col_offset`.
pub fn expand_tabs(line : String, tab_width~ : Int32 = 2) -> String {
  if !line.contains("\t") {
    return line
  }
  let w = if tab_width < 1 { 1 } else { tab_width }
  let spaces = StringBuilder()
  for _ in 0..<w {
    spaces.write_char(' ')
  }
  let sp = spaces.to_string()
  let buf = StringBuilder()
  for ch in line {
    if ch == '\t' {
      buf.write_string(sp)
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}
