///|
priv struct RenderCtx {
  cache : SourceCache
  config : RenderConfig
  out : &Logger
  tab_width : Int32
  context_lines : Int32
  min_gutter_width : Int32
  multiline_collapse : Int32?
}

///|
fn RenderCtx::new(
  cache : SourceCache,
  config : RenderConfig,
  out : &Logger,
) -> RenderCtx {
  let tab_width = if config.tab_width < 1 { 1 } else { config.tab_width }
  let context_lines = if config.context_lines < 0 {
    0
  } else {
    config.context_lines
  }
  let min_gutter_width = if config.min_gutter_width < 1 {
    1
  } else {
    config.min_gutter_width
  }
  let multiline_collapse = match config.multiline_collapse {
    None => None
    Some(n) => Some(if n < 4 { 4 } else { n })
  }
  {
    cache,
    config,
    out,
    tab_width,
    context_lines,
    min_gutter_width,
    multiline_collapse,
  }
}

///|
priv struct RankedLabel {
  lbl : Label
  orig_idx : Int32
  sec_idx : Int32
}

///|
priv struct VisualLabel {
  lbl : Label
  style : @ansi.Style
  start : Int32
  end : Int32
  width : Int32
  attach : Int32
}

///|
fn saturating_add_i32(a : Int32, b : Int32) -> Int32 {
  let max_i32 : Int32 = 2147483647
  if b > 0 && a > max_i32 - b {
    max_i32
  } else {
    a + b
  }
}

///|
fn glyph_w(s : String) -> Int32 {
  @width.str_width(s)
}

///|
fn repeat_str(s : String, count : Int32) -> String {
  if count <= 0 || s.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(s)
  }
  buf.to_string()
}

///|
fn repeat_to_width(unit : String, target_w : Int32) -> String {
  if target_w <= 0 {
    return ""
  }
  let uw = glyph_w(unit)
  if uw <= 0 {
    return repeat_str(" ", target_w)
  }
  let count = target_w / uw
  let rem = target_w % uw
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(unit)
  }
  for _ in 0..<rem {
    buf.write_char(' ')
  }
  buf.to_string()
}

///|
fn int_width(n : Int32) -> Int32 {
  n.to_string().length()
}

///|
fn pad_num_left(n : Int32, width : Int32) -> String {
  let s = n.to_string()
  let pad = width - s.length()
  repeat_str(" ", pad) + s
}

///|
fn RenderCtx::severity_style(self : RenderCtx, sev : Severity) -> @ansi.Style {
  let t = self.config.theme
  match sev {
    Error => t.error
    Warning => t.warning
    Note => t.note
    Help => t.help
  }
}

///|
fn RenderCtx::label_style(
  self : RenderCtx,
  lbl : Label,
  sev : Severity,
  sec_idx : Int32,
) -> @ansi.Style {
  match lbl.color {
    Some(c) =>
      if lbl.primary {
        @ansi.Style::new().bold().fg(c)
      } else {
        @ansi.Style::new().fg(c)
      }
    None =>
      if lbl.primary {
        self.severity_style(sev)
      } else {
        let pal = self.config.theme.secondary_palette
        if pal.is_empty() {
          self.config.theme.frame
        } else {
          let idx = if sec_idx < 0 { 0 } else { sec_idx % pal.length() }
          pal[idx]
        }
      }
  }
}

///|
fn write_pct_byte(buf : StringBuilder, hex : String, v : Int32) -> Unit {
  buf.write_char('%')
  buf.write_char(hex.code_unit_at((v >> 4) & 0xf).to_char().unwrap())
  buf.write_char(hex.code_unit_at(v & 0xf).to_char().unwrap())
}

///|
fn is_ascii_alpha_cu(cu : UInt16) -> Bool {
  (cu >= 'a' && cu <= 'z') || (cu >= 'A' && cu <= 'Z')
}

///|
fn is_windows_drive_path(path : String) -> Bool {
  path.length() >= 3 &&
  is_ascii_alpha_cu(path.code_unit_at(0)) &&
  path.code_unit_at(1) == ':' &&
  (path.code_unit_at(2) == '/' || path.code_unit_at(2) == '\\')
}

