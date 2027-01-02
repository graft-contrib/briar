///|
/// Diagnostic severity level.
#derive(Eq, Debug)
pub(all) enum Severity {
  Error
  Warning
  Note
  Help
}

///|
/// Returns the lowercase protocol name of `Severity`.
pub fn Severity::as_str(self : Severity) -> String {
  match self {
    Error => "error"
    Warning => "warning"
    Note => "note"
    Help => "help"
  }
}

///|
/// Returns the title-case heading label used in boxed report headers.
pub fn Severity::title(self : Severity) -> String {
  match self {
    Error => "Error"
    Warning => "Warning"
    Note => "Note"
    Help => "Help"
  }
}

///|
pub impl ToJson for Severity with fn to_json(self) {
  Json::string(self.as_str())
}

///|
pub extend Severity with ToJson::{to_json}

///|
/// Confidence level for a structured fix-it `Suggestion`.
#derive(Eq, Debug)
pub(all) enum Applicability {
  MachineApplicable
  MaybeIncorrect
  HasPlaceholders
  Unspecified
}

///|
/// Returns the lowercase protocol name of `Applicability`.
pub fn Applicability::as_str(self : Applicability) -> String {
  match self {
    MachineApplicable => "machine-applicable"
    MaybeIncorrect => "maybe-incorrect"
    HasPlaceholders => "has-placeholders"
    Unspecified => "unspecified"
  }
}

///|
pub impl ToJson for Applicability with fn to_json(self) {
  Json::string(self.as_str())
}

///|
pub extend Applicability with ToJson::{to_json}

///|
/// A structured source replacement suggestion attached to a `Report`.
#derive(Eq, Debug)
pub(all) struct Suggestion {
  span : SourceSpan
  replacement : String
  message : String
  applicability : Applicability
}

///|
/// Constructs a `Suggestion`.
pub fn Suggestion::new(
  span : SourceSpan,
  replacement : String,
  message : String,
  applicability~ : Applicability = Applicability::MachineApplicable,
) -> Suggestion {
  { span, replacement, message, applicability, }
}

///|
pub impl ToJson for Suggestion with fn to_json(self) {
  let entries = span_json_entries(self.span)
  entries.push(("replacement", Json::string(self.replacement)))
  entries.push(("message", Json::string(self.message)))
  entries.push(("applicability", self.applicability.to_json()))
  Json::object(Map(entries))
}

///|
pub extend Suggestion with ToJson::{to_json}

///|
/// A source-anchored annotation attached to a `Report`.
#derive(Eq, Debug)
pub(all) struct Label {
  span : SourceSpan
  message : String
  primary : Bool
  color : @ansi.AnsiColor?
}

