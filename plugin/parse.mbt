///|
const BRIAR_PKG : String = "graft-contrib/briar"

///|
priv struct ParsedArg {
  key : String?
  value : @elab.Syntax
}

///|
priv struct DiagOptions {
  show : Bool
  explicit_pkg : String?
  span_fn : String?
  code : String?
  severity : String?
  msg : String?
  notes : Array[String]
  helps : Array[String]
  custom : String?
}

///|
priv struct FieldTable {
  fields : Array[(String?, @elab.Ty)]
  owner : String
}

///|
priv enum TemplatePart {
  Literal(String)
  FieldRef(String)
  PosRef(Int32)
}

///|
priv enum SpanRef {
  Named(String)
  Pos(Int32)
}

///|
priv struct LabelSpec {
  span_ref : SpanRef
  message : Array[TemplatePart]
  primary : Bool
  opt : Bool
  span_fn : String?
}

///|
priv struct SuggestSpec {
  span_ref : SpanRef
  replacement : Array[TemplatePart]
  message : Array[TemplatePart]
  applicability : String
  opt : Bool
  span_fn : String?
}

///|
priv enum VariantKind {
  Report(severity~ : String, code~ : String, msg~ : Array[TemplatePart])
  TransparentDefault
  TransparentField(SpanRef)
  Custom(String)
}

///|
priv struct VariantSpec {
  name : String
  kind : VariantKind
  labels : Array[LabelSpec]
  notes : Array[Array[TemplatePart]]
  helps : Array[Array[TemplatePart]]
  suggests : Array[SuggestSpec]
}

///|
fn fail_diag(msg : String, span : @elab.Span) -> @elab.ElabFail {
  @elab.ElabFail::Failed(@elab.Diag::error(msg, span~))
}

///|
fn is_alpha_cu(cu : Int32) -> Bool {
  (cu >= 0x41 && cu <= 0x5a) || (cu >= 0x61 && cu <= 0x7a)
}

///|
fn is_digit_cu(cu : Int32) -> Bool {
  cu >= 0x30 && cu <= 0x39
}

///|
fn is_ident_start_cu(cu : Int32) -> Bool {
  is_alpha_cu(cu) || cu == 0x5f
}

///|
fn is_ident_char_cu(cu : Int32) -> Bool {
  is_alpha_cu(cu) || is_digit_cu(cu) || cu == 0x5f
}

