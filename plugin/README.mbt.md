# briar/plugin

Compile-time macro plugin exporting `#@briar.diagnostic` to derive `@briar.Diagnostic` and `Show` for `suberror`, `enum`, and `struct` declarations.

## Contents

- [Setup](#setup)
- [Example](#example)
- [Options](#options)
- [Attributes](#attributes)
- [Templates](#templates)

## Setup

Importing `graft-contrib/briar` automatically activates `briar/plugin` via `export_macros = "./plugin"`. To bind a custom alias in `graft.pkg`:

```text
uses {
  "graft-contrib/briar/plugin" @briar,
}
```

## Example

```gmbt
#@briar.diagnostic
pub(all) suberror TypeError {
  #@briar.error("E001", "unbound identifier '{name}'")
  #@briar.label(span, "not found in scope")
  #@briar.secondary(prev, "previously shadowed here", opt=true)
  #@briar.help("check the spelling of '{name}'")
  #@briar.suggest(span, "{hint}", "rename to '{hint}'", applicability="MaybeIncorrect")
  Unbound(
    name~ : String,
    span~ : @briar.SourceSpan,
    prev~ : @briar.SourceSpan?,
    hint~ : String,
  )
  #@briar.transparent(inner)
  Wrapped(inner~ : ParseError, note~ : String)
}

#@briar.diagnostic(
  code="E002",
  msg="expected {expected}, found {actual}",
  help="convert the value to {expected}"
)
pub(all) struct Mismatch {
  expected : String
  actual : String
  #@briar.label("found {actual}")
  span : @briar.SourceSpan
}
```

## Options

Top-level arguments on `#@briar.diagnostic(...)`:

- `show = true | false` (default `true`): emit `impl Show` and `extend` methods.
- `pkg = "@briar"` (default: auto-resolved to `graft-contrib/briar`; pass `""` inside `graft-contrib/briar`): override package qualifier for `Diagnostic`, `Report`, and `Applicability`.
- `span_fn = "to_briar_span"`: conversion function applied to span fields before constructing labels or suggestions.
- `severity`: default severity (`error`, `warning`, `note`, `help`) for `#@briar.report(...)`, structs, or single-payload suberrors.
- `code`, `msg`, `note`, `help`, `custom`: options for record structs and single-payload suberrors (rejected on braced `enum` / `suberror`).

## Attributes

Variant attributes (`suberror` / `enum`):

- `#@briar.error(code, msg)`, `#@briar.warning(code, msg)`, `#@briar.report(severity=..., code=..., msg=...)`
- `#@briar.label(span, msg, opt=false, span_fn="...")`, `#@briar.secondary(span, msg, opt=false, span_fn="...")` — set `opt=true` for `T?` / `Option[T]` span fields.
- `#@briar.note(msg)`, `#@briar.help(msg)`
- `#@briar.suggest(span, replacement, msg, applicability="MachineApplicable", opt=false, span_fn="...")` — valid `applicability`: `MachineApplicable`, `MaybeIncorrect`, `HasPlaceholders`, `Unspecified`.
- `#@briar.transparent` (single-field variant), `#@briar.transparent(field)` (field name or positional index), `#@briar.custom("builder_fn")`

Field attributes (`struct`):

- `#@briar.label(msg, opt=false, span_fn="...")`
- `#@briar.secondary(msg, opt=false, span_fn="...")`
- `#@briar.suggest(replacement, msg, applicability="...", opt=false, span_fn="...")`

## Templates

Format strings support `{field_name}`, `{0}`, and escaped braces `{{` / `}}`. Unknown fields, out-of-range indices, and malformed braces fail at compile time. Generic declarations automatically emit the required `Show` and `Diagnostic` trait bounds.
