///|
test "boxed presets align box corners with gutter and CJK wide characters" {
  let cache = @briar.SourceCache::new()
  cache.add_file(
    "main.mbt", "let msg = \"你好世界\"; let bad = r.amt\nlet ok = 1",
  )
  let rep = @briar.Report::error("E0203", "unknown field 'amt'")
    .with_label(
      @briar.SourceSpan::new("main.mbt", 1, 29, end_line=1, end_col=34),
      "field 'amt' does not exist here",
    )
    .with_help("available fields: customer, amount")
  let expected_cjk =
    #|Error: [E0203] unknown field 'amt'
    #|───╭─[ main.mbt:1:29 ]
    #|   │
    #| 1 │ let msg = "你好世界"; let bad = r.amt
    #|   │                                 ──┬──
    #|   │                                   ╰─── field 'amt' does not exist here
    #|   │ = help: available fields: customer, amount
    #|───╯
    #|
  assert_eq(@briar.render(rep, cache), expected_cjk)
  assert_eq(@briar.display_col_offset("let msg = \"你好世界\"; x", 19), 22)

  let c2 = @briar.SourceCache::new()
  c2.add_file("app.mbt", "let x = bad\n")
  let r2 = @briar.Report::error("E001", "unbound 'bad'").with_label(
    @briar.SourceSpan::new("app.mbt", 1, 9, end_line=1, end_col=12),
    "not found",
  )
  let base = @briar.RenderConfig::plain()
  assert_eq(
    @briar.render(r2, c2, config=base),
    (
      #|Error: [E001] unbound 'bad'
      #|───╭─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = bad
      #|   │         ─┬─
      #|   │          ╰─── not found
      #|───╯
      #|
    ),
  )
  assert_eq(
    @briar.render(r2, c2, config={ ..base, glyphs: @briar.Glyphs::square(), }),
    (
      #|Error: [E001] unbound 'bad'
      #|───┌─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = bad
      #|   │         ─┬─
      #|   │          └─── not found
      #|───┘
      #|
    ),
  )
  assert_eq(
    @briar.render(r2, c2, config={ ..base, glyphs: @briar.Glyphs::heavy(), }),
    (
      #|Error: [E001] unbound 'bad'
      #|━━━┏━[ app.mbt:1:9 ]
      #|   ┃
      #| 1 ┃ let x = bad
      #|   ┃         ━┳━
      #|   ┃          ┗━━━ not found
      #|━━━┛
      #|
    ),
  )
  assert_eq(
    @briar.render(r2, c2, config={ ..base, glyphs: @briar.Glyphs::double(), }),
    (
      #|Error: [E001] unbound 'bad'
      #|═══╔═[ app.mbt:1:9 ]
      #|   ║
      #| 1 ║ let x = bad
      #|   ║         ═╦═
      #|   ║          ╚═══ not found
      #|═══╝
      #|
    ),
  )
  assert_eq(
    @briar.render(r2, c2, config=@briar.RenderConfig::ascii()),
    (
      #|Error: [E001] unbound 'bad'
      #|---+-[ app.mbt:1:9 ]
      #|   |
      #| 1 | let x = bad
      #|   |         ^^^
      #|   |          `--- not found
      #|---+
      #|
    ),
  )
}