///|
fn percent_encode_file_url_path(path : String) -> String {
  let hex = "0123456789ABCDEF"
  let buf = StringBuilder()
  for ch in path {
    let cp = ch.to_int()
    let safe = (cp >= 0x41 && cp <= 0x5a) ||
      (cp >= 0x61 && cp <= 0x7a) ||
      (cp >= 0x30 && cp <= 0x39) ||
      cp == 0x2f ||
      cp == 0x2d ||
      cp == 0x5f ||
      cp == 0x2e ||
      cp == 0x7e
    if safe {
      buf.write_char(ch)
    } else if cp <= 0x7f {
      write_pct_byte(buf, hex, cp)
    } else if cp <= 0x7ff {
      write_pct_byte(buf, hex, 0xc0 | (cp >> 6))
      write_pct_byte(buf, hex, 0x80 | (cp & 0x3f))
    } else if cp <= 0xffff {
      write_pct_byte(buf, hex, 0xe0 | (cp >> 12))
      write_pct_byte(buf, hex, 0x80 | ((cp >> 6) & 0x3f))
      write_pct_byte(buf, hex, 0x80 | (cp & 0x3f))
    } else {
      write_pct_byte(buf, hex, 0xf0 | (cp >> 18))
      write_pct_byte(buf, hex, 0x80 | ((cp >> 12) & 0x3f))
      write_pct_byte(buf, hex, 0x80 | ((cp >> 6) & 0x3f))
      write_pct_byte(buf, hex, 0x80 | (cp & 0x3f))
    }
  }
  buf.to_string()
}

