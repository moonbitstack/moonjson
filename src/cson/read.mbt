// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct CsonParser {
  lines : Array[Line]
  flavor : @moonjson.Flavor
}

///|
/// Read one CSON document.
pub fn loads(
  text : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
) -> Json raise @moonjson.Refused {
  if starts_with_brace(text) {
    return @moonjson.loads(text)
  }
  let lines = to_lines(text.to_owned())
  let parser : CsonParser = { lines, flavor, }
  if lines.length() == 0 {
    return Json::object(Map::from_array([]))
  }
  let (value, _) = parser.parse_block(0, -1)
  value
}

///|
fn starts_with_brace(text : StringView) -> Bool {
  let mut i : Int32 = 0
  while i < text.length() {
    let c = text.at(i).to_int()
    if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D {
      i += 1
    } else {
      return c == 0x7B || c == 0x5B
    }
  }
  false
}

///|
/// Read one CSON document from UTF-8 bytes.
pub fn load(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
  bom~ : Bool = true,
) -> Json raise @moonjson.Refused {
  let text = @utf8.decode(input, ignore_bom=bom) catch {
    _ => raise @moonjson.BadUtf8(@moonjson.At::{ at: 0, line: 1, column: 1, })
  }
  loads(text, flavor~)
}

///|
fn CsonParser::parse_block(
  self : CsonParser,
  idx : Int32,
  parent_indent : Int32,
) -> (Json, Int32) raise @moonjson.Refused {
  if idx >= self.lines.length() {
    return (Json::object(Map::from_array([])), idx)
  }
  let content = self.lines[idx].content
  if begins_with(content, "- ") {
    self.parse_array(idx, parent_indent)
  } else {
    self.parse_object(idx, parent_indent)
  }
}

///|
fn CsonParser::parse_object(
  self : CsonParser,
  idx : Int32,
  parent_indent : Int32,
) -> (Json, Int32) raise @moonjson.Refused {
  let members : Map[String, Json] = Map([], capacity=0)
  let mut i = idx
  while i < self.lines.length() {
    let line = self.lines[i]
    if line.indent <= parent_indent {
      break
    }
    let (key, raw_value) = parse_member_line(line.content)
    if raw_value.length() == 0 {
      if i + 1 < self.lines.length() && self.lines[i + 1].indent > line.indent {
        let (val, ni) = self.parse_block(i + 1, line.indent)
        members[key] = val
        i = ni
      } else {
        members[key] = Json::object(Map::from_array([]))
        i = i + 1
      }
    } else {
      let val = self.parse_inline_value(raw_value)
      members[key] = val
      i = i + 1
    }
  }
  (Json::object(members), i)
}

///|
fn CsonParser::parse_array(
  self : CsonParser,
  idx : Int32,
  parent_indent : Int32,
) -> (Json, Int32) raise @moonjson.Refused {
  let items : Array[Json] = []
  let mut i = idx
  while i < self.lines.length() {
    let line = self.lines[i]
    if line.indent <= parent_indent {
      break
    }
    let content = line.content
    if !begins_with(content, "- ") {
      raise @moonjson.Unexpected(
        @moonjson.At::{ at: 0, line: 1, column: 1, },
        Int32::unsafe_to_char(0x2D),
      )
    }
    let raw = content[2:]
    if raw.length() == 0 {
      if i + 1 < self.lines.length() && self.lines[i + 1].indent > line.indent {
        let (val, ni) = self.parse_block(i + 1, line.indent)
        items.push(val)
        i = ni
      } else {
        items.push(Json::object(Map::from_array([])))
        i = i + 1
      }
    } else {
      let val = self.parse_inline_value(raw)
      items.push(val)
      i = i + 1
    }
  }
  (Json::array(items), i)
}

///|
fn parse_member_line(
  content : StringView,
) -> (String, String) raise @moonjson.Refused {
  let n = content.length()
  let key_sb = StringBuilder()
  let mut in_str = 0
  let mut j = 0
  let mut colon_index = -1
  while j < n {
    let c = content.at(j).to_int()
    if in_str != 0 {
      if c == 0x5C {
        j = j + 1
        if j < n {
          j = j + 1
        } else {
          break
        }
        continue
      }
      if c == in_str {
        in_str = 0
      }
      key_sb.write_char(Int32::unsafe_to_char(c))
      j = j + 1
      continue
    }
    if c == 0x22 || c == 0x27 {
      in_str = c
      key_sb.write_char(Int32::unsafe_to_char(c))
      j = j + 1
      continue
    }
    if c == 0x3A {
      colon_index = j
      break
    }
    key_sb.write_char(Int32::unsafe_to_char(c))
    j = j + 1
  }
  if colon_index < 0 {
    raise @moonjson.Unexpected(
      @moonjson.At::{ at: 0, line: 1, column: 1, },
      Int32::unsafe_to_char(0x20),
    )
  }
  let raw_key = key_sb.to_string()
  let key = parse_key_string(raw_key)
  let raw_value = trim_leading_spaces(content[colon_index + 1:])
  (key, raw_value)
}