///|
test "gutter and compact display styles with inline labels, multi-label connectors, and hyperlinks" {
  let cache = @briar.SourceCache::new()
  cache.add_file("app.mbt", "let x = bad\nlet z = lhs + rhs\n")
  let single = @briar.Report::error("E001", "unbound 'bad'")
    .with_label(
      @briar.SourceSpan::new("app.mbt", 1, 9, end_line=1, end_col=12),
      "not found",
    )
    .with_help("declare 'bad'")
  assert_eq(
    @briar.render(single, cache, config=@briar.RenderConfig::gutter()),
    (
      #|error[E001]: unbound 'bad'
      #|  ──> app.mbt:1:9
      #|   │
      #| 1 │ let x = bad
      #|   │         ^^^ not found
      #|   │
      #|   = help: declare 'bad'
      #|
    ),
  )
  assert_eq(
    @briar.render(single, cache, config={
      ..@briar.RenderConfig::gutter(),
      glyphs: @briar.Glyphs::ascii(),
    }),
    (
      #|error[E001]: unbound 'bad'
      #|  --> app.mbt:1:9
      #|   |
      #| 1 | let x = bad
      #|   |         ^^^ not found
      #|   |
      #|   = help: declare 'bad'
      #|
    ),
  )

  let dual = @briar.Report::error("E002", "type mismatch")
    .with_secondary(
      @briar.SourceSpan::new("app.mbt", 2, 9, end_line=2, end_col=12),
      "Int",
    )
    .with_label(
      @briar.SourceSpan::new("app.mbt", 2, 15, end_line=2, end_col=18),
      "String",
    )
  assert_eq(
    @briar.render(dual, cache, config=@briar.RenderConfig::gutter()),
    (
      #|error[E002]: type mismatch
      #|  ──> app.mbt:2:15
      #|   │
      #| 2 │ let z = lhs + rhs
      #|   │         -┬-   ^┬^
      #|   │          │     ╰─── String
      #|   │          ╰─── Int
      #|
    ),
  )

  // Compact mode: empty message omits trailing space; styled severity includes [code]; hyperlinks enabled.
  let empty_msg = @briar.Report::error("E003", "").with_label(
    @briar.SourceSpan::new("/abs/app.mbt", 1, 9, end_line=1, end_col=12),
    "bad",
  )
  assert_eq(
    @briar.render(empty_msg, cache, config=@briar.RenderConfig::compact()),
    "/abs/app.mbt:1:9: error[E003]\n",
  )
  let compact_color = @briar.render(empty_msg, cache, config={
    ..@briar.RenderConfig::compact(color_level=@ansi.ColorLevel::Basic16),
    hyperlinks: true,
  })
  assert_true(
    compact_color.contains("\u{001b}]8;;file:///abs/app.mbt#L1\u{001b}\\"),
  )
  assert_true(compact_color.contains("error[E003]\u{001b}[0m\n"))
  assert_eq(@ansi.strip_ansi(compact_color), "/abs/app.mbt:1:9: error[E003]\n")

  // render_all joins compact reports without blank lines and framed reports with blank lines.
  let r1 = @briar.Report::error("E1", "first\nline").with_label(
    @briar.SourceSpan::new("app.mbt", 1, 1, end_line=1, end_col=4),
    "a",
  )
  let r2 = @briar.Report::warning("W1", "second").with_label(
    @briar.SourceSpan::new("app.mbt", 2, 1, end_line=2, end_col=4),
    "b",
  )
  assert_eq(
    @briar.render_all([r1, r2], cache, config=@briar.RenderConfig::compact()),
    "app.mbt:1:1: error[E1]: first line\napp.mbt:2:1: warning[W1]: second\n",
  )
  let buf = StringBuilder()
  @briar.write_all([r1, r2], cache, buf)
  assert_eq(buf.to_string(), @briar.render_all([r1, r2], cache))
}

