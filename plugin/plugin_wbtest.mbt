///|
fn decl_out_debug(out : @elab.DeclOut) -> String {
  match out {
    Items(items~, ..) | Replace(items) => items.render_debug()
  }
}

///|
fn mk_attr(
  name : String,
  raw_args~ : String = "",
  pkg~ : String = "briar",
  start~ : Int32 = 1,
  end~ : Int32 = 10,
) -> @elab.AttrView {
  let sp = @elab.Span::new(File(0), start, end)
  {
    pkg,
    name,
    is_macro: !pkg.is_empty(),
    args: @elab.Syntax::from_raw(raw_args, kind=AttrArgs, span=sp),
    span: sp,
  }
}

///|
fn mk_variant(
  name : String,
  fields~ : Array[(String?, @elab.Ty)] = [],
  attrs~ : Array[@elab.AttrView] = [],
  start~ : Int32 = 10,
  end~ : Int32 = 20,
) -> @elab.VariantView {
  let vfields = fields.map(fn(p) {
    @elab.VariantFieldView::{
      label: p.0,
      ty: p.1,
      mutable: false,
      span: @elab.Span::empty(),
    }
  })
  {
    name,
    fields: vfields,
    tag: None,
    attrs,
    doc: "",
    span: @elab.Span::new(File(0), start, end),
  }
}

///|
fn mk_field(
  name : String,
  ty : @elab.Ty,
  attrs~ : Array[@elab.AttrView] = [],
) -> @elab.FieldView {
  {
    name,
    ty,
    mutable: false,
    vis: Default,
    attrs,
    doc: "",
    span: @elab.Span::new(File(0), 10, 20),
  }
}

///|
fn mk_enum_site(
  name : String,
  variants : Array[@elab.VariantView],
  raw_body~ : String = "",
  is_pub~ : Bool = true,
  is_error~ : Bool = true,
  type_params~ : Array[String] = [],
  macro_alias~ : String = "briar",
  pkg~ : String = "demo/compiler",
) -> @elab.DeclSite {
  let attr_span = @elab.Span::new(File(0), 0, raw_body.length())
  let ev : @elab.EnumView = {
    name,
    pkg,
    vis: if is_pub {
      PubAll
    } else {
      Private
    },
    is_error,
    type_params,
    variants,
    attrs: [],
    doc: "",
    span: attr_span,
  }
  @elab.DeclSite::Attr(
    macro_alias~,
    name="diagnostic",
    target=Enum(ev),
    args=@elab.Syntax::from_raw(raw_body, kind=AttrArgs, span=attr_span),
    span=attr_span,
  )
}

///|
fn mk_struct_site(
  name : String,
  fields : Array[@elab.FieldView],
  raw_body~ : String = "",
  is_pub~ : Bool = true,
  type_params~ : Array[String] = [],
  macro_alias~ : String = "briar",
  pkg~ : String = "demo/compiler",
) -> @elab.DeclSite {
  let attr_span = @elab.Span::new(File(0), 0, raw_body.length())
  let sv : @elab.StructView = {
    name,
    pkg,
    vis: if is_pub {
      PubAll
    } else {
      Private
    },
    type_params,
    fields,
    attrs: [],
    doc: "",
    span: attr_span,
  }
  @elab.DeclSite::Attr(
    macro_alias~,
    name="diagnostic",
    target=Struct(sv),
    args=@elab.Syntax::from_raw(raw_body, kind=AttrArgs, span=attr_span),
    span=attr_span,
  )
}

///|
fn span_ty() -> @elab.Ty {
  Named({ pkg: "graft-contrib/briar", name: "SourceSpan", }, [])
}

///|
fn my_span_ty() -> @elab.Ty {
  Named({ pkg: "", name: "MySpan", }, [])
}

///|
fn expect_diag_err(ctx : @elab.DeclCtx, site : @elab.DeclSite) -> @elab.Diag {
  try {
    let _ = elab_diagnostic(ctx, site)
    @elab.Diag::error("")
  } catch {
    @elab.ElabFail::Failed(d) => d
    _ => @elab.Diag::error("unexpected")
  }
}