///|
fn is_valid_ident(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  if !is_ident_start_cu(s.code_unit_at(0).to_int()) {
    return false
  }
  for i in 1..<s.length() {
    if !is_ident_char_cu(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn filter_briar_attrs(
  attrs : Array[@elab.AttrView],
  macro_alias : String,
) -> Array[@elab.AttrView] {
  let out : Array[@elab.AttrView] = []
  for a in attrs {
    if a.pkg == "briar" ||
      a.pkg == BRIAR_PKG ||
      a.pkg == "graft-contrib/briar/plugin" ||
      (!macro_alias.is_empty() && a.pkg == macro_alias) {
      out.push(a)
    }
  }
  out
}

///|
fn parse_attr_args_syntax(
  args : @elab.Syntax,
) -> Result[Array[ParsedArg], String] {
  let raw_args = @schema.parse_attr_args(args) catch {
    @elab.ElabFail::Failed(diag) => return Err("briar: \{diag.message}")
    _ => return Err("briar: malformed attribute arguments")
  }
  let out : Array[ParsedArg] = []
  for arg in raw_args {
    match arg {
      @schema.AttrArg::Pos(raw~, span~) =>
        out.push({ key: None, value: @elab.Syntax::from_raw(raw, span~), })
      @schema.AttrArg::Kv(key~, val~, val_span~, ..) =>
        out.push({
          key: Some(key),
          value: @elab.Syntax::from_raw(val, span=val_span),
        })
    }
  }
  Ok(out)
}

///|
fn normalize_pkg_alias(raw : String) -> String {
  let mut t = raw.trim().to_owned()
  if t.has_prefix("@") {
    t = t.clamped_view(start=1, end=t.length()).to_owned()
  }
  if t.has_suffix(".") {
    t = t.clamped_view(start=0, end=t.length() - 1).to_owned()
  }
  t
}

///|
fn validate_diag_code(
  code : String,
  owner_desc : String,
) -> Result[String, String] {
  for i in 0..<code.length() {
    let cu = code.code_unit_at(i).to_int()
    if cu <= 0x20 || cu == 0x7f || cu == 0x5b || cu == 0x5d || cu == 0x22 {
      return Err(
        "briar: invalid diagnostic code '\{code}' on \{owner_desc} (codes must not contain whitespace, control characters, quotes, or brackets)",
      )
    }
  }
  Ok(code)
}

///|
fn parse_bool_val(key : String, val : @elab.Syntax) -> Result[Bool, String] {
  if val.as_bool_lit() is Some(b) {
    return Ok(b)
  }
  let trimmed = val.raw.trim().to_owned()
  let unquoted = @elab.unescape_string_lit(trimmed).unwrap_or(trimmed)
  match @elab.parse_bool_lit(unquoted) {
    Some(b) => Ok(b)
    None =>
      Err("briar: option '\{key}' expects true or false, got '\{trimmed}'")
  }
}

///|
fn parse_severity_str(raw : String) -> Result[String, String] {
  let s = match @elab.unescape_string_lit(raw.trim().to_owned()) {
    Some(u) => u
    None => raw.trim().to_owned()
  }
  match s {
    "error" | "Error" => Ok("error")
    "warning" | "warn" | "Warning" => Ok("warning")
    "note" | "Note" => Ok("note")
    "help" | "Help" => Ok("help")
    other =>
      Err(
        "briar: invalid severity '\{other}' (expected error, warning, note, or help)",
      )
  }
}

///|
fn parse_severity_val(val : @elab.Syntax) -> Result[String, String] {
  match val.as_str_lit() {
    Some(s) => parse_severity_str(s)
    None => parse_severity_str(val.raw)
  }
}

///|
fn parse_applicability_val(val : @elab.Syntax) -> Result[String, String] {
  let s = match val.as_str_lit() {
    Some(u) => u
    None => {
      let trimmed = val.raw.trim().to_owned()
      @elab.unescape_string_lit(trimmed).unwrap_or(trimmed)
    }
  }
  match s {
    "MachineApplicable" | "machine-applicable" | "machine_applicable" =>
      Ok("MachineApplicable")
    "MaybeIncorrect" | "maybe-incorrect" | "maybe_incorrect" =>
      Ok("MaybeIncorrect")
    "HasPlaceholders" | "has-placeholders" | "has_placeholders" =>
      Ok("HasPlaceholders")
    "Unspecified" | "unspecified" => Ok("Unspecified")
    other =>
      Err(
        "briar: invalid applicability '\{other}' (expected MachineApplicable, MaybeIncorrect, HasPlaceholders, or Unspecified)",
      )
  }
}

///|
fn parse_string_val(key : String, val : @elab.Syntax) -> Result[String, String] {
  if val.as_str_lit() is Some(s) {
    return Ok(s)
  }
  let trimmed = val.raw.trim().to_owned()
  match @elab.unescape_string_lit(trimmed) {
    Some(s) => Ok(s)
    None =>
      Err("briar: option '\{key}' expects a quoted string, got '\{trimmed}'")
  }
}

///|
fn diagnostic_schema() -> @schema.AttrSchema {
  @schema.AttrSchema::new("briar.diagnostic", keys=[
    @schema.AttrKeySpec::new(
      "show",
      Enum(choices=["true", "false"]),
      doc="Also derive `Show` for this diagnostic type (default true).",
    ),
    @schema.AttrKeySpec::new(
      "pkg",
      Str,
      doc="Override `@briar` package qualifier.",
    ),
    @schema.AttrKeySpec::new(
      "span_fn",
      Str,
      doc="Adapter converting custom span fields to `SourceSpan`.",
    ),
    @schema.AttrKeySpec::new("code", Str, doc="Diagnostic error code."),
    @schema.AttrKeySpec::new(
      "severity",
      Enum(choices=[
        "error", "Error", "warning", "warn", "Warning", "note", "Note", "help", "Help",
      ]),
      doc="Diagnostic severity level.",
    ),
    @schema.AttrKeySpec::new(
      "msg",
      Str,
      aliases=["message"],
      doc="Primary diagnostic message template.",
    ),
    @schema.AttrKeySpec::new(
      "note",
      Str,
      repeatable=true,
      doc="Additional diagnostic note template (repeatable).",
    ),
    @schema.AttrKeySpec::new(
      "help",
      Str,
      repeatable=true,
      doc="Additional diagnostic help template (repeatable).",
    ),
    @schema.AttrKeySpec::new(
      "custom",
      Str,
      doc="Custom function returning `Report`.",
    ),
  ])
}

///|
fn parse_diag_options(
  args : @elab.Syntax,
  fallback_span : @elab.Span,
) -> (DiagOptions, @schema.ParsedAttr) raise @elab.ElabFail {
  let parsed = diagnostic_schema().parse(args)
  let show = match parsed.get_str("show") {
    Some("false") => false
    _ => true
  }
  let explicit_pkg : String? = match parsed.get_str("pkg") {
    Some(s) => Some(normalize_pkg_alias(s))
    None => None
  }
  let span_fn : String? = match parsed.get_str("span_fn") {
    Some(s) => {
      let t = s.trim().to_owned()
      if t.is_empty() {
        let sp = parsed.value_span("span_fn").unwrap_or(fallback_span)
        raise fail_diag("briar: option 'span_fn' must not be empty", sp)
      }
      Some(t)
    }
    None => None
  }
  let code : String? = match parsed.get_str("code") {
    Some(s) =>
      match validate_diag_code(s, "#@briar.diagnostic") {
        Ok(c) => Some(c)
        Err(e) => {
          let sp = parsed.value_span("code").unwrap_or(fallback_span)
          raise fail_diag(e, sp)
        }
      }
    None => None
  }
  let severity : String? = match parsed.get_str("severity") {
    Some(s) =>
      match parse_severity_str(s) {
        Ok(norm) => Some(norm)
        Err(e) => {
          let sp = parsed.value_span("severity").unwrap_or(fallback_span)
          raise fail_diag(e, sp)
        }
      }
    None => None
  }
  let msg = parsed.get_str("msg")
  let notes = parsed.get_strs("note")
  let helps = parsed.get_strs("help")
  let custom : String? = match parsed.get_str("custom") {
    Some(s) => {
      let t = s.trim().to_owned()
      if t.is_empty() {
        let sp = parsed.value_span("custom").unwrap_or(fallback_span)
        raise fail_diag("briar: option 'custom' must not be empty", sp)
      }
      Some(t)
    }
    None => None
  }
  if custom is Some(_) &&
    (
      code is Some(_) ||
      severity is Some(_) ||
      msg is Some(_) ||
      !notes.is_empty() ||
      !helps.is_empty()
    ) {
    let sp = parsed.value_span("custom").unwrap_or(fallback_span)
    raise fail_diag(
      "briar: #@briar.diagnostic option 'custom' cannot be combined with code, severity, msg, note, or help",
      sp,
    )
  }
  (
    { show, explicit_pkg, span_fn, code, severity, msg, notes, helps, custom, },
    parsed,
  )
}

///|
fn FieldTable::available_fields_summary(self : FieldTable) -> String {
  if self.fields.is_empty() {
    return "no fields"
  }
  let names : Array[String] = []
  for i, f in self.fields {
    match f.0 {
      Some(lbl) => names.push(lbl)
      None => names.push("\{i}")
    }
  }
  "available fields: " + names.join(", ")
}

///|
fn FieldTable::parse_template(
  self : FieldTable,
  tmpl : String,
) -> Result[Array[TemplatePart], String] {
  let parts : Array[TemplatePart] = []
  let lit_buf = StringBuilder()
  let n = tmpl.length()
  let mut i : Int32 = 0
  while i < n {
    let cu = tmpl.code_unit_at(i).to_int()
    if cu == 0x7b {
      if i + 1 < n && tmpl.code_unit_at(i + 1).to_int() == 0x7b {
        lit_buf.write_char('{')
        i += 2
        continue
      }
      let lit_so_far = lit_buf.to_string()
      if !lit_so_far.is_empty() {
        parts.push(Literal(lit_so_far))
        lit_buf.reset()
      }
      let start = i + 1
      let mut j = start
      while j < n && tmpl.code_unit_at(j).to_int() != 0x7d {
        j += 1
      }
      if j >= n {
        return Err("briar: unclosed '{' in template '\{tmpl}' on \{self.owner}")
      }
      let key = tmpl.clamped_view(start~, end=j).to_owned().trim().to_owned()
      if key.is_empty() {
        return Err(
          "briar: empty placeholder '{}' in template '\{tmpl}' on \{self.owner}",
        )
      }
      match @elab.parse_non_neg_int(key) {
        Some(idx) => {
          if idx >= self.fields.length() {
            return Err(
              "briar: placeholder '{\{idx}}' out of range on \{self.owner} (arity \{self.fields.length()})",
            )
          }
          parts.push(PosRef(idx))
        }
        None => {
          if !is_valid_ident(key) {
            return Err(
              "briar: invalid placeholder '{\{key}}' in template '\{tmpl}' on \{self.owner}",
            )
          }
          let mut found = false
          for f in self.fields {
            if f.0 == Some(key) {
              found = true
              break
            }
          }
          if !found {
            let avail = self.available_fields_summary()
            return Err(
              "briar: unknown field '\{key}' in template '\{tmpl}' on \{self.owner} (\{avail})",
            )
          }
          parts.push(FieldRef(key))
        }
      }
      i = j + 1
    } else if cu == 0x7d {
      if i + 1 < n && tmpl.code_unit_at(i + 1).to_int() == 0x7d {
        lit_buf.write_char('}')
        i += 2
        continue
      }
      return Err("briar: unmatched '}' in template '\{tmpl}' on \{self.owner}")
    } else {
      i = @elab.write_utf16_scalar(lit_buf, tmpl, i)
    }
  }
  let rem = lit_buf.to_string()
  if !rem.is_empty() {
    parts.push(Literal(rem))
  }
  Ok(parts)
}

///|
fn FieldTable::resolve_field_ref(
  self : FieldTable,
  val : @elab.Syntax,
  field_kind : String,
  index_kind : String,
) -> Result[SpanRef, String] {
  if val.as_int_lit() is Some(n) {
    let idx = n.to_int()
    if idx < 0 || idx >= self.fields.length() {
      return Err(
        "briar: \{index_kind} \{idx} out of range on \{self.owner} (arity \{self.fields.length()})",
      )
    }
    return Ok(Pos(idx))
  }
  let t = match val.as_ident() {
    Some(id) => id.name
    None => val.raw.trim().to_owned()
  }
  match @elab.parse_non_neg_int(t) {
    Some(idx) =>
      if idx >= self.fields.length() {
        Err(
          "briar: \{index_kind} \{idx} out of range on \{self.owner} (arity \{self.fields.length()})",
        )
      } else {
        Ok(Pos(idx))
      }
    None => {
      if !is_valid_ident(t) {
        return Err(
          "briar: invalid \{field_kind} reference '\{t}' on \{self.owner}",
        )
      }
      for f in self.fields {
        if f.0 == Some(t) {
          return Ok(Named(t))
        }
      }
      let avail = self.available_fields_summary()
      Err("briar: unknown \{field_kind} '\{t}' on \{self.owner} (\{avail})")
    }
  }
}

///|
fn FieldTable::resolve_span_ref(
  self : FieldTable,
  val : @elab.Syntax,
) -> Result[SpanRef, String] {
  self.resolve_field_ref(val, "span field", "span index")
}

///|
fn FieldTable::resolve_delegation_ref(
  self : FieldTable,
  val : @elab.Syntax,
) -> Result[SpanRef, String] {
  self.resolve_field_ref(val, "delegation field", "delegation field index")
}

///|
fn is_non_span_primitive(ty : @elab.Ty) -> Bool {
  match ty {
    Prim(_) => true
    @elab.Ty::Named({ pkg: "", name, }, []) =>
      match name {
        "Int"
        | "Int32"
        | "Int64"
        | "Int16"
        | "UInt"
        | "UInt32"
        | "UInt64"
        | "UInt16"
        | "Bool"
        | "String"
        | "Double"
        | "Float"
        | "Char"
        | "Byte"
        | "Unit"
        | "Bytes" => true
        _ => false
      }
    _ => false
  }
}

///|
fn unwrap_optional_ty(ty : @elab.Ty) -> (Bool, @elab.Ty) {
  match ty.unwrap_option() {
    Some(inner) => (true, inner)
    None =>
      match ty {
        @elab.Ty::Named({ pkg: "", name: "Option", }, [inner]) => (true, inner)
        _ => (false, ty)
      }
  }
}

///|
fn FieldTable::validate_span_field_type(
  self : FieldTable,
  sr : SpanRef,
  opt : Bool,
  span_fn : String?,
) -> Result[Unit, String] {
  let (field_desc, fty) = match sr {
    Pos(idx) =>
      if idx >= 0 && idx < self.fields.length() {
        let f = self.fields[idx]
        (f.0.unwrap_or("\{idx}"), f.1)
      } else {
        return Ok(())
      }
    Named(name) => {
      let mut found : @elab.Ty? = None
      for f in self.fields {
        if f.0 == Some(name) {
          found = Some(f.1)
          break
        }
      }
      match found {
        Some(t) => (name, t)
        None => return Ok(())
      }
    }
  }
  if fty is Error {
    return Ok(())
  }
  let (is_opt, inner) = unwrap_optional_ty(fty)
  if opt && !is_opt {
    return Err(
      "briar: opt=true on span field '\{field_desc}' in \{self.owner} requires an optional type (got '\{fty.to_source()}')",
    )
  }
  if !opt && is_opt {
    return Err(
      "briar: span field '\{field_desc}' in \{self.owner} has optional type '\{fty.to_source()}'; add opt=true",
    )
  }
  if span_fn is None && is_non_span_primitive(inner) {
    return Err(
      "briar: span field '\{field_desc}' in \{self.owner} has primitive type '\{inner.to_source()}' which is not a SourceSpan (pass span_fn=\"...\" to convert)",
    )
  }
  Ok(())
}

///|
fn FieldTable::parse_header_attr(
  self : FieldTable,
  attr_name : String,
  default_severity : String,
  raw_args : @elab.Syntax,
) -> Result[(String, String, Array[TemplatePart]), String] {
  let args = match parse_attr_args_syntax(raw_args) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let mut severity = default_severity
  let mut has_severity = false
  let mut code : String? = None
  let mut msg : String? = None
  let positional : Array[@elab.Syntax] = []
  for arg in args {
    match arg.key {
      Some("severity") => {
        if has_severity {
          return Err(
            "briar: duplicate 'severity' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        has_severity = true
        match parse_severity_val(arg.value) {
          Ok(s) => severity = s
          Err(e) => return Err(e)
        }
      }
      Some("code") => {
        if code is Some(_) {
          return Err(
            "briar: duplicate 'code' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        match parse_string_val("code", arg.value) {
          Ok(s) => code = Some(s)
          Err(e) => return Err(e)
        }
      }
      Some("msg") | Some("message") => {
        if msg is Some(_) {
          return Err(
            "briar: duplicate 'msg' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        match parse_string_val("msg", arg.value) {
          Ok(s) => msg = Some(s)
          Err(e) => return Err(e)
        }
      }
      Some(other) =>
        return Err(
          "briar: unknown option '\{other}' in #@briar.\{attr_name} on \{self.owner}",
        )
      None => positional.push(arg.value)
    }
  }
  if positional.length() == 1 {
    if msg is None {
      match parse_string_val("msg", positional[0]) {
        Ok(s) => msg = Some(s)
        Err(e) => return Err(e)
      }
    } else if code is None {
      match parse_string_val("code", positional[0]) {
        Ok(s) => code = Some(s)
        Err(e) => return Err(e)
      }
    } else {
      return Err(
        "briar: duplicate positional and named arguments in #@briar.\{attr_name} on \{self.owner}",
      )
    }
  } else if positional.length() == 2 {
    if code is Some(_) {
      return Err(
        "briar: duplicate 'code' argument (positional and named) in #@briar.\{attr_name} on \{self.owner}",
      )
    }
    if msg is Some(_) {
      return Err(
        "briar: duplicate 'msg' argument (positional and named) in #@briar.\{attr_name} on \{self.owner}",
      )
    }
    match parse_string_val("code", positional[0]) {
      Ok(s) => code = Some(s)
      Err(e) => return Err(e)
    }
    match parse_string_val("msg", positional[1]) {
      Ok(s) => msg = Some(s)
      Err(e) => return Err(e)
    }
  } else if positional.length() > 2 {
    return Err(
      "briar: #@briar.\{attr_name} on \{self.owner} accepts at most 2 positional arguments (code, message)",
    )
  }
  let validated_code = match
    validate_diag_code(code.unwrap_or(""), self.owner) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let msg_str = match msg {
    Some(m) => m
    None =>
      return Err(
        "briar: #@briar.\{attr_name} on \{self.owner} requires a message template",
      )
  }
  let msg_parts = match self.parse_template(msg_str) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok((severity, validated_code, msg_parts))
}

///|
fn FieldTable::parse_label_attr(
  self : FieldTable,
  attr_name : String,
  primary : Bool,
  raw_args : @elab.Syntax,
  fixed_span : SpanRef?,
  default_span_fn : String?,
) -> Result[LabelSpec, String] {
  let args = match parse_attr_args_syntax(raw_args) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let mut named_span : SpanRef? = None
  let mut msg : String? = None
  let mut opt = false
  let mut has_opt = false
  let mut span_fn = default_span_fn
  let mut has_span_fn = false
  let positional : Array[@elab.Syntax] = []
  for arg in args {
    match arg.key {
      Some("opt") => {
        if has_opt {
          return Err(
            "briar: duplicate 'opt' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        has_opt = true
        match parse_bool_val("opt", arg.value) {
          Ok(b) => opt = b
          Err(e) => return Err(e)
        }
      }
      Some("span_fn") => {
        if has_span_fn {
          return Err(
            "briar: duplicate 'span_fn' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        has_span_fn = true
        match parse_string_val("span_fn", arg.value) {
          Ok(s) => {
            let t = s.trim().to_owned()
            if t.is_empty() {
              return Err("briar: option 'span_fn' must not be empty")
            }
            span_fn = Some(t)
          }
          Err(e) => return Err(e)
        }
      }
      Some("span") | Some("field") => {
        if named_span is Some(_) {
          return Err(
            "briar: duplicate 'span' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        match self.resolve_span_ref(arg.value) {
          Ok(sr) => named_span = Some(sr)
          Err(e) => return Err(e)
        }
      }
      Some("msg") | Some("message") => {
        if msg is Some(_) {
          return Err(
            "briar: duplicate 'msg' argument in #@briar.\{attr_name} on \{self.owner}",
          )
        }
        match parse_string_val("msg", arg.value) {
          Ok(s) => msg = Some(s)
          Err(e) => return Err(e)
        }
      }
      Some(other) =>
        return Err(
          "briar: unknown option '\{other}' in #@briar.\{attr_name} on \{self.owner}",
        )
      None => positional.push(arg.value)
    }
  }
  let mut span_ref = match fixed_span {
    Some(fs) => {
      if named_span is Some(_) {
        return Err(
          "briar: #@briar.\{attr_name} on struct field \{self.owner} already targets that field; remove span=/field=",
        )
      }
      Some(fs)
    }
    None => named_span
  }
  if fixed_span is Some(_) {
    if positional.length() == 1 {
      if msg is Some(_) {
        return Err(
          "briar: duplicate 'msg' argument (positional and named) in #@briar.\{attr_name} on \{self.owner}",
        )
      }
      match parse_string_val("msg", positional[0]) {
        Ok(s) => msg = Some(s)
        Err(e) => return Err(e)
      }
    } else if positional.length() > 1 {
      return Err(
        "briar: #@briar.\{attr_name} on struct field \{self.owner} accepts at most 1 positional argument (message)",
      )
    }
  } else {
    if positional.length() >= 1 {
      if named_span is Some(_) {
        return Err(
          "briar: duplicate 'span' argument (positional and named) in #@briar.\{attr_name} on \{self.owner}",
        )
      }
      match self.resolve_span_ref(positional[0]) {
        Ok(sr) => span_ref = Some(sr)
        Err(e) => return Err(e)
      }
    }
    if positional.length() >= 2 {
      if msg is Some(_) {
        return Err(
          "briar: duplicate 'msg' argument (positional and named) in #@briar.\{attr_name} on \{self.owner}",
        )
      }
      match parse_string_val("msg", positional[1]) {
        Ok(s) => msg = Some(s)
        Err(e) => return Err(e)
      }
    }
    if positional.length() > 2 {
      return Err(
        "briar: #@briar.\{attr_name} on \{self.owner} accepts at most 2 positional arguments (span_field, message)",
      )
    }
  }
  let resolved_span = match span_ref {
    Some(sr) => sr
    None =>
      return Err(
        "briar: #@briar.\{attr_name} on \{self.owner} requires a span field",
      )
  }
  match self.validate_span_field_type(resolved_span, opt, span_fn) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let msg_parts = match self.parse_template(msg.unwrap_or("")) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok({ span_ref: resolved_span, message: msg_parts, primary, opt, span_fn, })
}

///|
fn FieldTable::parse_suggest_attr(
  self : FieldTable,
  raw_args : @elab.Syntax,
  fixed_span : SpanRef?,
  default_span_fn : String?,
) -> Result[SuggestSpec, String] {
  let args = match parse_attr_args_syntax(raw_args) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let mut named_span : SpanRef? = None
  let mut replacement : String? = None
  let mut msg : String? = None
  let mut applicability = "MachineApplicable"
  let mut has_applicability = false
  let mut opt = false
  let mut has_opt = false
  let mut span_fn = default_span_fn
  let mut has_span_fn = false
  let positional : Array[@elab.Syntax] = []
  for arg in args {
    match arg.key {
      Some("opt") => {
        if has_opt {
          return Err(
            "briar: duplicate 'opt' argument in #@briar.suggest on \{self.owner}",
          )
        }
        has_opt = true
        match parse_bool_val("opt", arg.value) {
          Ok(b) => opt = b
          Err(e) => return Err(e)
        }
      }
      Some("span_fn") => {
        if has_span_fn {
          return Err(
            "briar: duplicate 'span_fn' argument in #@briar.suggest on \{self.owner}",
          )
        }
        has_span_fn = true
        match parse_string_val("span_fn", arg.value) {
          Ok(s) => {
            let t = s.trim().to_owned()
            if t.is_empty() {
              return Err("briar: option 'span_fn' must not be empty")
            }
            span_fn = Some(t)
          }
          Err(e) => return Err(e)
        }
      }
      Some("applicability") => {
        if has_applicability {
          return Err(
            "briar: duplicate 'applicability' argument in #@briar.suggest on \{self.owner}",
          )
        }
        has_applicability = true
        match parse_applicability_val(arg.value) {
          Ok(a) => applicability = a
          Err(e) => return Err(e)
        }
      }
      Some("span") | Some("field") => {
        if named_span is Some(_) {
          return Err(
            "briar: duplicate 'span' argument in #@briar.suggest on \{self.owner}",
          )
        }
        match self.resolve_span_ref(arg.value) {
          Ok(sr) => named_span = Some(sr)
          Err(e) => return Err(e)
        }
      }
      Some("replacement") => {
        if replacement is Some(_) {
          return Err(
            "briar: duplicate 'replacement' argument in #@briar.suggest on \{self.owner}",
          )
        }
        match parse_string_val("replacement", arg.value) {
          Ok(s) => replacement = Some(s)
          Err(e) => return Err(e)
        }
      }
      Some("msg") | Some("message") => {
        if msg is Some(_) {
          return Err(
            "briar: duplicate 'msg' argument in #@briar.suggest on \{self.owner}",
          )
        }
        match parse_string_val("msg", arg.value) {
          Ok(s) => msg = Some(s)
          Err(e) => return Err(e)
        }
      }
      Some(other) =>
        return Err(
          "briar: unknown option '\{other}' in #@briar.suggest on \{self.owner}",
        )
      None => positional.push(arg.value)
    }
  }
  let mut span_ref = match fixed_span {
    Some(fs) => {
      if named_span is Some(_) {
        return Err(
          "briar: #@briar.suggest on struct field \{self.owner} already targets that field; remove span=/field=",
        )
      }
      Some(fs)
    }
    None => named_span
  }
  if fixed_span is Some(_) {
    if positional.length() >= 1 {
      if replacement is Some(_) {
        return Err(
          "briar: duplicate 'replacement' argument (positional and named) in #@briar.suggest on \{self.owner}",
        )
      }
      match parse_string_val("replacement", positional[0]) {
        Ok(s) => replacement = Some(s)
        Err(e) => return Err(e)
      }
    }
    if positional.length() >= 2 {
      if msg is Some(_) {
        return Err(
          "briar: duplicate 'msg' argument (positional and named) in #@briar.suggest on \{self.owner}",
        )
      }
      match parse_string_val("msg", positional[1]) {
        Ok(s) => msg = Some(s)
        Err(e) => return Err(e)
      }
    }
    if positional.length() > 2 {
      return Err(
        "briar: #@briar.suggest on struct field \{self.owner} accepts at most 2 positional arguments (replacement, message)",
      )
    }
  } else {
    if positional.length() >= 1 {
      if named_span is Some(_) {
        return Err(
          "briar: duplicate 'span' argument (positional and named) in #@briar.suggest on \{self.owner}",
        )
      }
      match self.resolve_span_ref(positional[0]) {
        Ok(sr) => span_ref = Some(sr)
        Err(e) => return Err(e)
      }
    }
    if positional.length() >= 2 {
      if replacement is Some(_) {
        return Err(
          "briar: duplicate 'replacement' argument (positional and named) in #@briar.suggest on \{self.owner}",
        )
      }
      match parse_string_val("replacement", positional[1]) {
        Ok(s) => replacement = Some(s)
        Err(e) => return Err(e)
      }
    }
    if positional.length() >= 3 {
      if msg is Some(_) {
        return Err(
          "briar: duplicate 'msg' argument (positional and named) in #@briar.suggest on \{self.owner}",
        )
      }
      match parse_string_val("msg", positional[2]) {
        Ok(s) => msg = Some(s)
        Err(e) => return Err(e)
      }
    }
    if positional.length() > 3 {
      return Err(
        "briar: #@briar.suggest on \{self.owner} accepts at most 3 positional arguments (span_field, replacement, message)",
      )
    }
  }
  let resolved_span = match span_ref {
    Some(sr) => sr
    None =>
      return Err(
        "briar: #@briar.suggest on \{self.owner} requires a span field",
      )
  }
  match self.validate_span_field_type(resolved_span, opt, span_fn) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let repl_str = match replacement {
    Some(r) => r
    None =>
      return Err(
        "briar: #@briar.suggest on \{self.owner} requires a replacement template",
      )
  }
  let repl_parts = match self.parse_template(repl_str) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let msg_parts = match self.parse_template(msg.unwrap_or("")) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok({
    span_ref: resolved_span,
    replacement: repl_parts,
    message: msg_parts,
    applicability,
    opt,
    span_fn,
  })
}

///|
fn FieldTable::parse_single_string_attr(
  self : FieldTable,
  attr_name : String,
  raw_args : @elab.Syntax,
) -> Result[Array[TemplatePart], String] {
  let args = match parse_attr_args_syntax(raw_args) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if args.length() != 1 {
    return Err(
      "briar: #@briar.\{attr_name} on \{self.owner} requires exactly 1 string argument",
    )
  }
  if args[0].key is Some(k) {
    return Err(
      "briar: unexpected named option '\{k}' in #@briar.\{attr_name} on \{self.owner}",
    )
  }
  let text = match parse_string_val(attr_name, args[0].value) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  self.parse_template(text)
}

///|
fn parse_variant_spec(
  variant : @elab.VariantView,
  macro_alias : String,
  opts : DiagOptions,
  owner_name : String,
  fallback_span : @elab.Span,
) -> VariantSpec raise @elab.ElabFail {
  let owner_desc = "variant '\{owner_name}::\{variant.name}'"
  let fields : Array[(String?, @elab.Ty)] = variant.fields.map(fn(f) {
    (f.label, f.ty)
  })
  let ft : FieldTable = { fields, owner: owner_desc, }
  let attrs = filter_briar_attrs(variant.attrs, macro_alias)
  let mut kind : VariantKind? = None
  let labels : Array[LabelSpec] = []
  let notes : Array[Array[TemplatePart]] = []
  let helps : Array[Array[TemplatePart]] = []
  let suggests : Array[SuggestSpec] = []
  let mut first_extra_span : @elab.Span? = None
  for attr in attrs {
    match attr.name {
      "error" | "warning" | "report" => {
        if kind is Some(_) {
          raise fail_diag(
            "briar: duplicate diagnostic header/delegation attribute on \{owner_desc}",
            attr.span,
          )
        }
        let default_sev = match attr.name {
          "warning" => "warning"
          "report" => opts.severity.unwrap_or("error")
          _ => "error"
        }
        match ft.parse_header_attr(attr.name, default_sev, attr.args) {
          Ok((severity, code, msg)) =>
            kind = Some(Report(severity~, code~, msg~))
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      "transparent" => {
        if kind is Some(_) {
          raise fail_diag(
            "briar: #@briar.transparent cannot be combined with another header or delegation attribute on \{owner_desc}",
            attr.span,
          )
        }
        let args = match parse_attr_args_syntax(attr.args) {
          Ok(xs) => xs
          Err(e) => raise fail_diag(e, attr.span)
        }
        if args.is_empty() {
          if fields.length() != 1 {
            raise fail_diag(
              "briar: #@briar.transparent on \{owner_desc} requires a single payload field (or pass the field name explicitly)",
              attr.span,
            )
          }
          kind = Some(TransparentDefault)
        } else if args.length() > 1 {
          raise fail_diag(
            "briar: #@briar.transparent on \{owner_desc} accepts at most 1 field argument",
            attr.span,
          )
        } else {
          let arg = args[0]
          if arg.key is Some(k) {
            raise fail_diag(
              "briar: #@briar.transparent on \{owner_desc} does not accept named argument '\{k}'",
              attr.span,
            )
          }
          match ft.resolve_delegation_ref(arg.value) {
            Ok(sr) => kind = Some(TransparentField(sr))
            Err(e) => raise fail_diag(e, attr.span)
          }
        }
      }
      "custom" => {
        if kind is Some(_) {
          raise fail_diag(
            "briar: #@briar.custom cannot be combined with another header or delegation attribute on \{owner_desc}",
            attr.span,
          )
        }
        let args = match parse_attr_args_syntax(attr.args) {
          Ok(a) => a
          Err(e) => raise fail_diag(e, attr.span)
        }
        if args.length() != 1 {
          raise fail_diag(
            "briar: #@briar.custom on \{owner_desc} requires exactly 1 function name argument",
            attr.span,
          )
        }
        if args[0].key is Some(k) {
          raise fail_diag(
            "briar: unexpected named option '\{k}' in #@briar.custom on \{owner_desc}",
            attr.span,
          )
        }
        let fn_name : String = match parse_string_val("custom", args[0].value) {
          Ok(s) => s.trim().to_owned()
          Err(e) => raise fail_diag(e, attr.span)
        }
        if fn_name.is_empty() {
          raise fail_diag(
            "briar: #@briar.custom function name must not be empty on \{owner_desc}",
            attr.span,
          )
        }
        kind = Some(Custom(fn_name))
      }
      "label" => {
        if first_extra_span is None {
          first_extra_span = Some(attr.span)
        }
        match
          ft.parse_label_attr("label", true, attr.args, None, opts.span_fn) {
          Ok(ls) => labels.push(ls)
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      "secondary" => {
        if first_extra_span is None {
          first_extra_span = Some(attr.span)
        }
        match
          ft.parse_label_attr("secondary", false, attr.args, None, opts.span_fn) {
          Ok(ls) => labels.push(ls)
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      "note" => {
        if first_extra_span is None {
          first_extra_span = Some(attr.span)
        }
        match ft.parse_single_string_attr("note", attr.args) {
          Ok(p) => notes.push(p)
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      "help" => {
        if first_extra_span is None {
          first_extra_span = Some(attr.span)
        }
        match ft.parse_single_string_attr("help", attr.args) {
          Ok(p) => helps.push(p)
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      "suggest" => {
        if first_extra_span is None {
          first_extra_span = Some(attr.span)
        }
        match ft.parse_suggest_attr(attr.args, None, opts.span_fn) {
          Ok(ss) => suggests.push(ss)
          Err(e) => raise fail_diag(e, attr.span)
        }
      }
      other =>
        raise fail_diag(
          "briar: unknown variant attribute '#@briar.\{other}' on \{owner_desc} (supported: error, warning, report, label, secondary, note, help, suggest, transparent, custom)",
          attr.span,
        )
    }
  }
  let resolved_kind = match kind {
    Some(k) => k
    None => {
      let sp = if variant.span.is_empty() {
        fallback_span
      } else {
        variant.span
      }
      raise fail_diag(
        "briar: \{owner_desc} is missing a diagnostic attribute (#@briar.error, #@briar.warning, #@briar.report, #@briar.transparent, or #@briar.custom)",
        sp,
      )
    }
  }
  match resolved_kind {
    TransparentDefault | TransparentField(_) | Custom(_) =>
      if !labels.is_empty() ||
        !notes.is_empty() ||
        !helps.is_empty() ||
        !suggests.is_empty() {
        let sp = first_extra_span.unwrap_or(
          if variant.span.is_empty() {
            fallback_span
          } else {
            variant.span
          },
        )
        raise fail_diag(
          "briar: #@briar.transparent/#@briar.custom on \{owner_desc} cannot be combined with label/secondary/note/help/suggest attributes",
          sp,
        )
      }
    Report(..) => ()
  }
  { name: variant.name, kind: resolved_kind, labels, notes, helps, suggests, }
}