///|
test "label attachment modes, underlines=false, and custom-width glyphs" {
  let cache = @briar.SourceCache::new()
  cache.add_file("app.mbt", "let x = value\n")
  let sp = @briar.SourceSpan::new("app.mbt", 1, 9, end_line=1, end_col=14)
  let rep = @briar.Report::error("E001", "bad value").with_label(sp, "here")
  let base = @briar.RenderConfig::plain()

  assert_eq(
    @briar.render(rep, cache, config={
      ..base,
      label_attach: @briar.LabelAttach::Start,
    }),
    (
      #|Error: [E001] bad value
      #|───╭─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = value
      #|   │         ┬────
      #|   │         ╰─── here
      #|───╯
      #|
    ),
  )
  assert_eq(
    @briar.render(rep, cache, config={
      ..base,
      label_attach: @briar.LabelAttach::End,
    }),
    (
      #|Error: [E001] bad value
      #|───╭─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = value
      #|   │         ────┬
      #|   │             ╰─── here
      #|───╯
      #|
    ),
  )
  assert_eq(
    @briar.render(rep, cache, config={
      ..base,
      label_attach: @briar.LabelAttach::Start,
      underlines: false,
    }),
    (
      #|Error: [E001] bad value
      #|───╭─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = value
      #|   │         ┬
      #|   │         ╰─── here
      #|───╯
      #|
    ),
  )
  let bare_rep = @briar.Report::error("E001", "bad value").with_label(sp, "")
  assert_eq(
    @briar.render(bare_rep, cache, config={
      ..base,
      label_attach: @briar.LabelAttach::End,
      underlines: false,
    }),
    (
      #|Error: [E001] bad value
      #|───╭─[ app.mbt:1:9 ]
      #|   │
      #| 1 │ let x = value
      #|   │             ^
      #|───╯
      #|
    ),
  )

  // Custom multi-column glyphs compute every continuation indent from display width.
  let c2 = @briar.SourceCache::new()
  c2.add_file("app.mbt", "let x = bad\n")
  let custom_glyphs : @briar.Glyphs = {
    ..@briar.Glyphs::rounded(),
    vbar: "||",
    arrow_tail: "=>",
    footer_prefix: ">> ",
  }
  let custom_rep = @briar.Report::error("E001", "custom")
    .with_label(
      @briar.SourceSpan::new("app.mbt", 1, 9, end_line=1, end_col=12),
      "line one\nline two",
    )
    .with_note("n1\nn2")
  assert_eq(
    @briar.render(custom_rep, c2, config={ ..base, glyphs: custom_glyphs, }),
    (
      #|Error: [E001] custom
      #|───╭─[ app.mbt:1:9 ]
      #|   ||
      #| 1 || let x = bad
      #|   ||         ─┬─
      #|   ||          ╰=> line one
      #|   ||              line two
      #|   || >> note: n1
      #|   ||          n2
      #|───╯
      #|
    ),
  )
}

///|
test "themes, RGB styling, empty secondary palette fallback, and for_mode" {
  let cache = @briar.SourceCache::new()
  cache.add_file("app.mbt", "let a = 1\nlet b = a + x\n")
  let rep = @briar.Report::error("E001", "unbound 'x'")
    .with_label(
      @briar.SourceSpan::new("app.mbt", 2, 13, end_line=2, end_col=14),
      "unknown",
    )
    .with_secondary(
      @briar.SourceSpan::new("app.mbt", 1, 5, end_line=1, end_col=6),
      "bound here",
    )

  // Theme::plain produces zero ANSI escapes even when ColorLevel is TrueColor.
  let plain_theme_out = @briar.render(rep, cache, config={
    ..@briar.RenderConfig::colored(@ansi.ColorLevel::TrueColor),
    theme: @briar.Theme::plain(),
  })
  assert_false(plain_theme_out.contains("\u{001b}["))

  // Custom TrueColor RGB theme with empty secondary_palette safely falls back to frame style.
  let custom_theme : @briar.Theme = {
    ..@briar.Theme::default(),
    error: @ansi.Style::new().bold().fg(@ansi.AnsiColor::Rgb(255, 80, 80)),
    frame: @ansi.Style::new().fg(@ansi.AnsiColor::Rgb(120, 130, 140)),
    secondary_palette: [],
  }
  let rgb_out = @briar.render(rep, cache, config={
    ..@briar.RenderConfig::colored(@ansi.ColorLevel::TrueColor),
    theme: custom_theme,
  })
  assert_true(rgb_out.contains("38;2;255;80;80"))
  assert_true(rgb_out.contains("38;2;120;130;140"))
  assert_true(rgb_out.has_suffix("\u{001b}[0m\n"))
  assert_false(rgb_out.contains("\n\u{001b}[0m"))

  let never_cfg = @briar.RenderConfig::for_mode(true, @ansi.ColorMode::Never)
  assert_eq(never_cfg.color_level, @ansi.ColorLevel::None)
  assert_eq(never_cfg.hyperlinks, false)
  let always_cfg = @briar.RenderConfig::for_mode(false, @ansi.ColorMode::Always)
  assert_true(always_cfg.color_level.is_enabled())
  assert_eq(always_cfg.hyperlinks, true)
}