///|
fn normalize_windows_slashes(path : String) -> String {
  let buf = StringBuilder()
  for ch in path {
    if ch == '\\' {
      buf.write_char('/')
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn RenderCtx::format_file_header(self : RenderCtx, span : SourceSpan) -> String {
  let loc_text = "\{span.file}:\{span.start_line}:\{span.start_col}"
  if self.config.hyperlinks && self.config.color_level.is_enabled() {
    if span.file.has_prefix("/") {
      let encoded = percent_encode_file_url_path(span.file)
      let url = "file://\{encoded}#L\{span.start_line}"
      @ansi.hyperlink(url, loc_text, enabled=true)
    } else if is_windows_drive_path(span.file) {
      let drive = span.file.clamped_view(start=0, end=2).to_owned()
      let rest = normalize_windows_slashes(
        span.file.clamped_view(start=2, end=span.file.length()).to_owned(),
      )
      let encoded = percent_encode_file_url_path(rest)
      let url = "file:///\{drive}\{encoded}#L\{span.start_line}"
      @ansi.hyperlink(url, loc_text, enabled=true)
    } else {
      loc_text
    }
  } else {
    loc_text
  }
}

///|
fn split_lines_clean(text : String) -> Array[String] {
  let out : Array[String] = []
  let n = text.length()
  let mut start : Int32 = 0
  let mut i : Int32 = 0
  while i < n {
    let cu = text.code_unit_at(i).to_int()
    if cu == 0x0a {
      out.push(text.clamped_view(start~, end=i).to_owned())
      i += 1
      start = i
    } else if cu == 0x0d {
      out.push(text.clamped_view(start~, end=i).to_owned())
      if i + 1 < n && text.code_unit_at(i + 1).to_int() == 0x0a {
        i += 2
      } else {
        i += 1
      }
      start = i
    } else {
      i += 1
    }
  }
  out.push(text.clamped_view(start~, end=n).to_owned())
  out
}

///|
fn build_tee_bar(
  unit : String,
  tee : String,
  width : Int32,
  rel_attach : Int32,
) -> String {
  let tee_w = glyph_w(tee)
  let left_w = if width >= tee_w && rel_attach > width - tee_w {
    width - tee_w
  } else if rel_attach < 0 {
    0
  } else {
    rel_attach
  }
  let right_w = if width > left_w + tee_w { width - left_w - tee_w } else { 0 }
  repeat_to_width(unit, left_w) + tee + repeat_to_width(unit, right_w)
}

///|
fn RenderCtx::write_gutter_prefix(
  self : RenderCtx,
  pad_gutter : String,
  bar_v : String,
  code_prefix : String,
) -> Unit {
  Logger::write_string(self.out, pad_gutter)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, bar_v)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, code_prefix)
}

///|
fn RenderCtx::write_single_label_underline(
  self : RenderCtx,
  line_text : String,
  rl : RankedLabel,
  sev : Severity,
  gutter_w : Int32,
  code_prefix : String,
) -> Unit {
  let lbl = rl.lbl
  let g = self.config.glyphs
  let lvl = self.config.color_level
  let metrics = measure_span_on_line(
    line_text,
    lbl.span,
    self.tab_width,
    self.config.label_attach,
  )
  let off = metrics.start
  let width = metrics.width
  let attach = metrics.attach
  let rel_attach = attach - off
  let bar_v = self.config.theme.frame.paint_for(g.vbar, lvl)
  let pad_gutter = repeat_str(" ", gutter_w)
  let lstyle = self.label_style(lbl, sev, rl.sec_idx)
  let msg_lines = if lbl.message.is_empty() {
    []
  } else {
    split_lines_clean(lbl.message)
  }
  let is_gutter = self.config.display_style is Gutter

  if is_gutter {
    let (indent_w, raw_mark) = if !self.config.underlines {
      let caret = if lbl.primary { g.primary_caret } else { g.secondary_caret }
      (attach, caret)
    } else {
      let unit = if lbl.primary {
        g.primary_caret
      } else {
        g.secondary_underline
      }
      (off, repeat_to_width(unit, width))
    }
    let mark_w = glyph_w(raw_mark)
    let mark = lstyle.paint_for(raw_mark, lvl)
    self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
    Logger::write_string(self.out, repeat_str(" ", indent_w))
    Logger::write_string(self.out, mark)
    if !msg_lines.is_empty() {
      Logger::write_string(self.out, lstyle.paint_for(" " + msg_lines[0], lvl))
      Logger::write_char(self.out, '\n')
      let cont_pad = repeat_str(" ", indent_w + mark_w + 1)
      for mi in 1..<msg_lines.length() {
        self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
        Logger::write_string(self.out, cont_pad)
        Logger::write_string(self.out, lstyle.paint_for(msg_lines[mi], lvl))
        Logger::write_char(self.out, '\n')
      }
    } else {
      Logger::write_char(self.out, '\n')
    }
    return
  }

  if lbl.primary {
    let (bar_indent_w, raw_bar) = if msg_lines.is_empty() {
      if !self.config.underlines {
        (attach, g.primary_caret)
      } else if width == 1 {
        (off, g.primary_caret)
      } else {
        (off, repeat_to_width(g.primary_underline, width))
      }
    } else if !self.config.underlines {
      (attach, g.tee_down)
    } else {
      (off, build_tee_bar(g.primary_underline, g.tee_down, width, rel_attach))
    }
    let bar = lstyle.paint_for(raw_bar, lvl)
    self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
    Logger::write_string(self.out, repeat_str(" ", bar_indent_w))
    Logger::write_string(self.out, bar)
    Logger::write_char(self.out, '\n')
    if !msg_lines.is_empty() {
      let arrow_prefix = g.bot_left + g.arrow_tail + " "
      let arrow_w = glyph_w(g.bot_left) + glyph_w(g.arrow_tail) + 1
      let first_arrow = lstyle.paint_for(arrow_prefix + msg_lines[0], lvl)
      self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
      Logger::write_string(self.out, repeat_str(" ", attach))
      Logger::write_string(self.out, first_arrow)
      Logger::write_char(self.out, '\n')
      let cont_pad = repeat_str(" ", attach + arrow_w)
      for mi in 1..<msg_lines.length() {
        self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
        Logger::write_string(self.out, cont_pad)
        Logger::write_string(self.out, lstyle.paint_for(msg_lines[mi], lvl))
        Logger::write_char(self.out, '\n')
      }
    }
  } else {
    let (indent_w, raw_mark) = if !self.config.underlines {
      (attach, g.secondary_caret)
    } else {
      let caret_w = glyph_w(g.secondary_caret)
      let dash_w = if width > caret_w { width - caret_w } else { 0 }
      (off, repeat_to_width(g.secondary_underline, dash_w) + g.secondary_caret)
    }
    let mark_w = glyph_w(raw_mark)
    let mark = lstyle.paint_for(raw_mark, lvl)
    self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
    Logger::write_string(self.out, repeat_str(" ", indent_w))
    Logger::write_string(self.out, mark)
    if msg_lines.is_empty() {
      Logger::write_char(self.out, '\n')
    } else {
      Logger::write_string(self.out, lstyle.paint_for(" " + msg_lines[0], lvl))
      Logger::write_char(self.out, '\n')
      let cont_pad = repeat_str(" ", indent_w + mark_w + 1)
      for mi in 1..<msg_lines.length() {
        self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
        Logger::write_string(self.out, cont_pad)
        Logger::write_string(self.out, lstyle.paint_for(msg_lines[mi], lvl))
        Logger::write_char(self.out, '\n')
      }
    }
  }
}

///|
/// Streams a row of pairwise non-overlapping labels on the same source line using
/// non-crossing vertical connectors dropping right-to-left.
fn RenderCtx::write_non_overlapping_row(
  self : RenderCtx,
  vlabels : Array[VisualLabel],
  gutter_w : Int32,
  code_prefix : String,
) -> Unit {
  let g = self.config.glyphs
  let lvl = self.config.color_level
  let pad_gutter = repeat_str(" ", gutter_w)
  let bar_v = self.config.theme.frame.paint_for(g.vbar, lvl)
  let is_gutter = self.config.display_style is Gutter

  // Combined underline row across all spans in this non-overlapping row.
  self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
  let mut cursor : Int32 = 0
  for vl in vlabels {
    let has_msg = !vl.lbl.message.is_empty()
    let target_col = if self.config.underlines { vl.start } else { vl.attach }
    if target_col > cursor {
      Logger::write_string(self.out, repeat_str(" ", target_col - cursor))
      cursor = target_col
    }
    let raw_bar = if !self.config.underlines {
      if has_msg {
        g.tee_down
      } else if vl.lbl.primary {
        g.primary_caret
      } else {
        g.secondary_caret
      }
    } else if has_msg {
      let unit = if vl.lbl.primary {
        if is_gutter {
          g.primary_caret
        } else {
          g.primary_underline
        }
      } else {
        g.secondary_underline
      }
      build_tee_bar(unit, g.tee_down, vl.width, vl.attach - vl.start)
    } else if vl.lbl.primary {
      if is_gutter {
        repeat_to_width(g.primary_caret, vl.width)
      } else if vl.width == 1 {
        g.primary_caret
      } else {
        repeat_to_width(g.primary_underline, vl.width)
      }
    } else if is_gutter {
      repeat_to_width(g.secondary_underline, vl.width)
    } else {
      let caret_w = glyph_w(g.secondary_caret)
      let dash_w = if vl.width > caret_w { vl.width - caret_w } else { 0 }
      repeat_to_width(g.secondary_underline, dash_w) + g.secondary_caret
    }
    Logger::write_string(self.out, vl.style.paint_for(raw_bar, lvl))
    cursor += glyph_w(raw_bar)
  }
  Logger::write_char(self.out, '\n')

  // Message rows ordered right-to-left so vertical connector stems never cross.
  let with_msgs : Array[VisualLabel] = []
  for vl in vlabels {
    if !vl.lbl.message.is_empty() {
      with_msgs.push(vl)
    }
  }
  let vbar_w = glyph_w(g.vbar)
  let arrow_prefix = g.bot_left + g.arrow_tail + " "
  let arrow_w = glyph_w(g.bot_left) + glyph_w(g.arrow_tail) + 1
  let mcount = with_msgs.length()
  for idx = mcount - 1; idx >= 0; idx = idx - 1 {
    let target = with_msgs[idx]
    let msg_lines = split_lines_clean(target.lbl.message)
    self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
    let mut col : Int32 = 0
    for j in 0..<idx {
      let left = with_msgs[j]
      if left.attach > col {
        Logger::write_string(self.out, repeat_str(" ", left.attach - col))
        col = left.attach
      }
      Logger::write_string(self.out, left.style.paint_for(g.vbar, lvl))
      col += vbar_w
    }
    let arrow_start = if target.attach > col { target.attach } else { col }
    if arrow_start > col {
      Logger::write_string(self.out, repeat_str(" ", arrow_start - col))
    }
    Logger::write_string(
      self.out,
      target.style.paint_for(arrow_prefix + msg_lines[0], lvl),
    )
    Logger::write_char(self.out, '\n')
    let target_text_col = arrow_start + arrow_w
    for mi in 1..<msg_lines.length() {
      self.write_gutter_prefix(pad_gutter, bar_v, code_prefix)
      let mut c2 : Int32 = 0
      for j in 0..<idx {
        let left = with_msgs[j]
        if left.attach > c2 {
          Logger::write_string(self.out, repeat_str(" ", left.attach - c2))
          c2 = left.attach
        }
        Logger::write_string(self.out, left.style.paint_for(g.vbar, lvl))
        c2 += vbar_w
      }
      if target_text_col > c2 {
        Logger::write_string(self.out, repeat_str(" ", target_text_col - c2))
      }
      Logger::write_string(self.out, target.style.paint_for(msg_lines[mi], lvl))
      Logger::write_char(self.out, '\n')
    }
  }
}

///|
/// Streams all single-line labels anchored on `line_text`, partitioning overlapping
/// spans into minimal non-overlapping connector rows.
fn RenderCtx::write_same_line_cluster(
  self : RenderCtx,
  line_text : String,
  cluster : Array[RankedLabel],
  sev : Severity,
  gutter_w : Int32,
  code_prefix : String,
) -> Unit {
  if cluster.length() == 1 {
    self.write_single_label_underline(
      line_text,
      cluster[0],
      sev,
      gutter_w,
      code_prefix,
    )
    return
  }
  let visuals : Array[VisualLabel] = []
  for rl in cluster {
    let m = measure_span_on_line(
      line_text,
      rl.lbl.span,
      self.tab_width,
      self.config.label_attach,
    )
    visuals.push({
      lbl: rl.lbl,
      style: self.label_style(rl.lbl, sev, rl.sec_idx),
      start: m.start,
      end: m.end,
      width: m.width,
      attach: m.attach,
    })
  }
  visuals.sort_by(fn(a : VisualLabel, b : VisualLabel) {
    let cmp_s = a.start.compare(b.start)
    if cmp_s != 0 {
      cmp_s
    } else {
      let cmp_e = a.end.compare(b.end)
      if cmp_e != 0 {
        cmp_e
      } else if a.lbl.primary != b.lbl.primary {
        if a.lbl.primary {
          -1
        } else {
          1
        }
      } else {
        0
      }
    }
  })
  let g = self.config.glyphs
  let vbar_w = glyph_w(g.vbar)
  let tee_w = glyph_w(g.tee_down)
  let pcaret_w = glyph_w(g.primary_caret)
  let scaret_w = glyph_w(g.secondary_caret)
  let rows : Array[Array[VisualLabel]] = []
  let row_ends : Array[Int32] = []
  for vl in visuals {
    let has_msg = !vl.lbl.message.is_empty()
    let req_start = if self.config.underlines { vl.start } else { vl.attach }
    let mark_w = if !self.config.underlines {
      if has_msg {
        tee_w
      } else if vl.lbl.primary {
        pcaret_w
      } else {
        scaret_w
      }
    } else if has_msg {
      if vl.width > tee_w {
        vl.width
      } else {
        tee_w
      }
    } else if vl.lbl.primary {
      if vl.width == 1 && !(self.config.display_style is Gutter) {
        pcaret_w
      } else {
        vl.width
      }
    } else if self.config.display_style is Gutter {
      vl.width
    } else if vl.width > scaret_w {
      vl.width
    } else {
      scaret_w
    }
    let mut req_end = req_start + mark_w
    if vl.end > req_end {
      req_end = vl.end
    }
    if has_msg && vl.attach + vbar_w > req_end {
      req_end = vl.attach + vbar_w
    }
    let mut placed = false
    for ri in 0..<rows.length() {
      if row_ends[ri] <= req_start {
        rows[ri].push(vl)
        row_ends[ri] = req_end
        placed = true
        break
      }
    }
    if !placed {
      rows.push([vl])
      row_ends.push(req_end)
    }
  }
  for row in rows {
    self.write_non_overlapping_row(row, gutter_w, code_prefix)
  }
}

///|
fn RenderCtx::write_context_line(
  self : RenderCtx,
  lnum : Int32,
  line_text : String,
  gutter_w : Int32,
  prefix : String,
) -> Unit {
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let num_s = t.line_number.paint_for(pad_num_left(lnum, gutter_w), lvl)
  let bar_v = t.frame.paint_for(g.vbar, lvl)
  let exp = expand_tabs(line_text, tab_width=self.tab_width)
  let painted = t.context.paint_for(exp, lvl)
  Logger::write_string(self.out, num_s)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, bar_v)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, prefix)
  Logger::write_string(self.out, painted)
  Logger::write_char(self.out, '\n')
}