///|
test "elab_diagnostic generates Diagnostic and Show for multi-variant suberror" {
  let ctx = @elab.DeclCtx::mock(pkg_name="demo/compiler")
  let site = mk_enum_site(
    "TypeError",
    [
      mk_variant(
        "Unbound",
        fields=[
          (Some("name"), Prim(String)),
          (Some("span"), my_span_ty()),
          (Some("prev_span"), Option(my_span_ty())),
          (Some("hint"), Prim(String)),
        ],
        attrs=[
          mk_attr(
            "error",
            raw_args="\"E001\", \"unbound '{name}' (literal {{brace}})\"",
          ),
          mk_attr("label", raw_args="span, \"not found in scope\""),
          mk_attr(
            "secondary",
            raw_args="prev_span, \"earlier binding\", opt=true",
          ),
          mk_attr("note", raw_args="\"checked local bindings\""),
          mk_attr("help", raw_args="\"did you mean '{hint}'?\""),
          mk_attr(
            "suggest",
            raw_args="span, \"{hint}\", \"rename to '{hint}'\", applicability=\"MaybeIncorrect\"",
          ),
        ],
      ),
      mk_variant("Unused", fields=[(None, Prim(String))], attrs=[
        mk_attr("warning", raw_args="\"W002\", \"unused binding {0}\""),
      ]),
      mk_variant("Info", attrs=[
        mk_attr(
          "report",
          raw_args="severity=\"note\", code=\"N003\", msg=\"info note\"",
        ),
      ]),
      mk_variant(
        "Inner",
        fields=[(None, Named({ pkg: "", name: "ParseError", }, []))],
        attrs=[mk_attr("transparent")],
      ),
      mk_variant("Custom", fields=[(Some("id"), Prim(Int))], attrs=[
        mk_attr("custom", raw_args="\"build_custom_report\""),
      ]),
    ],
    raw_body="span_fn=\"to_briar\"",
  )
  let out = elab_diagnostic(ctx, site)
  let code = decl_out_debug(out)
  assert_true(code.contains("Diagnostic for TypeError"))
  assert_true(code.contains("pub extend TypeError with"))
  assert_true(code.contains("pub impl Show for TypeError"))
  assert_true(
    code.contains("pub extend TypeError with Show::{output, to_string}"),
  )
  assert_true(code.contains("to_briar(span)"))
  assert_true(code.contains("match prev_span"))
  assert_true(code.contains("Applicability::MaybeIncorrect"))
  assert_true(code.contains("Diagnostic::to_report(__p0)"))
  assert_true(code.contains("Show::output(__p0, __briar_out)"))
  assert_true(code.contains("build_custom_report(id)"))
  assert_true(code.contains("Unbound(name~, span=_, prev_span=_, hint=_)"))
  assert_true(code.contains("Custom(id=_)"))
  assert_true(code.contains("(literal {brace})"))
}

