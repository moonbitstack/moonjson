// Pretty-printing JSON — configurable indentation, line endings, width folding,
// and a text-to-text entry point.
// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// How to lay a document out.
#derive(Eq, Debug)
pub(all) struct Format {
  /// Spaces per level. Zero writes the whole document on one line.
  indent : Int32
  /// One tab per level instead of spaces; `indent` is then ignored.
  tabs : Bool
  /// A carriage return before each line feed, for a file Windows reads.
  crlf : Bool
  /// Sort members by name, code point by code point.
  sort : Bool
  /// Escape everything above U+007F so the output is plain ASCII.
  ascii : Bool
  /// Maximum line width for inline folding of short arrays/objects (`0` = off).
  max_width : Int32
}

///|
pub extend Format with Eq::{equal, not_equal}

///|
pub extend Format with Debug::{to_repr}

///|
/// The default: two spaces a level, LF line endings, the order the tree keeps.
pub let pretty : Format = {
  indent: 2,
  tabs: false,
  crlf: false,
  sort: false,
  ascii: false,
  max_width: 0,
}

///|
/// Build a format by naming the parts that differ from the default.
pub fn Format::new(
  indent~ : Int32 = pretty.indent,
  tabs~ : Bool = pretty.tabs,
  crlf~ : Bool = pretty.crlf,
  sort~ : Bool = pretty.sort,
  ascii~ : Bool = pretty.ascii,
  max_width~ : Int32 = pretty.max_width,
) -> Format {
  { indent, tabs, crlf, sort, ascii, max_width, }
}

///|
/// Resolve a base `Format` against flat overrides using `@moonknob.Merge`.
#callsite(autofill(loc))
pub fn Format::resolve(
  style~ : Format = pretty,
  indent? : Int32,
  tabs? : Bool,
  crlf? : Bool,
  sort? : Bool,
  ascii? : Bool,
  max_width? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Format] = Ignore,
  loc~ : SourceLoc,
) -> Format {
  let merge = @moonknob.Merge::new(wins)
  let merged : Format = {
    indent: merge.pick("indent", style.indent, indent),
    tabs: merge.pick("tabs", style.tabs, tabs),
    crlf: merge.pick("crlf", style.crlf, crlf),
    sort: merge.pick("sort", style.sort, sort),
    ascii: merge.pick("ascii", style.ascii, ascii),
    max_width: merge.pick("max_width", style.max_width, max_width),
  }
  merge.settle(clash, style, merged, "Format::resolve: style and args", loc~)
}

///|
/// Write a tree in the chosen shape.
pub fn format(value : Json, style~ : Format = pretty) -> String {
  if style.indent == 0 && !style.tabs {
    return @moonjson.dumps(value, sort=style.sort, ascii=style.ascii)
  }
  let base = if style.max_width > 0 {
    let out = StringBuilder()
    write_width(out, value, style, 0)
    out.to_string()
  } else {
    let width : Int32 = if style.tabs { 1 } else { style.indent }
    let raw = @moonjson.dumps(
      value,
      indent=width,
      sort=style.sort,
      ascii=style.ascii,
    )
    if style.tabs {
      leading_spaces_to_tabs(raw, width)
    } else {
      raw
    }
  }
  if style.crlf {
    lf_to_crlf(base)
  } else {
    base
  }
}

///|
fn write_indent(out : StringBuilder, style : Format, level : Int32) -> Unit {
  if style.tabs {
    for _ in 0..<level {
      out.write_char('\t')
    }
  } else {
    for _ in 0..<(style.indent * level) {
      out.write_char(' ')
    }
  }
}

///|
fn write_width(
  out : StringBuilder,
  value : Json,
  style : Format,
  level : Int32,
) -> Unit {
  let compact = @moonjson.dumps(value, sort=style.sort, ascii=style.ascii)
  let prefix = if style.tabs { level * 2 } else { level * style.indent }
  if prefix + compact.length() <= style.max_width {
    out.write_string(compact)
    return
  }
  match value {
    Array(items) => {
      if items.length() == 0 {
        out.write_string("[]")
        return
      }
      out.write_char('[')
      for i, item in items {
        if i > 0 {
          out.write_char(',')
        }
        out.write_char('\n')
        write_indent(out, style, level + 1)
        write_width(out, item, style, level + 1)
      }
      out.write_char('\n')
      write_indent(out, style, level)
      out.write_char(']')
    }
    Object(members) => {
      if members.length() == 0 {
        out.write_string("{}")
        return
      }
      let keys : Array[String] = []
      for k, _ in members {
        keys.push(k)
      }
      if style.sort {
        keys.sort()
      }
      out.write_char('{')
      for i, k in keys {
        if i > 0 {
          out.write_char(',')
        }
        out.write_char('\n')
        write_indent(out, style, level + 1)
        out.write_string(@moonjson.dumps(Json::string(k), ascii=style.ascii))
        out.write_string(": ")
        write_width(out, members.get(k).unwrap(), style, level + 1)
      }
      out.write_char('\n')
      write_indent(out, style, level)
      out.write_char('}')
    }
    _ => out.write_string(compact)
  }
}

///|
/// Read a document and write it back in the chosen shape.
pub fn reformat(
  text : StringView,
  style~ : Format = pretty,
) -> String raise @moonjson.Refused {
  format(@json.loads(text), style~)
}

///|
/// The same, from the UTF-8 bytes of a document.
pub fn reformat_bytes(
  input : BytesView,
  style~ : Format = pretty,
) -> Bytes raise @moonjson.Refused {
  let text = @utf8.decode(input, ignore_bom=true) catch {
    _ => raise @moonjson.BadUtf8({ at: 0, line: 1, column: 1, })
  }
  @utf8.encode(reformat(text[:], style~)[:])
}

///|
fn leading_spaces_to_tabs(text : String, width : Int32) -> String {
  let view = text[:]
  let out = StringBuilder()
  let n = view.length()
  let mut i : Int32 = 0
  let mut at_line_start = true
  while i < n {
    let cp = view.at(i).to_int()
    if at_line_start && cp == 0x20 {
      let mut j = i
      while j < n && view.at(j).to_int() == 0x20 {
        j += 1
      }
      let count = j - i
      let tabs = count / width
      let mut k : Int32 = 0
      while k < tabs {
        out.write_char('\t')
        k += 1
      }
      let mut rest : Int32 = 0
      while rest < count % width {
        out.write_char(' ')
        rest += 1
      }
      i = j
      at_line_start = false
    } else {
      out.write_char(cp.unsafe_to_char())
      at_line_start = cp == 0x0A
      i += 1
    }
  }
  out.to_string()
}

///|
fn lf_to_crlf(text : String) -> String {
  let view = text[:]
  let out = StringBuilder()
  let n = view.length()
  let mut i : Int32 = 0
  while i < n {
    let cp = view.at(i).to_int()
    if cp == 0x0A {
      out.write_char('\r')
    }
    out.write_char(cp.unsafe_to_char())
    i += 1
  }
  out.to_string()
}