///|
fn RenderCtx::write_source_line(
  self : RenderCtx,
  lnum : Int32,
  line_text : String,
  gutter_w : Int32,
  prefix : String,
) -> Unit {
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let num_s = t.line_number.paint_for(pad_num_left(lnum, gutter_w), lvl)
  let bar_v = t.frame.paint_for(g.vbar, lvl)
  let exp = expand_tabs(line_text, tab_width=self.tab_width)
  let painted = t.source.paint_for(exp, lvl)
  Logger::write_string(self.out, num_s)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, bar_v)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, prefix)
  Logger::write_string(self.out, painted)
  Logger::write_char(self.out, '\n')
}

///|
fn RenderCtx::write_ml_mid_line(
  self : RenderCtx,
  lnum : Int32,
  line_text : String,
  gutter_w : Int32,
  bar_v : String,
  ml_bar : String,
) -> Unit {
  let t = self.config.theme
  let lvl = self.config.color_level
  let num_s = t.line_number.paint_for(pad_num_left(lnum, gutter_w), lvl)
  let exp = expand_tabs(line_text, tab_width=self.tab_width)
  let painted = t.source.paint_for(exp, lvl)
  Logger::write_string(self.out, num_s)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, bar_v)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, ml_bar)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, painted)
  Logger::write_char(self.out, '\n')
}