///|
test "elab_diagnostic supports private types, show=false, custom pkg, single-payload suberror, and struct" {
  let ctx = @elab.DeclCtx::mock(pkg_name="demo/compiler")
  let priv_out = elab_diagnostic(
    ctx,
    mk_enum_site(
      "LocalErr",
      [mk_variant("Bad", attrs=[mk_attr("error", raw_args="\"bad value\"")])],
      raw_body="show=false, pkg=\"\"",
      is_pub=false,
      is_error=false,
    ),
  )
  let priv_code = decl_out_debug(priv_out)
  assert_true(priv_code.contains("impl Diagnostic for LocalErr"))
  assert_true(!priv_code.contains("pub impl"))
  assert_true(!priv_code.contains("pub extend"))
  assert_true(!priv_code.contains("impl Show"))

  let single_out = elab_diagnostic(
    ctx,
    mk_enum_site(
      "Boom",
      [mk_variant("Boom", fields=[(None, Prim(String))])],
      raw_body="code=\"E010\", msg=\"boom: {0}\"",
    ),
  )
  assert_true(decl_out_debug(single_out).contains("Report::error(\"E010\""))

  let st_out = elab_diagnostic(
    ctx,
    mk_struct_site(
      "MismatchDiag",
      [
        mk_field("expected", Prim(String)),
        mk_field("actual", Prim(String)),
        mk_field("span", span_ty(), attrs=[
          mk_attr("label", raw_args="\"found {actual}\""),
        ]),
        mk_field("def_span", Option(span_ty()), attrs=[
          mk_attr("secondary", raw_args="\"defined here\", opt=true"),
        ]),
        mk_field("fix_span", span_ty(), attrs=[
          mk_attr(
            "suggest",
            raw_args="\"{expected}\", \"replace with expected\", applicability=\"HasPlaceholders\"",
          ),
        ]),
      ],
      raw_body="code=\"E020\", msg=\"mismatch: {expected} vs {actual}\", help=\"check types\"",
    ),
  )
  let st_code = decl_out_debug(st_out)
  assert_true(st_code.contains("self.expected"))
  assert_true(st_code.contains("__briar_rep.push_label(self.span"))
  assert_true(st_code.contains("match self.def_span"))
  assert_true(st_code.contains("__briar_rep.push_suggestion(self.fix_span"))
  assert_true(st_code.contains("Applicability::HasPlaceholders"))
  assert_true(st_code.contains("__briar_rep.push_help(\"check types\")"))
}

///|
test "elab_diagnostic rejects invalid templates, conflicts, missing attrs, and invalid span types" {
  let ctx = @elab.DeclCtx::mock(pkg_name="demo/compiler")

  let missing = expect_diag_err(ctx, mk_enum_site("MissErr", [mk_variant("A")]))
  assert_true(missing.message.contains("missing a diagnostic attribute"))
  assert_true(!missing.span.is_empty())

  let bad_tmpl = expect_diag_err(
    ctx,
    mk_enum_site("TmplErr", [
      mk_variant("A", fields=[(Some("name"), Prim(String))], attrs=[
        mk_attr("error", raw_args="\"E1\", \"bad {typo}\""),
      ]),
    ]),
  )
  assert_true(bad_tmpl.message.contains("unknown field 'typo'"))

  let bad_pos = expect_diag_err(
    ctx,
    mk_enum_site("PosErr", [
      mk_variant("A", fields=[(None, Prim(String))], attrs=[
        mk_attr("error", raw_args="\"E1\", \"bad {5}\""),
      ]),
    ]),
  )
  assert_true(bad_pos.message.contains("out of range"))

  let unclosed = expect_diag_err(
    ctx,
    mk_enum_site("UnclosedErr", [
      mk_variant("A", fields=[(Some("name"), Prim(String))], attrs=[
        mk_attr("error", raw_args="\"E1\", \"bad {name\""),
      ]),
    ]),
  )
  assert_true(unclosed.message.contains("unclosed '{'"))

  let bad_lbl = expect_diag_err(
    ctx,
    mk_enum_site("LblErr", [
      mk_variant("A", fields=[(Some("span"), span_ty())], attrs=[
        mk_attr("error", raw_args="\"E1\", \"oops\""),
        mk_attr("label", raw_args="missing_sp, \"here\""),
      ]),
    ]),
  )
  assert_true(bad_lbl.message.contains("unknown span field 'missing_sp'"))

  let bad_sev = expect_diag_err(
    ctx,
    mk_enum_site("SevErr", [
      mk_variant("A", attrs=[
        mk_attr("report", raw_args="severity=\"fatal\", code=\"E1\", msg=\"x\""),
      ]),
    ]),
  )
  assert_true(bad_sev.message.contains("invalid severity"))

  let dup_hdr = expect_diag_err(
    ctx,
    mk_enum_site("DupErr", [
      mk_variant("A", attrs=[
        mk_attr("error", raw_args="\"E1\", \"a\""),
        mk_attr("warning", raw_args="\"W1\", \"b\""),
      ]),
    ]),
  )
  assert_true(dup_hdr.message.contains("duplicate diagnostic header"))

  let mix_trans = expect_diag_err(
    ctx,
    mk_enum_site("MixErr", [
      mk_variant(
        "A",
        fields=[(None, Named({ pkg: "", name: "InnerErr", }, []))],
        attrs=[
          mk_attr("error", raw_args="\"E1\", \"a\""),
          mk_attr("transparent"),
        ],
      ),
    ]),
  )
  assert_true(mix_trans.message.contains("cannot be combined"))

  let opt_mismatch = expect_diag_err(
    ctx,
    mk_enum_site("OptErr", [
      mk_variant("A", fields=[(Some("span"), span_ty())], attrs=[
        mk_attr("error", raw_args="\"E001\", \"oops\""),
        mk_attr("label", raw_args="span, \"here\", opt=true"),
      ]),
    ]),
  )
  assert_true(opt_mismatch.message.contains("requires an optional type"))

  let missing_opt = expect_diag_err(
    ctx,
    mk_enum_site("MissingOptErr", [
      mk_variant("A", fields=[(Some("prev"), Option(span_ty()))], attrs=[
        mk_attr("error", raw_args="\"E001\", \"oops\""),
        mk_attr("secondary", raw_args="prev, \"earlier\""),
      ]),
    ]),
  )
  assert_true(missing_opt.message.contains("add opt=true"))

  let prim_span = expect_diag_err(
    ctx,
    mk_enum_site("PrimSpanErr", [
      mk_variant("A", fields=[(Some("offset"), Prim(Int))], attrs=[
        mk_attr("error", raw_args="\"E001\", \"oops\""),
        mk_attr("label", raw_args="offset, \"here\""),
      ]),
    ]),
  )
  assert_true(prim_span.message.contains("pass span_fn"))

  let prim_ok = elab_diagnostic(
    ctx,
    mk_enum_site("PrimOkErr", [
      mk_variant("A", fields=[(Some("offset"), Prim(Int))], attrs=[
        mk_attr("error", raw_args="\"E001\", \"oops\""),
        mk_attr("label", raw_args="offset, \"here\", span_fn=\"off_to_span\""),
      ]),
    ]),
  )
  assert_true(decl_out_debug(prim_ok).contains("off_to_span(offset)"))
}

