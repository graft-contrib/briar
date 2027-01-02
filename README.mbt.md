# briar

English | [简体中文](README.zh-CN.md)

Configurable terminal source diagnostic renderer for MoonBit and Graft — with Unicode width alignment, multi-span connectors, custom glyphs and themes, OSC-8 hyperlinks, and `ToJson` serialization.

## Contents

- [Install](#install)
- [Packages](#packages)
- [Usage](#usage)
  - [Quick Start](#quick-start)
  - [Styles](#styles)
  - [Templates](#templates)
- [Pure MoonBit](#pure-moonbit)

## Install

```bash
moon add graft-contrib/briar
```

Importing `graft-contrib/briar` automatically exports `#@briar.diagnostic` via `export_macros = "./plugin"`. To bind a custom alias in `graft.pkg`:

```text
uses {
  "graft-contrib/briar/plugin" @briar,
}
```

## Packages

| Package | Targets | Contents |
|---|---|---|
| `graft-contrib/briar` | all | Pure MoonBit core: `SourceCache`, `SourceSpan`, `Report`, `Diagnostic`, `RenderConfig`, `DisplayStyle`, `Glyphs`, `Theme`, `LabelAttach`, `ToJson` |
| `briar/plugin` | all | Compile-time `#@briar.diagnostic` macro deriving `Diagnostic` and `Show` for `suberror`, `enum`, and `struct` |
| `briar/row` | all | Compile-time diagnostic templates (`report_from_row`, `report_from_struct`), structured notes (`attach_*_notes`), and batch collectors |

## Usage

### Quick Start

Annotate domain errors with `#@briar.diagnostic` to derive `@briar.Diagnostic` and `Show` directly on `suberror`, `enum`, or `struct` types:

```gmbt
#@briar.diagnostic
pub(all) suberror ResolveError {
  #@briar.error("E0201", "unbound identifier '{name}'")
  #@briar.label(span, "not found in scope")
  #@briar.secondary(prev, "previously shadowed here", opt=true)
  #@briar.help("check spelling or imports")
  #@briar.suggest(span, "{hint}", "replace with '{hint}'", applicability="MaybeIncorrect")
  Unbound(
    name~ : String,
    span~ : @briar.SourceSpan,
    prev~ : @briar.SourceSpan?,
    hint~ : String,
  )
}

let cache = @briar.SourceCache::new()
cache.add_file("main.gmbt", "let total = 1\nlet x = totl + 1\n")

let err : ResolveError = Unbound(
  name="totl",
  span=@briar.SourceSpan::new("main.gmbt", 2, 9, end_line=2, end_col=13),
  prev=Some(@briar.SourceSpan::new("main.gmbt", 1, 5, end_line=1, end_col=10)),
  hint="total",
)

let text = @briar.render(err, cache)
```

Rendered output (`RenderConfig::plain()`):

```text
Error: [E0201] unbound identifier 'totl'
───╭─[ main.gmbt:2:9 ]
   │
 1 │ let total = 1
   │     ----^ previously shadowed here
 2 │ let x = totl + 1
   │         ──┬─
   │           ╰─── not found in scope
   │ = help: check spelling or imports
   │ = help: replace with 'total'
 2 │ - let x = totl + 1
 2 │ + let x = total + 1
───╯
```

### Styles

`RenderConfig` decouples layout (`DisplayStyle`), box glyphs (`Glyphs`), anchor placement (`LabelAttach`), and colors (`Theme`). Preset glyph tables include `rounded`, `square`, `heavy`, `double`, and `ascii`, and every field can be overridden via struct update:

```mbt nocheck
// Open gutter layout with ASCII pointers
let gutter = @briar.render(rep, cache, config={
  ..@briar.RenderConfig::gutter(),
  glyphs: @briar.Glyphs::ascii(),
})

// Heavy box borders with start-aligned label stems and custom frame tint
let custom = @briar.render(rep, cache, config={
  ..@briar.RenderConfig::colored(@ansi.ColorLevel::TrueColor, hyperlinks=true),
  glyphs: @briar.Glyphs::heavy(),
  label_attach: @briar.LabelAttach::Start,
  context_lines: 1,
  theme: { ..@briar.Theme::default(), frame: @ansi.Style::new().fg(.Cyan) },
})

// Single-line summary (`file:line:col: severity[code]: message`)
let one_line = @briar.render(rep, cache, config=@briar.RenderConfig::compact())
```

Gutter layout (`RenderConfig::gutter()`):

```text
error[E0201]: unbound identifier 'totl'
  ──> main.gmbt:2:9
   │
 2 │ let x = totl + 1
   │         ^^^^ not found in scope
   │
   = help: check spelling or imports
```

### Templates

`briar/row` checks diagnostic codes and format placeholders at compile time, and attaches typed context structs or named tuples as structured `= note:` lines:

```gmbt
let sp = @briar.SourceSpan::new("main.gmbt", 1, 15, end_line=1, end_col=21)

let rep = @row.report_from_row["E0202: expected {expected}, found {actual}"](
    .Error,
    #(expected = "Int", actual = "String"),
  )
  .with_label(sp, "type mismatch")

let noted = @row.attach_row_notes(rep, #(expected = "Int", span = sp))
let out = @briar.render(noted, cache)
```

## Pure MoonBit

`graft-contrib/briar` enforces `mbt_compat = "strict"` and works directly in standard `.mbt` with zero Graft dependency; every core type (`Severity`, `Applicability`, `SourceSpan`, `Label`, `Suggestion`, `Report`) implements MoonBit's standard `ToJson`:

```mbt nocheck
let cache = @briar.SourceCache::new()
cache.add_file("main.mbt", "let x = unknown_var\n")

let rep = @briar.Report::error("E0201", "unbound identifier 'unknown_var'")
  .with_label(
    @briar.SourceSpan::new("main.mbt", 1, 9, end_line=1, end_col=20),
    "not found in scope",
  )
  .with_help("check spelling or imports")

let cfg = @briar.RenderConfig::for_mode(true, @ansi.ColorMode::Auto)
let text = @briar.render(rep, cache, config=cfg)

// Stream directly into any `&Logger` (such as `StringBuilder`)
let buf = StringBuilder()
@briar.write_all([rep], cache, buf, config=cfg)

// Standard ToJson serialization
let single_json = rep.to_json().stringify()
let batch_json = ToJson::to_json([rep]).stringify()
```