///|
fn RenderCtx::write_ml_close_fallback(
  self : RenderCtx,
  pad_gutter : String,
  bar_v : String,
  lstyle : @ansi.Style,
  msg_lines : Array[String],
) -> Unit {
  let g = self.config.glyphs
  let lvl = self.config.color_level
  let base = g.bot_left + g.arrow_tail
  if msg_lines.is_empty() {
    Logger::write_string(self.out, pad_gutter)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, bar_v)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, lstyle.paint_for(base, lvl))
    Logger::write_char(self.out, '\n')
  } else {
    let cont_pad = repeat_str(
      " ",
      glyph_w(g.bot_left) + glyph_w(g.arrow_tail) + 1,
    )
    Logger::write_string(self.out, pad_gutter)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, bar_v)
    Logger::write_char(self.out, ' ')
    Logger::write_string(
      self.out,
      lstyle.paint_for(base + " " + msg_lines[0], lvl),
    )
    Logger::write_char(self.out, '\n')
    for mi in 1..<msg_lines.length() {
      Logger::write_string(self.out, pad_gutter)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, cont_pad)
      Logger::write_string(self.out, lstyle.paint_for(msg_lines[mi], lvl))
      Logger::write_char(self.out, '\n')
    }
  }
}

///|
/// Streams a multiline label span, returning the highest source line number emitted
/// (or `0` when no source lines in the span were present in the cache).
fn RenderCtx::write_multiline_label(
  self : RenderCtx,
  rl : RankedLabel,
  sev : Severity,
  gutter_w : Int32,
) -> Int32 {
  let lbl = rl.lbl
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let tw = self.tab_width
  let pad_gutter = repeat_str(" ", gutter_w)
  let bar_v = t.frame.paint_for(g.vbar, lvl)
  let lstyle = self.label_style(lbl, sev, rl.sec_idx)
  let ml_bar = lstyle.paint_for(g.vbar, lvl)
  let ml_rail_w = glyph_w(g.vbar) + 1
  let start_pad = repeat_str(" ", ml_rail_w)
  let caret = if lbl.primary { g.primary_caret } else { g.secondary_caret }
  let start_l = lbl.span.start_line
  let end_l = lbl.span.end_line
  let file_lines = self.cache.line_count(lbl.span.file)
  let msg_lines = if lbl.message.is_empty() {
    []
  } else {
    split_lines_clean(lbl.message)
  }

  // If the start line is absent or beyond EOF, avoid orphaned vertical rails.
  guard file_lines > 0 && start_l <= file_lines else {
    for ln in msg_lines {
      Logger::write_string(self.out, pad_gutter)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, lstyle.paint_for(ln, lvl))
      Logger::write_char(self.out, '\n')
    }
    return 0
  }
  guard self.cache.line_at(lbl.span.file, start_l) is Some(start_raw) else {
    for ln in msg_lines {
      Logger::write_string(self.out, pad_gutter)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, lstyle.paint_for(ln, lvl))
      Logger::write_char(self.out, '\n')
    }
    return 0
  }

  self.write_source_line(start_l, start_raw, gutter_w, start_pad)
  let off = display_col_offset(start_raw, lbl.span.start_col, tab_width=tw)
  let start_fill_w = ml_rail_w + off - glyph_w(g.top_left)
  let start_mark = lstyle.paint_for(
    g.top_left +
    repeat_to_width(g.hbar, if start_fill_w > 0 { start_fill_w } else { 0 }) +
    caret,
    lvl,
  )
  Logger::write_string(self.out, pad_gutter)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, bar_v)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, start_mark)
  Logger::write_char(self.out, '\n')

  let eff_end_l = if end_l > file_lines { file_lines } else { end_l }
  if eff_end_l <= start_l {
    self.write_ml_close_fallback(pad_gutter, bar_v, lstyle, msg_lines)
    return start_l
  }

  let has_exact_end = eff_end_l == end_l
  let eff_span_len = eff_end_l - start_l + 1
  let should_collapse = match self.multiline_collapse {
    Some(limit) => eff_span_len > limit
    None => false
  }

  if has_exact_end {
    if eff_span_len > 2 {
      if should_collapse {
        let head_mid = if eff_span_len >= 6 { 2 } else { 1 }
        for l in (start_l + 1)..<(start_l + 1 + head_mid) {
          if self.cache.line_at(lbl.span.file, l) is Some(mid_raw) {
            self.write_ml_mid_line(l, mid_raw, gutter_w, bar_v, ml_bar)
          }
        }
        let dots = t.frame.paint_for(g.collapse, lvl)
        Logger::write_string(self.out, pad_gutter)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, bar_v)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, ml_bar)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, dots)
        Logger::write_char(self.out, '\n')
        let tail_l = end_l - 1
        if self.cache.line_at(lbl.span.file, tail_l) is Some(tail_raw) {
          self.write_ml_mid_line(tail_l, tail_raw, gutter_w, bar_v, ml_bar)
        }
      } else {
        for l in (start_l + 1)..<end_l {
          if self.cache.line_at(lbl.span.file, l) is Some(mid_raw) {
            self.write_ml_mid_line(l, mid_raw, gutter_w, bar_v, ml_bar)
          }
        }
      }
    }
    match self.cache.line_at(lbl.span.file, end_l) {
      Some(end_raw) => {
        self.write_ml_mid_line(end_l, end_raw, gutter_w, bar_v, ml_bar)
        let end_off = display_end_caret_offset(
          end_raw,
          lbl.span.end_col,
          tab_width=tw,
        )
        let end_fill_w = ml_rail_w + end_off - glyph_w(g.bot_left)
        let end_prefix = g.bot_left +
          repeat_to_width(g.hbar, if end_fill_w > 0 { end_fill_w } else { 0 }) +
          caret
        let raw_end = if msg_lines.is_empty() {
          end_prefix
        } else {
          end_prefix + " " + msg_lines[0]
        }
        Logger::write_string(self.out, pad_gutter)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, bar_v)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, lstyle.paint_for(raw_end, lvl))
        Logger::write_char(self.out, '\n')
        let cont_pad = repeat_str(" ", glyph_w(end_prefix) + 1)
        for mi in 1..<msg_lines.length() {
          Logger::write_string(self.out, pad_gutter)
          Logger::write_char(self.out, ' ')
          Logger::write_string(self.out, bar_v)
          Logger::write_char(self.out, ' ')
          Logger::write_string(self.out, cont_pad)
          Logger::write_string(self.out, lstyle.paint_for(msg_lines[mi], lvl))
          Logger::write_char(self.out, '\n')
        }
      }
      None => self.write_ml_close_fallback(pad_gutter, bar_v, lstyle, msg_lines)
    }
  } else {
    // End line is beyond EOF: render existing lines up to EOF and close the rail cleanly.
    if should_collapse {
      let head_mid = if eff_span_len >= 6 { 2 } else { 1 }
      for l in (start_l + 1)..<(start_l + 1 + head_mid) {
        if self.cache.line_at(lbl.span.file, l) is Some(mid_raw) {
          self.write_ml_mid_line(l, mid_raw, gutter_w, bar_v, ml_bar)
        }
      }
      let dots = t.frame.paint_for(g.collapse, lvl)
      Logger::write_string(self.out, pad_gutter)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, ml_bar)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, dots)
      Logger::write_char(self.out, '\n')
      if self.cache.line_at(lbl.span.file, eff_end_l) is Some(tail_raw) {
        self.write_ml_mid_line(eff_end_l, tail_raw, gutter_w, bar_v, ml_bar)
      }
    } else {
      for l in (start_l + 1)..<=eff_end_l {
        if self.cache.line_at(lbl.span.file, l) is Some(mid_raw) {
          self.write_ml_mid_line(l, mid_raw, gutter_w, bar_v, ml_bar)
        }
      }
    }
    self.write_ml_close_fallback(pad_gutter, bar_v, lstyle, msg_lines)
  }
  eff_end_l
}

