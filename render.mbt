///|
fn RenderCtx::write_report_compact(self : RenderCtx, report : Report) -> Unit {
  let lvl = self.config.color_level
  let sev_raw = if report.code.is_empty() {
    report.severity.as_str()
  } else {
    "\{report.severity.as_str()}[\{report.code}]"
  }
  let sev_s = self.severity_style(report.severity).paint_for(sev_raw, lvl)
  let single_line_msg = if report.message.is_empty() {
    ""
  } else {
    split_lines_clean(report.message).join(" ")
  }
  let primary_span : SourceSpan? = {
    let mut found : SourceSpan? = None
    for lbl in report.labels {
      if lbl.primary {
        found = Some(lbl.span)
        break
      }
    }
    match found {
      Some(_) => found
      None =>
        if report.labels.is_empty() {
          None
        } else {
          Some(report.labels[0].span)
        }
    }
  }
  match primary_span {
    Some(sp) => {
      Logger::write_string(self.out, self.format_file_header(sp))
      Logger::write_string(self.out, ": ")
    }
    None => ()
  }
  Logger::write_string(self.out, sev_s)
  if !single_line_msg.is_empty() {
    Logger::write_string(self.out, ": ")
    Logger::write_string(self.out, single_line_msg)
  }
  Logger::write_char(self.out, '\n')
}

///|
fn RenderCtx::write_file_banner(
  self : RenderCtx,
  span : SourceSpan,
  gutter_w : Int32,
  is_first : Bool,
) -> Unit {
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let loc = self.format_file_header(span)
  if self.config.display_style is Gutter {
    let pad_gutter = repeat_str(" ", gutter_w)
    let ptr = t.frame.paint_for(g.file_pointer, lvl)
    Logger::write_string(self.out, pad_gutter)
    Logger::write_string(self.out, ptr)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, loc)
    Logger::write_char(self.out, '\n')
  } else {
    let corner = if is_first { g.top_left } else { g.mid_left }
    let dashes = repeat_to_width(g.hbar, gutter_w + 1)
    let left_frame = t.frame.paint_for(
      dashes + corner + g.hbar + g.header_open,
      lvl,
    )
    let right_frame = t.frame.paint_for(g.header_close, lvl)
    Logger::write_string(self.out, left_frame)
    Logger::write_string(self.out, loc)
    Logger::write_string(self.out, right_frame)
    Logger::write_char(self.out, '\n')
  }
}

///|
fn RenderCtx::suggestion_has_diff(self : RenderCtx, sug : Suggestion) -> Bool {
  sug.span.is_single_line() &&
  self.cache.line_at(sug.span.file, sug.span.start_line) is Some(_)
}

///|
fn RenderCtx::compute_gutter_width(self : RenderCtx, report : Report) -> Int32 {
  let ctx_n = self.context_lines
  let mut max_line : Int32 = 1
  for lbl in report.labels {
    let file_lines = self.cache.line_count(lbl.span.file)
    if file_lines <= 0 {
      continue
    }
    let eff_end = if lbl.span.end_line > file_lines {
      file_lines
    } else {
      lbl.span.end_line
    }
    let with_ctx = saturating_add_i32(eff_end, ctx_n)
    let clamped = if with_ctx > file_lines { file_lines } else { with_ctx }
    if clamped > max_line {
      max_line = clamped
    }
  }
  for sug in report.suggestions {
    if self.suggestion_has_diff(sug) && sug.span.start_line > max_line {
      max_line = sug.span.start_line
    }
  }
  let w = int_width(max_line)
  if w < self.min_gutter_width {
    self.min_gutter_width
  } else {
    w
  }
}