///|
test "elab_diagnostic emits bounded generic impls, rejects braced top-level opts, and provides IDE completions" {
  let ctx = @elab.DeclCtx::mock(pkg_name="demo/compiler")
  let enum_out = elab_diagnostic(
    ctx,
    mk_enum_site(
      "WrapErr",
      [
        mk_variant("Inner", fields=[(None, Skolem(id=0, name="E", level=0))], attrs=[
          mk_attr("transparent"),
        ]),
        mk_variant(
          "Bad",
          fields=[
            (Some("val"), Skolem(id=1, name="T", level=0)),
            (Some("unused"), Skolem(id=2, name="U", level=0)),
          ],
          attrs=[mk_attr("error", raw_args="\"G001\", \"bad value {val}\"")],
        ),
      ],
      type_params=["E", "T", "U"],
      is_error=false,
    ),
  )
  let enum_code = decl_out_debug(enum_out)
  assert_true(enum_code.contains("Diagnostic, T : Show, U]"))
  assert_true(enum_code.contains("Diagnostic for WrapErr[E, T, U]"))
  assert_true(
    enum_code.contains(
      "pub impl[E : Show, T : Show, U] Show for WrapErr[E, T, U]",
    ),
  )
  assert_true(!enum_code.contains("extend["))

  let dual_out = elab_diagnostic(
    ctx,
    mk_enum_site(
      "DualErr",
      [
        mk_variant("Wrap", fields=[(None, Skolem(id=0, name="T", level=0))], attrs=[
          mk_attr("transparent"),
        ]),
        mk_variant(
          "Direct",
          fields=[(Some("val"), Skolem(id=0, name="T", level=0))],
          attrs=[mk_attr("error", raw_args="\"G002\", \"got {val}\"")],
        ),
      ],
      type_params=["T"],
      is_error=false,
    ),
  )
  let dual_code = decl_out_debug(dual_out)
  assert_true(dual_code.contains("Diagnostic + Show]"))
  assert_true(dual_code.contains("pub impl[T : Show] Show for DualErr[T]"))

  let braced_bad = expect_diag_err(
    ctx,
    mk_enum_site(
      "BracedErr",
      [mk_variant("A", attrs=[mk_attr("error", raw_args="\"E1\", \"ok\"")])],
      raw_body="msg=\"ignored\"",
    ),
  )
  assert_true(braced_bad.message.contains("top-level option 'msg'"))

  let trans_named = elab_diagnostic(
    ctx,
    mk_enum_site("TransNamed", [
      mk_variant(
        "Wrap",
        fields=[
          (Some("inner"), Named({ pkg: "", name: "InnerErr", }, [])),
          (Some("extra"), Prim(Int)),
        ],
        attrs=[mk_attr("transparent", raw_args="inner")],
      ),
    ]),
  )
  assert_true(
    decl_out_debug(trans_named).contains("Diagnostic::to_report(inner)"),
  )

  let ictx = @elab.IdeCtx::mock(pkg_name="demo/compiler")
  let ide_out = ide_diagnostic(ictx, {
    query: Complete(trigger_char=""),
    site_kind: "attr",
    macro_alias: "briar",
    name: "diagnostic",
    delim: "paren",
    parts: [],
    splices: [],
    args: [],
    raw_body: "s",
    target_decl: None,
    cursor_part_idx: 0,
    cursor_offset: 1,
    expected_ty: None,
    locals: [],
    span: @elab.Span::empty(),
  })
  assert_true(ide_out.completions.length() > 0)
}

