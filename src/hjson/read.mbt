// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Parser::read_keyname(self : Parser) -> String raise @moonjson.Refused {
  let c = self.here()
  if c == 0x22 {
    return self.read_string(0x22)
  }
  if c == 0x27 {
    if self.peek(self.i + 1) == 0x27 && self.peek(self.i + 2) == 0x27 {
      raise self.error("expected a member name")
    }
    return self.read_string(0x27)
  }
  let start = self.i
  let mut space = -1
  let mut name = ""
  let mut done = false
  while !done {
    let d = self.here()
    if d < 0 {
      raise self.error("expected a member name")
    } else if d == 0x3A || d == 0x0A || d == 0x0D {
      let stop = if space >= 0 { space } else { self.i }
      if stop == start {
        raise self.error("expected a member name")
      }
      if space >= 0 && space != self.i - 1 {
        raise self.error("a member name may not hold a space")
      }
      self.i = stop
      name = self.src[start:stop].to_owned()
      done = true
    } else if d == 0x7B || d == 0x7D || d == 0x5B || d == 0x5D || d == 0x2C {
      raise self.error("expected a member name")
    } else {
      if d == 0x20 || d == 0x09 {
        if space < 0 || space == self.i - 1 {
          space = self.i
        } else {
          raise self.error("a member name may not hold a space")
        }
      }
      self.i += 1
    }
  }
  name
}

///|
fn is_number_string(token : String) -> Bool {
  let n = token.length()
  if n == 0 {
    return false
  }
  let mut k = 0
  if token[k] == '+' || token[k] == '-' {
    k += 1
  }
  if k < n &&
    token[k] == '0' &&
    k + 1 < n &&
    (token[k + 1] == 'x' || token[k + 1] == 'X') {
    if n <= k + 2 {
      return false
    }
    for j in (k + 2)..<n {
      if nibble(token[j].to_int()) < 0 {
        return false
      }
    }
    return true
  }
  let mut has_digit = false
  while k < n && token[k] >= '0' && token[k] <= '9' {
    k += 1
    has_digit = true
  }
  if k < n && token[k] == '.' {
    k += 1
    while k < n && token[k] >= '0' && token[k] <= '9' {
      k += 1
      has_digit = true
    }
  }
  if k < n && (token[k] == 'e' || token[k] == 'E') {
    k += 1
    if k < n && (token[k] == '+' || token[k] == '-') {
      k += 1
    }
    while k < n && token[k] >= '0' && token[k] <= '9' {
      k += 1
    }
  }
  has_digit && k == n
}

///|
fn Parser::parse_number_string(
  self : Parser,
  token : String,
) -> Json raise @moonjson.Refused {
  if token.length() >= 3 &&
    token[0] == '0' &&
    (token[1] == 'x' || token[1] == 'X') {
    let mut value = 0.0
    for j in 2..<token.length() {
      value = value * 16.0 + nibble(token[j].to_int()).to_double()
    }
    return Json::number(value)
  }
  let d = @string.parse_double(token) catch {
    _ => raise self.error("not a number: " + token)
  }
  Json::number(d)
}

///|
fn Parser::scalar(self : Parser) -> Json raise @moonjson.Refused {
  let c = self.here()
  if c < 0 {
    raise self.error("unexpected end of input")
  } else if c == 0x22 {
    return Json::string(self.read_string(0x22))
  } else if c == 0x27 {
    if self.peek(self.i + 1) == 0x27 && self.peek(self.i + 2) == 0x27 {
      return Json::string(self.read_mlstring(0x27))
    }
    return Json::string(self.read_string(0x27))
  }
  let token = self.read_quoteless()
  if token == "true" {
    return Json::boolean(true)
  } else if token == "false" {
    return Json::boolean(false)
  } else if token == "null" {
    return Json::null()
  } else if is_number_string(token) {
    return self.parse_number_string(token)
  } else {
    return Json::string(token)
  }
}

///|
fn Parser::scalar_or_object(self : Parser) -> Json raise @moonjson.Refused {
  if self.bareword_is_member() {
    return self.read_object(false)
  }
  self.scalar()
}

///|
fn Parser::value(self : Parser) -> Json raise @moonjson.Refused {
  self.white()
  let c = self.here()
  if c < 0 {
    raise self.error("unexpected end of input")
  } else if c == 0x7B {
    return self.read_object(true)
  } else if c == 0x5B {
    return self.read_array(true)
  } else if c == 0x22 {
    return Json::string(self.read_string(0x22))
  } else if c == 0x27 {
    if self.peek(self.i + 1) == 0x27 && self.peek(self.i + 2) == 0x27 {
      return Json::string(self.read_mlstring(0x27))
    }
    return Json::string(self.read_string(0x27))
  } else if c == 0x2D && is_ws(self.peek(self.i + 1)) {
    return self.read_array(false)
  } else {
    return self.scalar_or_object()
  }
}

///|
fn Parser::read_object(
  self : Parser,
  brace_open : Bool,
) -> Json raise @moonjson.Refused {
  if brace_open {
    self.i += 1
  }
  let members : Map[String, Json] = Map([])
  let base = self.line_indent()
  while true {
    if !self.ws_cont(brace_open, base) {
      break
    }
    let c = self.here()
    if brace_open && c == 0x7D {
      self.i += 1
      break
    }
    if !brace_open && (c == 0x7D || c == 0x5D) {
      break
    }
    if c == 0x2C {
      self.i += 1
      continue
    }
    let key = self.read_keyname()
    self.white_inline()
    if self.here() == 0x3A {
      self.i += 1
      members[key] = self.value()
    } else {
      members[key] = self.value()
    }
  }
  Json::object(members)
}

///|
fn Parser::read_array(
  self : Parser,
  brace_open : Bool,
) -> Json raise @moonjson.Refused {
  if brace_open {
    self.i += 1
  }
  let items : Array[Json] = []
  let base = self.line_indent()
  while true {
    if !self.ws_cont(brace_open, base) {
      break
    }
    let c = self.here()
    if brace_open && c == 0x5D {
      self.i += 1
      break
    }
    if !brace_open && (c == 0x5D || c == 0x7D) {
      break
    }
    if c == 0x2C {
      self.i += 1
      continue
    }
    if c == 0x2D && is_ws(self.peek(self.i + 1)) {
      self.i += 1
      self.skip_inline_space()
    }
    items.push(self.value())
  }
  Json::array(items)
}

///|
fn Parser::parse(self : Parser) -> Json raise @moonjson.Refused {
  self.white()
  let c = self.here()
  if c < 0 {
    raise self.error("empty document")
  } else if c == 0x7B {
    return self.read_object(true)
  } else if c == 0x5B {
    return self.read_array(true)
  } else if c == 0x2D && is_ws(self.peek(self.i + 1)) {
    return self.read_array(false)
  }
  if self.bareword_is_member() {
    return self.read_object(false)
  }
  self.scalar()
}

///|
/// Read one Hjson document from text.
pub fn loads(
  text : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
) -> Json raise @moonjson.Refused {
  let _ = flavor
  let p = Parser::{ src: text, i: 0, }
  let value = p.parse()
  p.white()
  if p.i < p.src.length() {
    raise @moonjson.Bad(at=p.i, why="trailing input after the document")
  }
  value
}

///|
/// Read one Hjson document from UTF-8 bytes.
pub fn load(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.relaxed,
  bom~ : Bool = true,
) -> Json raise @moonjson.Refused {
  let text = @utf8.decode(input, ignore_bom=bom) catch {
    _ => raise @moonjson.Bad(at=0, why="utf8")
  }
  loads(text[:], flavor~)
}
