// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Format a lossless `EdnValue` back into canonical EDN text.
pub fn format(value : EdnValue) -> String {
  let out = StringBuilder()
  write_edn(out, value)
  out.to_string()
}

///|
/// Write a `@json.Json` tree as EDN text.
pub fn dumps(value : Json) -> String {
  format(EdnValue::from_json(value))
}

///|
/// Write a `@json.Json` tree as UTF-8 EDN bytes.
pub fn dump(value : Json) -> Bytes {
  @utf8.encode(dumps(value)[:])
}

///|
fn write_edn(out : StringBuilder, value : EdnValue) -> Unit {
  match value {
    Nil => out.write_string("nil")
    Bool(true) => out.write_string("true")
    Bool(false) => out.write_string("false")
    Int(i) => out.write_string(i.to_string())
    BigInt(s) => {
      out.write_string(s)
      out.write_char('N')
    }
    Float(f) => out.write_string(f.to_string())
    Decimal(s) => {
      out.write_string(s)
      out.write_char('M')
    }
    Char(c) =>
      match c {
        '\n' => out.write_string("\\newline")
        '\r' => out.write_string("\\return")
        ' ' => out.write_string("\\space")
        '\t' => out.write_string("\\tab")
        _ => {
          out.write_char('\\')
          out.write_char(c)
        }
      }
    String(s) => write_quoted(out, s)
    Symbol(None, name) => out.write_string(name)
    Symbol(Some(ns), name) => {
      out.write_string(ns)
      out.write_char('/')
      out.write_string(name)
    }
    Keyword(None, name) => {
      out.write_char(':')
      out.write_string(name)
    }
    Keyword(Some(ns), name) => {
      out.write_char(':')
      out.write_string(ns)
      out.write_char('/')
      out.write_string(name)
    }
    List(items) => write_list(out, "(", ")", items)
    Vector(items) => write_list(out, "[", "]", items)
    Set(items) => write_list(out, "#{", "}", items)
    Map(entries) => {
      out.write_char('{')
      for i, pair in entries {
        if i > 0 {
          out.write_string(", ")
        }
        write_edn(out, pair.0)
        out.write_char(' ')
        write_edn(out, pair.1)
      }
      out.write_char('}')
    }
    Tag(tag, inner) => {
      out.write_char('#')
      out.write_string(tag)
      out.write_char(' ')
      write_edn(out, inner)
    }
  }
}

///|
fn write_list(
  out : StringBuilder,
  open : String,
  close : String,
  items : Array[EdnValue],
) -> Unit {
  out.write_string(open)
  for i, item in items {
    if i > 0 {
      out.write_char(' ')
    }
    write_edn(out, item)
  }
  out.write_string(close)
}

///|
fn write_quoted(out : StringBuilder, s : String) -> Unit {
  out.write_char('"')
  for ch in s {
    match ch {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ => out.write_char(ch)
    }
  }
  out.write_char('"')
}
