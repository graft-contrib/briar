///|
/// Trait implemented by domain errors and diagnostics that project into a
/// structured `Report` for terminal rendering or JSON serialization.
///
/// Source text remains owned externally in `SourceCache`, keeping domain
/// `suberror` types lightweight and decoupled from terminal rendering.
pub(open) trait Diagnostic {
  fn to_report(Self) -> Report
}

///|
pub impl Diagnostic for Report with fn to_report(self) {
  self
}

///|
pub extend Report with Diagnostic::{to_report}

///|
/// Streams a `Diagnostic` into `out` (`&Logger`) against `cache` using `config`.
pub fn[T : Diagnostic] write(
  diag : T,
  cache : SourceCache,
  out : &Logger,
  config~ : RenderConfig = RenderConfig::plain(),
) -> Unit {
  write_report_impl(diag.to_report(), cache, config, out)
}

///|
/// Streams multiple `Diagnostic` values into `out` (`&Logger`), separated by
/// blank lines (or directly concatenated in `DisplayStyle::Compact`).
pub fn[T : Diagnostic] write_all(
  diags : Array[T],
  cache : SourceCache,
  out : &Logger,
  config~ : RenderConfig = RenderConfig::plain(),
) -> Unit {
  for i, diag in diags {
    if i > 0 && !(config.display_style is Compact) {
      Logger::write_char(out, '\n')
    }
    write_report_impl(diag.to_report(), cache, config, out)
  }
}

///|
/// Renders a `Diagnostic` against `cache` according to `config`.
pub fn[T : Diagnostic] render(
  diag : T,
  cache : SourceCache,
  config~ : RenderConfig = RenderConfig::plain(),
) -> String {
  let buf = StringBuilder()
  write(diag, cache, buf, config~)
  buf.to_string()
}

///|
/// Renders multiple `Diagnostic` values separated by blank lines (or directly
/// concatenated in `DisplayStyle::Compact`).
pub fn[T : Diagnostic] render_all(
  diags : Array[T],
  cache : SourceCache,
  config~ : RenderConfig = RenderConfig::plain(),
) -> String {
  let buf = StringBuilder()
  write_all(diags, cache, buf, config~)
  buf.to_string()
}