///|
fn RenderCtx::write_footer_item(
  self : RenderCtx,
  lead : String,
  raw_tag : String,
  tag_style : @ansi.Style,
  text : String,
) -> Unit {
  let g = self.config.glyphs
  let lvl = self.config.color_level
  let painted_tag = tag_style.paint_for(raw_tag, lvl)
  let first_prefix = lead + g.footer_prefix
  if text.is_empty() {
    Logger::write_string(self.out, first_prefix)
    Logger::write_string(self.out, painted_tag)
    Logger::write_char(self.out, '\n')
    return
  }
  let cont_pad = repeat_str(
    " ",
    glyph_w(g.footer_prefix) + glyph_w(raw_tag) + 1,
  )
  let cont_prefix = lead + cont_pad
  let lines = split_lines_clean(text)
  Logger::write_string(self.out, first_prefix)
  Logger::write_string(self.out, painted_tag)
  Logger::write_char(self.out, ' ')
  Logger::write_string(self.out, lines[0])
  Logger::write_char(self.out, '\n')
  for i in 1..<lines.length() {
    Logger::write_string(self.out, cont_prefix)
    Logger::write_string(self.out, lines[i])
    Logger::write_char(self.out, '\n')
  }
}

///|
fn RenderCtx::write_suggestion_block(
  self : RenderCtx,
  sug : Suggestion,
  gutter_w : Int32,
  footer_lead : String,
) -> Unit {
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let pad_gutter = repeat_str(" ", gutter_w)
  let bar_v = t.frame.paint_for(g.vbar, lvl)
  let msg = if sug.message.is_empty() {
    "try replacing with `\{sug.replacement}`"
  } else {
    sug.message
  }
  self.write_footer_item(footer_lead, "help:", t.help_tag, msg)
  if sug.span.is_single_line() &&
    self.cache.line_at(sug.span.file, sug.span.start_line) is Some(orig_line) {
    let sc0 = if sug.span.start_col > 1 { sug.span.start_col - 1 } else { 0 }
    let ec0 = if sug.span.end_col > 1 { sug.span.end_col - 1 } else { 0 }
    let len = orig_line.length()
    let s_clamped = clamp_utf16_start(orig_line, sc0)
    let e_final = if sug.span.end_col <= sug.span.start_col {
      s_clamped
    } else {
      let e_raw = if ec0 < s_clamped { s_clamped } else { ec0 }
      let e_clamped = clamp_utf16_end(orig_line, e_raw)
      if e_clamped < s_clamped {
        s_clamped
      } else {
        e_clamped
      }
    }
    let pre = orig_line.clamped_view(start=0, end=s_clamped).to_owned()
    let suf = orig_line.clamped_view(start=e_final, end=len).to_owned()
    let replaced = pre + sug.replacement + suf
    let num_s = t.line_number.paint_for(
      pad_num_left(sug.span.start_line, gutter_w),
      lvl,
    )
    let exp_old = expand_tabs(orig_line, tab_width=self.tab_width)
    let minus_m = t.diff_remove.paint_for(g.diff_remove, lvl)
    let plus_m = t.diff_add.paint_for(g.diff_add, lvl)
    let old_painted = t.diff_remove.paint_for(exp_old, lvl)
    Logger::write_string(self.out, num_s)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, bar_v)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, minus_m)
    if !exp_old.is_empty() {
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, old_painted)
    }
    Logger::write_char(self.out, '\n')
    let replaced_lines = split_lines_clean(replaced)
    for ri, rline in replaced_lines {
      let exp_new = expand_tabs(rline, tab_width=self.tab_width)
      let new_painted = t.diff_add.paint_for(exp_new, lvl)
      let gutter_s = if ri == 0 { num_s } else { pad_gutter }
      Logger::write_string(self.out, gutter_s)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, plus_m)
      if !exp_new.is_empty() {
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, new_painted)
      }
      Logger::write_char(self.out, '\n')
    }
  }
}

///|
fn compare_ranked_labels(a : RankedLabel, b : RankedLabel) -> Int32 {
  let la = a.lbl
  let lb = b.lbl
  let cmp_sl = la.span.start_line.compare(lb.span.start_line)
  if cmp_sl != 0 {
    cmp_sl
  } else if la.span.is_multiline() != lb.span.is_multiline() {
    if la.span.is_multiline() {
      1
    } else {
      -1
    }
  } else {
    let cmp_sc = la.span.start_col.compare(lb.span.start_col)
    if cmp_sc != 0 {
      cmp_sc
    } else {
      let cmp_el = la.span.end_line.compare(lb.span.end_line)
      if cmp_el != 0 {
        cmp_el
      } else {
        let cmp_ec = la.span.end_col.compare(lb.span.end_col)
        if cmp_ec != 0 {
          cmp_ec
        } else if la.primary != lb.primary {
          if la.primary {
            -1
          } else {
            1
          }
        } else {
          a.orig_idx.compare(b.orig_idx)
        }
      }
    }
  }
}