///|
fn RenderCtx::write_report_framed(self : RenderCtx, report : Report) -> Unit {
  let g = self.config.glyphs
  let t = self.config.theme
  let lvl = self.config.color_level
  let is_gutter = self.config.display_style is Gutter

  let head_tag = if is_gutter {
    if report.code.is_empty() {
      "\{report.severity.as_str()}:"
    } else {
      "\{report.severity.as_str()}[\{report.code}]:"
    }
  } else if report.code.is_empty() {
    "\{report.severity.title()}:"
  } else {
    "\{report.severity.title()}: [\{report.code}]"
  }
  let styled_head = self
    .severity_style(report.severity)
    .paint_for(head_tag, lvl)
  let msg_lines = if report.message.is_empty() {
    []
  } else {
    split_lines_clean(report.message)
  }
  if msg_lines.is_empty() {
    Logger::write_string(self.out, styled_head)
    Logger::write_char(self.out, '\n')
  } else {
    let first_msg = t.message.paint_for(msg_lines[0], lvl)
    Logger::write_string(self.out, styled_head)
    Logger::write_char(self.out, ' ')
    Logger::write_string(self.out, first_msg)
    Logger::write_char(self.out, '\n')
    for mi in 1..<msg_lines.length() {
      let cont = t.message.paint_for(msg_lines[mi], lvl)
      Logger::write_string(self.out, "  ")
      Logger::write_string(self.out, cont)
      Logger::write_char(self.out, '\n')
    }
  }

  let ctx_n = self.context_lines
  let gutter_w = self.compute_gutter_width(report)
  let pad_gutter = repeat_str(" ", gutter_w)
  let bar_v = t.frame.paint_for(g.vbar, lvl)
  let ml_rail_w = glyph_w(g.vbar) + 1

  if !report.labels.is_empty() {
    let mut primary_lbl = report.labels[0]
    for lbl in report.labels {
      if lbl.primary {
        primary_lbl = lbl
        break
      }
    }

    let file_order : Array[String] = [primary_lbl.span.file]
    let by_file : Map[String, Array[RankedLabel]] = Map([])
    by_file[primary_lbl.span.file] = []
    let mut sec_counter : Int32 = 0
    for i, lbl in report.labels {
      let sidx = if lbl.primary {
        0
      } else {
        let cur = sec_counter
        sec_counter += 1
        cur
      }
      if !by_file.contains(lbl.span.file) {
        file_order.push(lbl.span.file)
        by_file[lbl.span.file] = []
      }
      by_file[lbl.span.file].push({ lbl, orig_idx: i, sec_idx: sidx, })
    }

    for fi, fname in file_order {
      let file_labels = by_file[fname]
      file_labels.sort_by(compare_ranked_labels)
      let mut hdr_span = file_labels[0].lbl.span
      for rl in file_labels {
        if rl.lbl.primary {
          hdr_span = rl.lbl.span
          break
        }
      }
      self.write_file_banner(hdr_span, gutter_w, fi == 0)
      Logger::write_string(self.out, pad_gutter)
      Logger::write_char(self.out, ' ')
      Logger::write_string(self.out, bar_v)
      Logger::write_char(self.out, '\n')

      let file_has_multiline = file_labels.any(fn(rl : RankedLabel) {
        rl.lbl.span.is_multiline()
      })
      let code_prefix = if file_has_multiline {
        repeat_str(" ", ml_rail_w)
      } else {
        ""
      }

      let groups : Array[Array[RankedLabel]] = []
      let mut gi : Int32 = 0
      while gi < file_labels.length() {
        let cur = file_labels[gi]
        if cur.lbl.span.is_multiline() {
          groups.push([cur])
          gi += 1
        } else {
          let line_num = cur.lbl.span.start_line
          let cluster : Array[RankedLabel] = [cur]
          gi += 1
          while gi < file_labels.length() {
            let next_rl = file_labels[gi]
            if !next_rl.lbl.span.is_multiline() &&
              next_rl.lbl.span.start_line == line_num {
              cluster.push(next_rl)
              gi += 1
            } else {
              break
            }
          }
          groups.push(cluster)
        }
      }

      let file_lines = self.cache.line_count(fname)
      let mut max_printed_line : Int32 = 0
      let mut prev_emitted_line : Int32 = 0
      for g_idx, grp in groups {
        let first_lbl = grp[0].lbl
        let grp_start = first_lbl.span.start_line
        let is_ml = first_lbl.span.is_multiline()

        if g_idx > 0 &&
          prev_emitted_line > 0 &&
          (
            grp_start < prev_emitted_line ||
            grp_start >
            saturating_add_i32(saturating_add_i32(prev_emitted_line, 1), ctx_n)
          ) {
          let ellipsis = t.frame.paint_for(g.ellipsis, lvl)
          Logger::write_string(self.out, pad_gutter)
          Logger::write_char(self.out, ' ')
          Logger::write_string(self.out, ellipsis)
          Logger::write_char(self.out, '\n')
        }

        if ctx_n > 0 && file_lines > 0 {
          let mut ctx_from = if ctx_n >= grp_start {
            1
          } else {
            grp_start - ctx_n
          }
          if max_printed_line >= ctx_from {
            ctx_from = saturating_add_i32(max_printed_line, 1)
          }
          let ctx_limit = if grp_start > saturating_add_i32(file_lines, 1) {
            saturating_add_i32(file_lines, 1)
          } else {
            grp_start
          }
          for cl in ctx_from..<ctx_limit {
            if self.cache.line_at(fname, cl) is Some(cline) {
              self.write_context_line(cl, cline, gutter_w, code_prefix)
              prev_emitted_line = cl
              if cl > max_printed_line {
                max_printed_line = cl
              }
            }
          }
        }

        let eff_grp_end = if is_ml {
          let emitted_end = self.write_multiline_label(
            grp[0],
            report.severity,
            gutter_w,
          )
          if emitted_end > 0 {
            prev_emitted_line = emitted_end
            if emitted_end > max_printed_line {
              max_printed_line = emitted_end
            }
            emitted_end
          } else {
            0
          }
        } else {
          match self.cache.line_at(fname, grp_start) {
            Some(line_text) => {
              self.write_source_line(
                grp_start, line_text, gutter_w, code_prefix,
              )
              self.write_same_line_cluster(
                line_text,
                grp,
                report.severity,
                gutter_w,
                code_prefix,
              )
              prev_emitted_line = grp_start
              if grp_start > max_printed_line {
                max_printed_line = grp_start
              }
              grp_start
            }
            None => {
              for rl in grp {
                if !rl.lbl.message.is_empty() {
                  let lstyle = self.label_style(
                    rl.lbl,
                    report.severity,
                    rl.sec_idx,
                  )
                  let lines = split_lines_clean(rl.lbl.message)
                  for ln in lines {
                    Logger::write_string(self.out, pad_gutter)
                    Logger::write_char(self.out, ' ')
                    Logger::write_string(self.out, bar_v)
                    Logger::write_char(self.out, ' ')
                    Logger::write_string(self.out, lstyle.paint_for(ln, lvl))
                    Logger::write_char(self.out, '\n')
                  }
                }
              }
              0
            }
          }
        }

        if ctx_n > 0 && eff_grp_end > 0 && file_lines > 0 {
          let mut ctx_to = saturating_add_i32(eff_grp_end, ctx_n)
          if ctx_to > file_lines {
            ctx_to = file_lines
          }
          for k in (g_idx + 1)..<groups.length() {
            let klbl = groups[k][0].lbl
            let next_start = klbl.span.start_line
            let next_end = klbl.span.end_line
            if next_start <= eff_grp_end && next_end > eff_grp_end {
              ctx_to = eff_grp_end
              break
            } else if next_start > eff_grp_end && next_start <= ctx_to {
              ctx_to = next_start - 1
            }
          }
          if ctx_to > eff_grp_end {
            for cl in (eff_grp_end + 1)..<=ctx_to {
              if cl <= max_printed_line {
                continue
              }
              if self.cache.line_at(fname, cl) is Some(cline) {
                self.write_context_line(cl, cline, gutter_w, code_prefix)
                prev_emitted_line = cl
                if cl > max_printed_line {
                  max_printed_line = cl
                }
              }
            }
          }
        }
      }
    }

    let has_footers = !report.notes.is_empty() ||
      !report.helps.is_empty() ||
      !report.suggestions.is_empty()
    let footer_lead = if is_gutter {
      if has_footers {
        Logger::write_string(self.out, pad_gutter)
        Logger::write_char(self.out, ' ')
        Logger::write_string(self.out, bar_v)
        Logger::write_char(self.out, '\n')
      }
      pad_gutter + " "
    } else {
      pad_gutter + " " + bar_v + " "
    }
    for note in report.notes {
      self.write_footer_item(footer_lead, "note:", t.note_tag, note)
    }
    for help in report.helps {
      self.write_footer_item(footer_lead, "help:", t.help_tag, help)
    }
    for sug in report.suggestions {
      self.write_suggestion_block(sug, gutter_w, footer_lead)
    }
    if !is_gutter {
      let bot_dashes = repeat_to_width(g.hbar, gutter_w + 1)
      let bot_frame = t.frame.paint_for(bot_dashes + g.bot_right, lvl)
      Logger::write_string(self.out, bot_frame)
      Logger::write_char(self.out, '\n')
    }
  } else {
    let mut first_diff_sug : Suggestion? = None
    for sug in report.suggestions {
      if self.suggestion_has_diff(sug) {
        first_diff_sug = Some(sug)
        break
      }
    }
    match first_diff_sug {
      Some(first_sug) => {
        self.write_file_banner(first_sug.span, gutter_w, true)
        let mut active_file = first_sug.span.file
        let footer_lead = if is_gutter {
          pad_gutter + " "
        } else {
          pad_gutter + " " + bar_v + " "
        }
        for note in report.notes {
          self.write_footer_item(footer_lead, "note:", t.note_tag, note)
        }
        for help in report.helps {
          self.write_footer_item(footer_lead, "help:", t.help_tag, help)
        }
        for sug in report.suggestions {
          if self.suggestion_has_diff(sug) && sug.span.file != active_file {
            self.write_file_banner(sug.span, gutter_w, false)
            active_file = sug.span.file
          }
          self.write_suggestion_block(sug, gutter_w, footer_lead)
        }
        if !is_gutter {
          let bot_dashes = repeat_to_width(g.hbar, gutter_w + 1)
          let bot_frame = t.frame.paint_for(bot_dashes + g.bot_right, lvl)
          Logger::write_string(self.out, bot_frame)
          Logger::write_char(self.out, '\n')
        }
      }
      None => {
        let lead = "  "
        for note in report.notes {
          self.write_footer_item(lead, "note:", t.note_tag, note)
        }
        for help in report.helps {
          self.write_footer_item(lead, "help:", t.help_tag, help)
        }
        for sug in report.suggestions {
          self.write_suggestion_block(sug, gutter_w, lead)
        }
      }
    }
  }
}

///|
fn write_report_impl(
  report : Report,
  cache : SourceCache,
  config : RenderConfig,
  out : &Logger,
) -> Unit {
  let ctx = RenderCtx::new(cache, config, out)
  match config.display_style {
    Compact => ctx.write_report_compact(report)
    Boxed | Gutter => ctx.write_report_framed(report)
  }
}