///|
test "combining marks, ZWJ emoji, surrogate pair end boundary, and zero-width insertion suggestions" {
  // Combining mark and ZWJ emoji width alignment.
  let comb_line = "let a = \"e\u{0301}\"; bad"
  assert_eq(@briar.display_col_offset(comb_line, 15), 13)
  assert_eq(@briar.display_span_width(comb_line, 10, 12), 1)
  let zwj = "👨‍👩‍👧‍👦"
  assert_eq(zwj.length(), 11)
  let zwj_line = "let s = \"\{zwj}\"; bad"
  assert_eq(@briar.display_col_offset(zwj_line, 24), 14)
  assert_eq(@briar.display_span_width(zwj_line, 10, 21), 2)
  assert_eq(@briar.display_col_offset("👍🏽x", 5), 2)
  assert_eq(@briar.display_col_offset("\u{2764}\u{fe0f}x", 3), 2)
  assert_eq(@briar.display_end_caret_offset(zwj, 12), 1)
  assert_eq(@briar.display_end_caret_offset("你好", 3), 3)

  // Exclusive end_col landing on a UTF-16 low surrogate advances past the full pair.
  assert_eq(@briar.display_span_width("👍x", 1, 2), 2)
  assert_eq(@briar.display_end_caret_offset("👍x", 2), 1)
  let emoji_cache = @briar.SourceCache::new()
  emoji_cache.add_file("emoji.mbt", "👍x\n")
  let sur_span = @briar.SourceSpan::new(
    "emoji.mbt",
    1,
    1,
    end_line=1,
    end_col=2,
  )
  let sur_rep = @briar.Report::error("E040", "bad token")
    .with_label(sur_span, "unexpected")
    .with_suggestion(sur_span, "ok", "replace with `ok`")
  assert_eq(
    @briar.render(sur_rep, emoji_cache),
    (
      #|Error: [E040] bad token
      #|───╭─[ emoji.mbt:1:1 ]
      #|   │
      #| 1 │ 👍x
      #|   │ ─┬
      #|   │  ╰─── unexpected
      #|   │ = help: replace with `ok`
      #| 1 │ - 👍x
      #| 1 │ + okx
      #|───╯
      #|
    ),
  )

  // Zero-width insertion spans insert without deleting existing characters.
  let ins_cache = @briar.SourceCache::new()
  ins_cache.add_file("ins.mbt", "let x = 1\n")
  let ins_sp = @briar.SourceSpan::insert("ins.mbt", 1, 5)
  assert_eq(ins_sp.start_col, 5)
  assert_eq(ins_sp.end_col, 5)
  let off_zero = ins_cache.span_from_offsets("ins.mbt", 4, 4)
  assert_eq(off_zero, ins_sp)
  let ins_rep = @briar.Report::error("E041", "binding must be mutable")
    .with_label(ins_sp, "insert `mut ` here")
    .with_suggestion(ins_sp, "mut ", "add `mut`")
  assert_eq(
    @briar.render(ins_rep, ins_cache),
    (
      #|Error: [E041] binding must be mutable
      #|───╭─[ ins.mbt:1:5 ]
      #|   │
      #| 1 │ let x = 1
      #|   │     ┬
      #|   │     ╰─── insert `mut ` here
      #|   │ = help: add `mut`
      #| 1 │ - let x = 1
      #| 1 │ + let mut x = 1
      #|───╯
      #|
    ),
  )

  // Tab expansion fast-path and custom tab width.
  assert_eq(@briar.expand_tabs("plain", tab_width=4), "plain")
  assert_eq(@briar.expand_tabs("\tx", tab_width=4), "    x")
  assert_eq(@briar.display_col_offset("\tx", 2, tab_width=4), 4)
}