///|
test "elab_diagnostic covers code validation, Option[T], custom conflicts, mixed args, shadowing, generic struct, and transparent edge cases" {
  let ctx = @elab.DeclCtx::mock(pkg_name="demo/compiler")

  let bad_code = expect_diag_err(
    ctx,
    mk_enum_site("CodeErr", [
      mk_variant("A", attrs=[mk_attr("error", raw_args="\"E 001\", \"oops\"")]),
    ]),
  )
  assert_true(bad_code.message.contains("invalid diagnostic code"))

  let bracket_code = expect_diag_err(
    ctx,
    mk_enum_site("BracketErr", [
      mk_variant("A", attrs=[mk_attr("error", raw_args="\"[E001]\", \"oops\"")]),
    ]),
  )
  assert_true(bracket_code.message.contains("invalid diagnostic code"))

  let opt_named_ok = elab_diagnostic(
    ctx,
    mk_enum_site("OptNamedOk", [
      mk_variant(
        "A",
        fields=[
          (Some("span"), Named({ pkg: "", name: "Option", }, [span_ty()])),
        ],
        attrs=[
          mk_attr("error", raw_args="\"E001\", \"oops\""),
          mk_attr("label", raw_args="span, \"here\", opt=true"),
        ],
      ),
    ]),
  )
  assert_true(decl_out_debug(opt_named_ok).contains("match span"))

  let empty_st = expect_diag_err(
    ctx,
    mk_struct_site("EmptyStruct", [], raw_body="msg=\"x\""),
  )
  assert_true(empty_st.message.contains("requires at least one field"))

  let empty_en = expect_diag_err(ctx, mk_enum_site("EmptyEnum", []))
  assert_true(empty_en.message.contains("requires at least one variant"))

  let custom_field_st = expect_diag_err(
    ctx,
    mk_struct_site(
      "CustFieldStruct",
      [
        mk_field("span", span_ty(), attrs=[
          mk_attr("label", raw_args="\"here\""),
        ]),
      ],
      raw_body="custom=\"mk\"",
    ),
  )
  assert_true(custom_field_st.message.contains("field attributes"))

  let mixed_msg = expect_diag_err(
    ctx,
    mk_enum_site("MixArgErr", [
      mk_variant("A", attrs=[
        mk_attr("error", raw_args="\"E1\", \"pos\", msg=\"named\""),
      ]),
    ]),
  )
  assert_true(mixed_msg.message.contains("duplicate 'msg'"))

  let shadow_out = elab_diagnostic(
    ctx,
    mk_enum_site("LogErr", [
      mk_variant(
        "Failed",
        fields=[
          (Some("logger"), Prim(String)),
          (Some("rep"), Prim(Int)),
          (Some("buf"), Prim(String)),
          (Some("sp"), Option(span_ty())),
        ],
        attrs=[
          mk_attr(
            "error",
            raw_args="\"L001\", \"logger '{logger}' failed with {rep}\"",
          ),
          mk_attr("label", raw_args="sp, \"buf={buf}\", opt=true"),
        ],
      ),
    ]),
  )
  let shadow_code = decl_out_debug(shadow_out)
  assert_true(shadow_code.contains("with fn output(self, __briar_out)"))
  assert_true(shadow_code.contains("__briar_out.write_string(logger)"))
  assert_true(shadow_code.contains("let __briar_rep ="))
  assert_true(shadow_code.contains("let __briar_buf = StringBuilder()"))
  assert_true(!shadow_code.contains("with fn output(self, logger)"))

  let st_gen = elab_diagnostic(
    ctx,
    mk_struct_site(
      "GenericDiag",
      [
        mk_field("expected", Skolem(id=0, name="T", level=0)),
        mk_field("tag", Skolem(id=1, name="Tag", level=0)),
        mk_field("span", span_ty(), attrs=[
          mk_attr("label", raw_args="\"here\""),
        ]),
      ],
      raw_body="code=\"G003\", msg=\"expected {expected}\"",
      type_params=["T", "Tag"],
    ),
  )
  let st_gen_code = decl_out_debug(st_gen)
  assert_true(st_gen_code.contains("pub impl[T : Show, Tag]"))
  assert_true(st_gen_code.contains("Diagnostic for GenericDiag[T, Tag]"))
  assert_true(
    st_gen_code.contains("pub impl[T : Show, Tag] Show for GenericDiag[T, Tag]"),
  )

  let bad_trans_name = expect_diag_err(
    ctx,
    mk_enum_site("BadTransName", [
      mk_variant(
        "Wrap",
        fields=[
          (Some("inner"), Named({ pkg: "", name: "InnerErr", }, [])),
          (Some("extra"), Prim(Int)),
        ],
        attrs=[mk_attr("transparent", raw_args="missing")],
      ),
    ]),
  )
  assert_true(
    bad_trans_name.message.contains("unknown delegation field 'missing'"),
  )

  let bad_trans_idx = expect_diag_err(
    ctx,
    mk_enum_site("BadTransIdx", [
      mk_variant(
        "Wrap",
        fields=[(None, Named({ pkg: "", name: "InnerErr", }, []))],
        attrs=[mk_attr("transparent", raw_args="5")],
      ),
    ]),
  )
  assert_true(
    bad_trans_idx.message.contains("delegation field index 5 out of range"),
  )

  let trailing_comma_trans = elab_diagnostic(
    ctx,
    mk_enum_site("TrailingCommaTrans", [
      mk_variant(
        "Wrap",
        fields=[
          (Some("inner"), Named({ pkg: "", name: "InnerErr", }, [])),
          (Some("extra"), Prim(Int)),
        ],
        attrs=[mk_attr("transparent", raw_args="inner,")],
      ),
    ]),
  )
  assert_true(
    decl_out_debug(trailing_comma_trans).contains(
      "Diagnostic::to_report(inner)",
    ),
  )

  let extra_arg_trans = expect_diag_err(
    ctx,
    mk_enum_site("ExtraArgTrans", [
      mk_variant(
        "Wrap",
        fields=[
          (Some("inner"), Named({ pkg: "", name: "InnerErr", }, [])),
          (Some("extra"), Prim(Int)),
        ],
        attrs=[mk_attr("transparent", raw_args="inner, extra")],
      ),
    ]),
  )
  assert_true(
    extra_arg_trans.message.contains("accepts at most 1 field argument"),
  )
}