///|
/// Constructs a primary `Label`.
pub fn Label::primary(
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Label {
  { span, message, primary: true, color, }
}

///|
/// Constructs a secondary `Label`.
pub fn Label::secondary(
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Label {
  { span, message, primary: false, color, }
}

///|
/// Returns a copy of this label with an explicit ANSI color override.
pub fn Label::with_color(self : Label, color : @ansi.AnsiColor) -> Label {
  { ..self, color: Some(color), }
}

///|
pub impl ToJson for Label with fn to_json(self) {
  let entries = span_json_entries(self.span)
  entries.push(("message", Json::string(self.message)))
  entries.push(("primary", Json::boolean(self.primary)))
  Json::object(Map(entries))
}

///|
pub extend Label with ToJson::{to_json}

///|
/// Structured compiler or tool diagnostic for terminal rendering and JSON serialization.
#derive(Eq, Debug)
pub(all) struct Report {
  severity : Severity
  code : String
  message : String
  labels : Array[Label]
  notes : Array[String]
  helps : Array[String]
  suggestions : Array[Suggestion]
}

///|
fn make_report(severity : Severity, code : String, message : String) -> Report {
  {
    severity,
    code,
    message,
    labels: [],
    notes: [],
    helps: [],
    suggestions: [],
  }
}

///|
fn[T] append_copy(xs : Array[T], item : T) -> Array[T] {
  if xs.is_empty() {
    [item]
  } else {
    let next = xs.copy()
    next.push(item)
    next
  }
}

///|
/// Constructs an error `Report`.
pub fn Report::error(code : String, message : String) -> Report {
  make_report(Severity::Error, code, message)
}

///|
/// Constructs a warning `Report`.
pub fn Report::warning(code : String, message : String) -> Report {
  make_report(Severity::Warning, code, message)
}

///|
/// Constructs a note `Report`.
pub fn Report::note(code : String, message : String) -> Report {
  make_report(Severity::Note, code, message)
}

///|
/// Constructs a help `Report`.
pub fn Report::help(code : String, message : String) -> Report {
  make_report(Severity::Help, code, message)
}

///|
/// Appends a primary span label in place without copying the label array.
pub fn Report::push_label(
  self : Report,
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Unit {
  self.labels.push(Label::primary(span, message, color?))
}

///|
/// Appends a secondary span label in place without copying the label array.
pub fn Report::push_secondary(
  self : Report,
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Unit {
  self.labels.push(Label::secondary(span, message, color?))
}

///|
/// Appends a note footer line in place without copying the notes array.
pub fn Report::push_note(self : Report, note : String) -> Unit {
  self.notes.push(note)
}

///|
/// Appends a help footer line in place without copying the helps array.
pub fn Report::push_help(self : Report, help : String) -> Unit {
  self.helps.push(help)
}

///|
/// Appends a structured fix-it `Suggestion` in place.
pub fn Report::push_suggestion(
  self : Report,
  span : SourceSpan,
  replacement : String,
  message : String,
  applicability~ : Applicability = Applicability::MachineApplicable,
) -> Unit {
  self.suggestions.push(
    Suggestion::new(span, replacement, message, applicability~),
  )
}

///|
/// Appends a primary span label and returns the updated `Report`.
pub fn Report::with_label(
  self : Report,
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Report {
  {
    ..self,
    labels: append_copy(self.labels, Label::primary(span, message, color?)),
  }
}

///|
/// Appends a secondary span label and returns the updated `Report`.
pub fn Report::with_secondary(
  self : Report,
  span : SourceSpan,
  message : String,
  color? : @ansi.AnsiColor,
) -> Report {
  {
    ..self,
    labels: append_copy(self.labels, Label::secondary(span, message, color?)),
  }
}

///|
/// Appends a note footer line and returns the updated `Report`.
pub fn Report::with_note(self : Report, note : String) -> Report {
  { ..self, notes: append_copy(self.notes, note), }
}

///|
/// Appends a help footer line and returns the updated `Report`.
pub fn Report::with_help(self : Report, help : String) -> Report {
  { ..self, helps: append_copy(self.helps, help), }
}

///|
/// Appends a structured fix-it `Suggestion` and returns the updated `Report`.
pub fn Report::with_suggestion(
  self : Report,
  span : SourceSpan,
  replacement : String,
  message : String,
  applicability~ : Applicability = Applicability::MachineApplicable,
) -> Report {
  let sug = Suggestion::new(span, replacement, message, applicability~)
  { ..self, suggestions: append_copy(self.suggestions, sug), }
}

///|
pub impl ToJson for Report with fn to_json(self) {
  Json::object(
    Map([
      ("severity", self.severity.to_json()),
      ("code", Json::string(self.code)),
      ("message", Json::string(self.message)),
      ("labels", Json::array(self.labels.map(fn(lbl) { lbl.to_json() }))),
      ("notes", Json::array(self.notes.map(fn(s) { Json::string(s) }))),
      ("helps", Json::array(self.helps.map(fn(s) { Json::string(s) }))),
      ("suggestions", Json::array(self.suggestions.map(fn(s) { s.to_json() }))),
    ]),
  )
}

///|
pub extend Report with ToJson::{to_json}
