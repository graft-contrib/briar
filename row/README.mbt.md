# briar/row

Compile-time diagnostic templates, structured context notes, and heterogeneous diagnostic collectors on top of `graft-contrib/briar`.

## Setup

Import `graft-contrib/briar/row` in `moon.pkg` and `uses { "graft-contrib/briar/row", }` in `graft.pkg`.

## Templates

`report_from_row` and `report_from_struct` split `"CODE: message {field}"` and check every placeholder type at compile time:

```gmbt
pub(all) struct Mismatch {
  expected : String
  actual : String
  arg_index : Int32
}

let rep = @row.report_from_row["E0202: expected {expected}, found {actual}"](
    .Error,
    #(expected = "Int", actual = "String"),
  )
  .with_label(sp, "type mismatch")

let from_struct = @row.report_from_struct[
  "E0202: expected {expected}, found {actual} at arg #{arg_index:d}",
  Mismatch,
](.Error, Mismatch::{ expected: "Int", actual: "String", arg_index: 1 })
```

## Notes

Attach every field of a named tuple or struct (or a selected key subset) as `= note: key = value` lines using `DiagnosticField`:

```gmbt
let noted = @row.attach_row_notes(rep, #(expected = "Int", span = sp))
let picked = @row.attach_picked_notes[Mismatch, ("expected", "actual")](
  rep,
  ctx,
)
```

## Collectors

Collect heterogeneous `@briar.Diagnostic` values from a named tuple or struct into `Array[@briar.Report]` while preserving all labels, notes, helps, and suggestions:

```gmbt
let reports = @row.collect_diagnostics(#(first = parse_err, second = type_rep))
let text = @briar.render_all(reports, cache)
```