///|
fn parse_key_string(s : String) -> String raise @moonjson.Refused {
  let n = s.length()
  if n >= 2 {
    let a = s.at(0).to_int()
    let b = s.at(n - 1).to_int()
    if (a == 0x22 && b == 0x22) || (a == 0x27 && b == 0x27) {
      return parse_string_literal(s)
    }
  }
  rstrip(s)
}

///|
fn CsonParser::parse_inline_value(
  self : CsonParser,
  raw : StringView,
) -> Json raise @moonjson.Refused {
  let r = trim_trailing_spaces(raw)
  if r.length() == 0 {
    return Json::object(Map::from_array([]))
  }
  let first = r.at(0).to_int()
  if first == 0x27 && begins_with(r, "'''") {
    return Json::string(parse_block_string(r))
  }
  if first == 0x22 && begins_with(r, "\"\"\"") {
    return Json::string(parse_block_string(r))
  }
  if first == 0x22 {
    return Json::string(parse_string_literal(r))
  }
  if first == 0x27 {
    return Json::string(parse_string_literal(r))
  }
  if r == "true" {
    return Json::boolean(true)
  }
  if r == "false" {
    return Json::boolean(false)
  }
  if r == "null" {
    return Json::null()
  }
  match self.parse_number(r) {
    Some(d) => Json::number(d)
    None => Json::string(r)
  }
}

///|
fn CsonParser::parse_number(self : CsonParser, t : StringView) -> Double? {
  let n = t.length()
  if n == 0 {
    return None
  }
  let c0 = t.at(0).to_int()
  let c1 = if n > 1 { t.at(1).to_int() } else { 0 }
  if c0 == 0x30 && (c1 == 0x78 || c1 == 0x58) {
    if self.flavor.extra_numbers {
      parse_hex(t)
    } else {
      None
    }
  } else {
    let d = @string.parse_double(t) catch { _ => return None }
    Some(d)
  }
}

///|
fn parse_hex(t : StringView) -> Double? {
  let n = t.length()
  let mut i = 2
  if i >= n {
    return None
  }
  let mut val = 0.0
  while i < n {
    let d = hex_value(t.at(i).to_int())
    if d < 0 {
      return None
    }
    val = val * 16.0 + d.to_double()
    i = i + 1
  }
  Some(val)
}

///|
fn parse_block_string(raw : StringView) -> String {
  let quote3 = raw[0:3].to_owned()
  let close = index_of_from(raw, quote3, 3)
  let inner = match close {
    Some(c) => raw[3:c]
    None => raw[3:]
  }
  let mut body = inner
  if begins_with(body, "\n") {
    body = body[1:]
  }
  let parts = split_on(body, 0x0A)
  let min = min_indent(parts)
  let dedented : Array[StringView] = []
  for p in parts {
    dedented.push(remove_leading(p, min))
  }
  let mut joined = join_str(dedented, "\n")
  if ends_with(joined, "\n") {
    joined = joined[0:joined.length() - 1].to_owned()
  }
  rstrip(joined)
}

///|
fn parse_string_literal(s : StringView) -> String raise @moonjson.Refused {
  let n = s.length()
  let sb = StringBuilder()
  let mut j = 1
  while j < n - 1 {
    let c = s.at(j).to_int()
    if c == 0x5C {
      j = j + 1
      if j >= n - 1 {
        break
      }
      let e = s.at(j).to_int()
      match e {
        0x22 => sb.write_char(Int32::unsafe_to_char(0x22))
        0x5C => sb.write_char(Int32::unsafe_to_char(0x5C))
        0x2F => sb.write_char(Int32::unsafe_to_char(0x2F))
        0x62 => sb.write_char(Int32::unsafe_to_char(0x08))
        0x66 => sb.write_char(Int32::unsafe_to_char(0x0C))
        0x6E => sb.write_char(Int32::unsafe_to_char(0x0A))
        0x72 => sb.write_char(Int32::unsafe_to_char(0x0D))
        0x74 => sb.write_char(Int32::unsafe_to_char(0x09))
        0x75 =>
          if j + 4 < n - 1 {
            let code = read_hex4(s, j + 1)
            sb.write_char(Int32::unsafe_to_char(code))
            j = j + 4
          } else {
            sb.write_char(Int32::unsafe_to_char(e))
          }
        _ => sb.write_char(Int32::unsafe_to_char(e))
      }
      j = j + 1
    } else {
      sb.write_char(Int32::unsafe_to_char(c))
      j = j + 1
    }
  }
  sb.to_string()
}

///|
fn read_hex4(s : StringView, start : Int32) -> Int32 raise @moonjson.Refused {
  let mut v = 0
  for k in 0..<=4 {
    let d = hex_value(s.at(start + k).to_int())
    if d < 0 {
      raise @moonjson.BadEscape(@moonjson.At::{ at: 0, line: 1, column: 1, })
    }
    v = v * 16 + d
  }
  v
}
