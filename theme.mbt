///|
/// Overall visual layout used when rendering diagnostics.
#derive(Eq, Debug)
pub(all) enum DisplayStyle {
  Boxed
  Gutter
  Compact
}

///|
/// Horizontal attachment point along a labeled span for vertical connectors and carets.
#derive(Eq, Debug)
pub(all) enum LabelAttach {
  Start
  Middle
  End
}

///|
/// Character glyphs used for frames, gutters, underlines, connectors, and diff markers.
#derive(Eq, Debug)
pub(all) struct Glyphs {
  hbar : String
  vbar : String
  top_left : String
  mid_left : String
  bot_left : String
  bot_right : String
  tee_down : String
  ellipsis : String
  collapse : String
  primary_underline : String
  primary_caret : String
  secondary_underline : String
  secondary_caret : String
  arrow_tail : String
  header_open : String
  header_close : String
  file_pointer : String
  footer_prefix : String
  diff_remove : String
  diff_add : String
}

///|
/// Light Unicode box-drawing glyphs with rounded corners.
pub fn Glyphs::rounded() -> Glyphs {
  {
    hbar: "─",
    vbar: "│",
    top_left: "╭",
    mid_left: "├",
    bot_left: "╰",
    bot_right: "╯",
    tee_down: "┬",
    ellipsis: "⋮",
    collapse: "...",
    primary_underline: "─",
    primary_caret: "^",
    secondary_underline: "-",
    secondary_caret: "^",
    arrow_tail: "───",
    header_open: "[ ",
    header_close: " ]",
    file_pointer: "──>",
    footer_prefix: "= ",
    diff_remove: "-",
    diff_add: "+",
  }
}

///|
/// Light Unicode box-drawing glyphs with square corners.
pub fn Glyphs::square() -> Glyphs {
  { ..Glyphs::rounded(), top_left: "┌", bot_left: "└", bot_right: "┘", }
}

///|
/// Heavy Unicode box-drawing glyphs.
pub fn Glyphs::heavy() -> Glyphs {
  {
    ..Glyphs::rounded(),
    hbar: "━",
    vbar: "┃",
    top_left: "┏",
    mid_left: "┣",
    bot_left: "┗",
    bot_right: "┛",
    tee_down: "┳",
    primary_underline: "━",
    arrow_tail: "━━━",
    file_pointer: "━━>",
  }
}

///|
/// Double-line Unicode box-drawing glyphs.
pub fn Glyphs::double() -> Glyphs {
  {
    ..Glyphs::rounded(),
    hbar: "═",
    vbar: "║",
    top_left: "╔",
    mid_left: "╠",
    bot_left: "╚",
    bot_right: "╝",
    tee_down: "╦",
    primary_underline: "═",
    arrow_tail: "═══",
    file_pointer: "══>",
  }
}

///|
/// Pure 7-bit ASCII glyphs for monochrome terminals and ASCII-only logs.
pub fn Glyphs::ascii() -> Glyphs {
  {
    hbar: "-",
    vbar: "|",
    top_left: "+",
    mid_left: "|",
    bot_left: "`",
    bot_right: "+",
    tee_down: "^",
    ellipsis: ":",
    collapse: "...",
    primary_underline: "^",
    primary_caret: "^",
    secondary_underline: "-",
    secondary_caret: "^",
    arrow_tail: "---",
    header_open: "[ ",
    header_close: " ]",
    file_pointer: "-->",
    footer_prefix: "= ",
    diff_remove: "-",
    diff_add: "+",
  }
}

///|
/// ANSI color and text styles applied to each semantic element of a rendered diagnostic.
#derive(Eq, Debug)
pub(all) struct Theme {
  error : @ansi.Style
  warning : @ansi.Style
  note : @ansi.Style
  help : @ansi.Style
  message : @ansi.Style
  frame : @ansi.Style
  line_number : @ansi.Style
  source : @ansi.Style
  context : @ansi.Style
  note_tag : @ansi.Style
  help_tag : @ansi.Style
  diff_remove : @ansi.Style
  diff_add : @ansi.Style
  secondary_palette : Array[@ansi.Style]
}