///|
test "multiline collapse options, same-start context, missing endpoints, and empty-label suggestions" {
  // Configurable multiline collapse threshold and None (never collapse).
  let long_cache = @briar.SourceCache::new()
  long_cache.add_file("long.mbt", "l1\nl2\nl3\nl4\nl5\nl6\nl7")
  let ml_rep = @briar.Report::error("E010", "long span").with_label(
    @briar.SourceSpan::new("long.mbt", 1, 1, end_line=7, end_col=3),
    "ends here",
  )
  assert_eq(
    @briar.render(ml_rep, long_cache),
    (
      #|Error: [E010] long span
      #|───╭─[ long.mbt:1:1 ]
      #|   │
      #| 1 │   l1
      #|   │ ╭─^
      #| 2 │ │ l2
      #| 3 │ │ l3
      #|   │ │ ...
      #| 6 │ │ l6
      #| 7 │ │ l7
      #|   │ ╰──^ ends here
      #|───╯
      #|
    ),
  )
  let no_collapse = @briar.render(ml_rep, long_cache, config={
    ..@briar.RenderConfig::plain(),
    multiline_collapse: None,
  })
  assert_true(no_collapse.contains(" 4 │ │ l4\n"))
  assert_true(no_collapse.contains(" 5 │ │ l5\n"))
  assert_false(no_collapse.contains("..."))

  // Trailing context does not duplicate lines or emit spurious ellipsis before same-start multiline.
  let same_cache = @briar.SourceCache::new()
  same_cache.add_file("m.mbt", "l1\nl2\nl3\nl4\nl5\n")
  let same_rep = @briar.Report::error("E020", "same start")
    .with_label(
      @briar.SourceSpan::new("m.mbt", 2, 1, end_line=2, end_col=2),
      "single",
    )
    .with_secondary(
      @briar.SourceSpan::new("m.mbt", 2, 1, end_line=4, end_col=3),
      "multi",
    )
  assert_eq(
    @briar.render(same_rep, same_cache, config={
      ..@briar.RenderConfig::plain(),
      context_lines: 1,
    }),
    (
      #|Error: [E020] same start
      #|───╭─[ m.mbt:2:1 ]
      #|   │
      #| 1 │   l1
      #| 2 │   l2
      #|   │   ┬
      #|   │   ╰─── single
      #| 2 │   l2
      #|   │ ╭─^
      #| 3 │ │ l3
      #| 4 │ │ l4
      #|   │ ╰──^ multi
      #| 5 │   l5
      #|───╯
      #|
    ),
  )

  // Missing multiline endpoints: end beyond EOF closes rail without bogus `...` or gutter blowup.
  let short_cache = @briar.SourceCache::new()
  short_cache.add_file("short.mbt", "a\nb\nc")
  let oob_end = @briar.Report::error("E030", "unclosed").with_label(
    @briar.SourceSpan::new("short.mbt", 1, 1, end_line=1000, end_col=1),
    "",
  )
  assert_eq(
    @briar.render(oob_end, short_cache),
    (
      #|Error: [E030] unclosed
      #|───╭─[ short.mbt:1:1 ]
      #|   │
      #| 1 │   a
      #|   │ ╭─^
      #| 2 │ │ b
      #| 3 │ │ c
      #|   │ ╰───
      #|───╯
      #|
    ),
  )
  let oob_start = @briar.Report::error("E031", "missing start").with_label(
    @briar.SourceSpan::new("short.mbt", 10, 1, end_line=20, end_col=2),
    "unreachable",
  )
  assert_eq(
    @briar.render(oob_start, short_cache),
    (
      #|Error: [E031] missing start
      #|───╭─[ short.mbt:10:1 ]
      #|   │
      #|   │ unreachable
      #|───╯
      #|
    ),
  )

  // Empty labels with suggestions render inside a clean frame (no dangling unframed bar).
  let fix_cache = @briar.SourceCache::new()
  fix_cache.add_file("fix.mbt", "let foo = 1\n")
  let sug_only = @briar.Report::error("E010", "rename binding").with_suggestion(
    @briar.SourceSpan::new("fix.mbt", 1, 5, end_line=1, end_col=8),
    "bar",
    "use 'bar'",
  )
  assert_eq(
    @briar.render(sug_only, fix_cache),
    (
      #|Error: [E010] rename binding
      #|───╭─[ fix.mbt:1:5 ]
      #|   │ = help: use 'bar'
      #| 1 │ - let foo = 1
      #| 1 │ + let bar = 1
      #|───╯
      #|
    ),
  )
  assert_eq(
    @briar.render(sug_only, fix_cache, config=@briar.RenderConfig::gutter()),
    (
      #|error[E010]: rename binding
      #|  ──> fix.mbt:1:5
      #|   = help: use 'bar'
      #| 1 │ - let foo = 1
      #| 1 │ + let bar = 1
      #|
    ),
  )

  // Negative/zero RenderConfig fields clamp safely at render time without panicking.
  let clamped_cfg : @briar.RenderConfig = {
    ..@briar.RenderConfig::plain(),
    context_lines: -5,
    tab_width: 0,
    min_gutter_width: 0,
    multiline_collapse: Some(1),
  }
  let clamped_out = @briar.render(ml_rep, long_cache, config=clamped_cfg)
  assert_true(clamped_out.contains("──╭─[ long.mbt:1:1 ]\n"))
  assert_true(clamped_out.contains("..."))
}

