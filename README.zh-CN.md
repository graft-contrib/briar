# briar

[English](README.md) | 简体中文

面向 MoonBit 与 Graft 的可配置终端源码诊断渲染器，支持 Unicode 宽字符对齐、多 span 连线、自定义 glyph 与 theme、OSC-8 超链接及标准 `ToJson` 序列化。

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

导入 `graft-contrib/briar` 会通过 `export_macros = "./plugin"` 自动导出 `#@briar.diagnostic`。如需自定义别名，可在 `graft.pkg` 中声明：

```text
uses {
  "graft-contrib/briar/plugin" @briar,
}
```

## Packages

| Package | Targets | Contents |
|---|---|---|
| `graft-contrib/briar` | all | 纯 MoonBit 核心：`SourceCache`、`SourceSpan`、`Report`、`Diagnostic`、`RenderConfig`、`DisplayStyle`、`Glyphs`、`Theme`、`LabelAttach`、`ToJson` |
| `briar/plugin` | all | 编译期 `#@briar.diagnostic` macro，为 `suberror`、`enum` 和 `struct` 派生 `Diagnostic` 与 `Show` |
| `briar/row` | all | 编译期 diagnostic template（`report_from_row`、`report_from_struct`）、结构化 note（`attach_*_notes`）与批量 collector |

## Usage

### Quick Start

用 `#@briar.diagnostic` 标注领域错误类型，即可在 `suberror`、`enum` 或 `struct` 上直接派生 `@briar.Diagnostic` 与 `Show`：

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

渲染输出（`RenderConfig::plain()`）：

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

`RenderConfig` 将布局（`DisplayStyle`）、边框 glyph（`Glyphs`）、锚点位置（`LabelAttach`）与配色（`Theme`）完全解耦。内置 `rounded`、`square`、`heavy`、`double`、`ascii` 五套 glyph 预设，每个字段都可通过 struct update 按需覆写：

```mbt
// Gutter 布局 + ASCII 指示符
let gutter = @briar.render(rep, cache, config={
  ..@briar.RenderConfig::gutter(),
  glyphs: @briar.Glyphs::ascii(),
})

// Heavy 边框 + 起始对齐连线 + context 行与自定义 frame 配色
let custom = @briar.render(rep, cache, config={
  ..@briar.RenderConfig::colored(@ansi.ColorLevel::TrueColor, hyperlinks=true),
  glyphs: @briar.Glyphs::heavy(),
  label_attach: @briar.LabelAttach::Start,
  context_lines: 1,
  theme: { ..@briar.Theme::default(), frame: @ansi.Style::new().fg(.Cyan) },
})

// 单行 Compact 摘要（`file:line:col: severity[code]: message`）
let one_line = @briar.render(rep, cache, config=@briar.RenderConfig::compact())
```

Gutter 布局输出（`RenderConfig::gutter()`）：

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

`briar/row` 在编译期校验诊断码与模板占位符类型，并可将 `NamedTuple` 或 `struct` 字段无反射地附加为结构化 `= note:` 行：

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

`graft-contrib/briar` 启用了 `mbt_compat = "strict"`，可直接在标准 `.mbt` 中使用，零 Graft 依赖；全部核心类型（`Severity`、`Applicability`、`SourceSpan`、`Label`、`Suggestion`、`Report`）均实现标准 `ToJson`：

```mbt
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

// 直接流式写入任意 `&Logger`（如 `StringBuilder`）
let buf = StringBuilder()
@briar.write_all([rep], cache, buf, config=cfg)

// 标准 ToJson 序列化
let single_json = rep.to_json().stringify()
let batch_json = ToJson::to_json([rep]).stringify()
```