///|
/// Default 16-color terminal palette with distinct severity, frame, and secondary label colors.
pub fn Theme::default() -> Theme {
  {
    error: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightRed),
    warning: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightYellow),
    note: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightCyan),
    help: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightGreen),
    message: @ansi.Style::new().bold(),
    frame: @ansi.Style::new().fg(@ansi.AnsiColor::BrightBlack),
    line_number: @ansi.Style::new().fg(@ansi.AnsiColor::BrightBlack),
    source: @ansi.Style::new(),
    context: @ansi.Style::new().dim(),
    note_tag: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightCyan),
    help_tag: @ansi.Style::new().bold().fg(@ansi.AnsiColor::BrightGreen),
    diff_remove: @ansi.Style::new().fg(@ansi.AnsiColor::BrightRed),
    diff_add: @ansi.Style::new().fg(@ansi.AnsiColor::BrightGreen),
    secondary_palette: [
      @ansi.Style::new().fg(@ansi.AnsiColor::BrightCyan),
      @ansi.Style::new().fg(@ansi.AnsiColor::BrightBlue),
      @ansi.Style::new().fg(@ansi.AnsiColor::BrightMagenta),
      @ansi.Style::new().fg(@ansi.AnsiColor::BrightGreen),
      @ansi.Style::new().fg(@ansi.AnsiColor::BrightYellow),
    ],
  }
}

///|
/// Unstyled theme with empty styles and an empty secondary palette.
pub fn Theme::plain() -> Theme {
  let empty = @ansi.Style::new()
  {
    error: empty,
    warning: empty,
    note: empty,
    help: empty,
    message: empty,
    frame: empty,
    line_number: empty,
    source: empty,
    context: empty,
    note_tag: empty,
    help_tag: empty,
    diff_remove: empty,
    diff_add: empty,
    secondary_palette: [],
  }
}

///|
/// Rendering configuration controlling display layout, glyphs, theme, color downgrade,
/// hyperlinks, label attachment, underlines, context lines, tab width, gutter width,
/// and multiline span collapsing.
#derive(Eq, Debug)
pub(all) struct RenderConfig {
  color_level : @ansi.ColorLevel
  hyperlinks : Bool
  display_style : DisplayStyle
  glyphs : Glyphs
  theme : Theme
  label_attach : LabelAttach
  underlines : Bool
  context_lines : Int32
  tab_width : Int32
  min_gutter_width : Int32
  multiline_collapse : Int32?
}

///|
/// Plain monochrome boxed configuration (safe for tests, pipes, and `NO_COLOR`).
pub fn RenderConfig::plain() -> RenderConfig {
  {
    color_level: @ansi.ColorLevel::None,
    hyperlinks: false,
    display_style: DisplayStyle::Boxed,
    glyphs: Glyphs::rounded(),
    theme: Theme::default(),
    label_attach: LabelAttach::Middle,
    underlines: true,
    context_lines: 0,
    tab_width: 2,
    min_gutter_width: 2,
    multiline_collapse: Some(6),
  }
}

///|
/// Colored boxed configuration targeting `color_level`.
pub fn RenderConfig::colored(
  color_level : @ansi.ColorLevel,
  hyperlinks~ : Bool = false,
) -> RenderConfig {
  { ..RenderConfig::plain(), color_level, hyperlinks, }
}

///|
/// Pure-ASCII boxed configuration for dumb terminals or ASCII-only CI logs.
pub fn RenderConfig::ascii(
  color_level~ : @ansi.ColorLevel = @ansi.ColorLevel::None,
) -> RenderConfig {
  { ..RenderConfig::plain(), color_level, glyphs: Glyphs::ascii(), }
}

///|
/// Borderless vertical-gutter configuration with inline underline labels.
pub fn RenderConfig::gutter(
  color_level~ : @ansi.ColorLevel = @ansi.ColorLevel::None,
) -> RenderConfig {
  { ..RenderConfig::plain(), color_level, display_style: DisplayStyle::Gutter, }
}

///|
/// Compact one-line-per-diagnostic configuration (`file:line:col: severity[code]: message`).
pub fn RenderConfig::compact(
  color_level~ : @ansi.ColorLevel = @ansi.ColorLevel::None,
) -> RenderConfig {
  {
    ..RenderConfig::plain(),
    color_level,
    display_style: DisplayStyle::Compact,
  }
}

///|
/// Resolves `@ansi.ColorMode` against `is_tty` into a `RenderConfig` with matching
/// color level and OSC-8 hyperlink enablement.
pub fn RenderConfig::for_mode(
  is_tty : Bool,
  mode : @ansi.ColorMode,
) -> RenderConfig {
  let lvl = @ansi.resolve_color_level(mode, is_tty)
  RenderConfig::colored(lvl, hyperlinks=lvl.is_enabled())
}