///|
test "multi-file grouping, overlapping same-line labels, OSC-8 Windows paths, and ToJson" {
  let cache = @briar.SourceCache::new()
  cache.add_file(
    "a.mbt", "let first = 1\nlet second = first + bad\nlet third = 3",
  )
  cache.add_file("b.mbt", "pub fn helper() -> Int { 1 }")

  let multi = @briar.Report::error("E0202", "mismatched types")
    .with_secondary(
      @briar.SourceSpan::new("b.mbt", 1, 8, end_line=1, end_col=14),
      "defined in b.mbt",
    )
    .with_label(
      @briar.SourceSpan::new("a.mbt", 2, 22, end_line=2, end_col=25),
      "found String",
    )
    .with_secondary(
      @briar.SourceSpan::new("a.mbt", 1, 5, end_line=1, end_col=10),
      "first declared here",
    )
  assert_eq(
    @briar.render(multi, cache),
    (
      #|Error: [E0202] mismatched types
      #|───╭─[ a.mbt:2:22 ]
      #|   │
      #| 1 │ let first = 1
      #|   │     ----^ first declared here
      #| 2 │ let second = first + bad
      #|   │                      ─┬─
      #|   │                       ╰─── found String
      #|───├─[ b.mbt:1:8 ]
      #|   │
      #| 1 │ pub fn helper() -> Int { 1 }
      #|   │        -----^ defined in b.mbt
      #|───╯
      #|
    ),
  )

  // Overlapping same-line spans partition onto separate rows without collision.
  let overlap = @briar.Report::error("E0202", "overlapping spans")
    .with_label(
      @briar.SourceSpan::new("a.mbt", 2, 14, end_line=2, end_col=25),
      "whole addition",
    )
    .with_secondary(
      @briar.SourceSpan::new("a.mbt", 2, 22, end_line=2, end_col=25),
      "inner rhs",
    )
  assert_eq(
    @briar.render(overlap, cache),
    (
      #|Error: [E0202] overlapping spans
      #|───╭─[ a.mbt:2:14 ]
      #|   │
      #| 2 │ let second = first + bad
      #|   │              ─────┬─────
      #|   │                   ╰─── whole addition
      #|   │                      -┬-
      #|   │                       ╰─── inner rhs
      #|───╯
      #|
    ),
  )

  // Windows path OSC-8 encoding and relative path omission.
  let win_rep = @briar.Report::error("E2", "win").with_label(
    @briar.SourceSpan::new("C:\\my proj\\a.mbt", 3, 2, end_line=3, end_col=5),
    "here",
  )
  let win_out = @briar.render(
    win_rep,
    cache,
    config=@briar.RenderConfig::colored(
      @ansi.ColorLevel::Basic16,
      hyperlinks=true,
    ),
  )
  assert_true(win_out.contains("file:///C:/my%20proj/a.mbt#L3"))
  let rel_out = @briar.render(
    multi,
    cache,
    config=@briar.RenderConfig::colored(
      @ansi.ColorLevel::Basic16,
      hyperlinks=true,
    ),
  )
  assert_false(rel_out.contains("\u{001b}]8;;"))

  // Standard ToJson across all core types and Array[Report].
  let sp = @briar.SourceSpan::new("a.mbt", 2, 22, end_line=2, end_col=25)
  assert_eq(@briar.Severity::Warning.to_json(), @json.Json::string("warning"))
  assert_eq(
    @briar.Applicability::MaybeIncorrect.to_json(),
    @json.Json::string("maybe-incorrect"),
  )
  assert_true(sp.to_json().stringify().contains("\"start_line\":2"))
  let lbl = @briar.Label::primary(sp, "found String")
  assert_true(lbl.to_json().stringify().contains("\"primary\":true"))
  let sug = @briar.Suggestion::new(
    sp,
    "0",
    "use integer literal",
    applicability=@briar.Applicability::MaybeIncorrect,
  )
  assert_true(
    sug.to_json().stringify().contains("\"applicability\":\"maybe-incorrect\""),
  )
  let rep_with_sug = multi
    .with_note("checked operands")
    .with_suggestion(
      sp,
      "0",
      "use integer literal",
      applicability=@briar.Applicability::MaybeIncorrect,
    )
  let parsed = @json.parse(ToJson::to_json([rep_with_sug]).stringify())
  guard parsed is Array([Object(obj)]) else { fail("expected JSON array") }
  assert_eq(obj.get("code"), Some(@json.Json::string("E0202")))
  assert_eq(obj.get("severity"), Some(@json.Json::string("error")))
  assert_true(obj.contains("labels"))
  assert_true(obj.contains("suggestions"))
}

