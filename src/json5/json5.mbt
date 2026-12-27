// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Read one JSON5 document.
pub fn loads(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
) -> Json raise @moonjson.Refused {
  @moonjson.loads(input, flavor~)
}

///|
/// The same, from UTF-8 bytes.
pub fn load(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
  bom~ : Bool = true,
) -> Json raise @moonjson.Refused {
  @moonjson.load(input, flavor~, bom~)
}

///|
/// Write a tree as strict JSON, or as idiomatic JSON5 when `unquoted` / `single`
/// is enabled.
pub fn dumps(
  value : Json,
  indent~ : Int32 = 0,
  ascii~ : Bool = false,
  sort~ : Bool = false,
  unquoted~ : Bool = false,
  single~ : Bool = false,
) -> String {
  if !unquoted && !single {
    return @moonjson.dumps(value, indent~, ascii~, sort~)
  }
  let out = StringBuilder()
  write_json5(out, value, indent, 0, ascii, sort, unquoted, single)
  out.to_string()
}

///|
/// The same, as UTF-8 bytes.
pub fn dump(
  value : Json,
  indent~ : Int32 = 0,
  ascii~ : Bool = false,
  sort~ : Bool = false,
  unquoted~ : Bool = false,
  single~ : Bool = false,
) -> Bytes {
  @utf8.encode(dumps(value, indent~, ascii~, sort~, unquoted~, single~)[:])
}

///|
fn is_ident(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for i in 0..<s.length() {
    let c = s.at(i).to_int()
    let ok = c == 0x24 ||
      c == 0x5F ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      (i > 0 && c >= 0x30 && c <= 0x39)
    if !ok {
      return false
    }
  }
  true
}

///|
fn write_str(
  out : StringBuilder,
  s : String,
  ascii : Bool,
  single : Bool,
) -> Unit {
  if !single && !ascii {
    out.write_string(@moonjson.dumps(Json::string(s), ascii~))
    return
  }
  let q = if single { '\'' } else { '"' }
  out.write_char(q)
  for ch in s {
    let code = ch.to_int()
    if ch == q {
      out.write_char('\\')
      out.write_char(q)
    } else if code == 0x5C {
      out.write_string("\\\\")
    } else if code == 0x08 {
      out.write_string("\\b")
    } else if code == 0x0C {
      out.write_string("\\f")
    } else if code == 0x0A {
      out.write_string("\\n")
    } else if code == 0x0D {
      out.write_string("\\r")
    } else if code == 0x09 {
      out.write_string("\\t")
    } else if code < 0x20 || (ascii && code > 0x7E) {
      let esc = @moonjson.dumps(Json::string(ch.to_string()), ascii=true)
      out.write_view(esc[1:esc.length() - 1])
    } else {
      out.write_char(ch)
    }
  }
  out.write_char(q)
}

///|
fn write_pad(out : StringBuilder, indent : Int32, level : Int32) -> Unit {
  for _ in 0..<(indent * level) {
    out.write_char(' ')
  }
}

///|
fn write_json5(
  out : StringBuilder,
  value : Json,
  indent : Int32,
  level : Int32,
  ascii : Bool,
  sort : Bool,
  unquoted : Bool,
  single : Bool,
) -> Unit {
  match value {
    Null | True | False | Number(_, ..) =>
      out.write_string(@moonjson.dumps(value, ascii~, sort~))
    String(s) => write_str(out, s, ascii, single)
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
        if indent > 0 {
          out.write_char('\n')
          write_pad(out, indent, level + 1)
        }
        write_json5(out, item, indent, level + 1, ascii, sort, unquoted, single)
      }
      if indent > 0 {
        out.write_char('\n')
        write_pad(out, indent, level)
      }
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
      if sort {
        keys.sort()
      }
      out.write_char('{')
      for i, k in keys {
        if i > 0 {
          out.write_char(',')
        }
        if indent > 0 {
          out.write_char('\n')
          write_pad(out, indent, level + 1)
        }
        if unquoted && is_ident(k) {
          out.write_string(k)
        } else {
          write_str(out, k, ascii, single)
        }
        out.write_string(if indent > 0 { ": " } else { ":" })
        write_json5(
          out,
          members.get(k).unwrap(),
          indent,
          level + 1,
          ascii,
          sort,
          unquoted,
          single,
        )
      }
      if indent > 0 {
        out.write_char('\n')
        write_pad(out, indent, level)
      }
      out.write_char('}')
    }
  }
}