///|
test "wide glyphs partition adjacent labels, unloaded files skip ellipsis, and bare CR splits cleanly" {
  let cache = @briar.SourceCache::new()
  cache.add_file("wide.mbt", "ab\n")

  // Wide vbar ("||") with adjacent 1-col labeled spans must partition onto separate rows
  // so connectors and continuation lines never collide or misalign.
  let adj_rep = @briar.Report::error("E701", "adjacent wide glyphs")
    .with_label(
      @briar.SourceSpan::new("wide.mbt", 1, 1, end_line=1, end_col=2),
      "first\ncont1",
    )
    .with_secondary(
      @briar.SourceSpan::new("wide.mbt", 1, 2, end_line=1, end_col=3),
      "second\ncont2",
    )
  let wide_cfg : @briar.RenderConfig = {
    ..@briar.RenderConfig::plain(),
    glyphs: { ..@briar.Glyphs::rounded(), vbar: "||", tee_down: "TT", },
  }
  let wide_out = @briar.render(adj_rep, cache, config=wide_cfg)
  assert_true(wide_out.contains("╰─── first\n"))
  assert_true(wide_out.contains("     cont1\n"))
  assert_true(wide_out.contains("╰─── second\n"))
  assert_true(wide_out.contains("      cont2\n"))

  // Unloaded file with distant labels must not emit spurious vertical ellipsis.
  let missing_rep = @briar.Report::error("E702", "missing source")
    .with_label(
      @briar.SourceSpan::new("ghost.mbt", 10, 1, end_line=10, end_col=4),
      "first site",
    )
    .with_secondary(
      @briar.SourceSpan::new("ghost.mbt", 30, 1, end_line=30, end_col=4),
      "second site",
    )
  let missing_out = @briar.render(missing_rep, cache)
  assert_false(missing_out.contains("⋮"))
  assert_true(missing_out.contains("first site"))
  assert_true(missing_out.contains("second site"))

  // Bare CR in message, label, note, and replacement splits cleanly with zero '\r' leaked.
  let cr_rep = @briar.Report::error("E703", "line one\rline two")
    .with_label(
      @briar.SourceSpan::new("wide.mbt", 1, 1, end_line=1, end_col=2),
      "lbl a\rlbl b",
    )
    .with_note("note a\rnote b")
    .with_suggestion(
      @briar.SourceSpan::new("wide.mbt", 1, 1, end_line=1, end_col=2),
      "x\ry",
      "fix a\rfix b",
    )
  let cr_out = @briar.render(cr_rep, cache)
  assert_false(cr_out.contains("\r"))
  assert_true(cr_out.contains("line one\n  line two\n"))
  assert_true(cr_out.contains("lbl a\n"))
  assert_true(cr_out.contains("lbl b\n"))
  assert_true(cr_out.contains("note a\n"))
  assert_true(cr_out.contains("note b\n"))
  assert_true(cr_out.contains("fix a\n"))
  assert_true(cr_out.contains("fix b\n"))
}
