// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct QParser {
  src : StringView
  mut i : Int32
}

///|
fn QParser::here(self : QParser) -> Int32 {
  if self.i < self.src.length() {
    self.src.at(self.i).to_int()
  } else {
    -1
  }
}

///|
fn QParser::peek(self : QParser, k : Int32) -> Int32 {
  let at = self.i + k
  if at < self.src.length() {
    self.src.at(at).to_int()
  } else {
    -1
  }
}

///|
fn QParser::eat(self : QParser, c : Int32) -> Bool {
  if self.here() == c {
    self.i += 1
    true
  } else {
    false
  }
}

///|
fn QParser::fail(self : QParser) -> @moonjson.Refused {
  @moonjson.Syntax(path=self.src.to_owned(), at=self.i)
}

///|
fn QParser::space(self : QParser) -> Unit {
  while is_space(self.here()) {
    self.i += 1
  }
}

///|
fn is_space(c : Int32) -> Bool {
  c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D
}

///|
fn is_name_char(c : Int32, first : Bool) -> Bool {
  c == 0x5F ||
  (c >= 0x41 && c <= 0x5A) ||
  (c >= 0x61 && c <= 0x7A) ||
  c > 0x7F ||
  (!first && c >= 0x30 && c <= 0x39)
}

///|
fn QParser::shorthand(self : QParser) -> String raise @moonjson.Refused {
  let start = self.i
  while is_name_char(self.here(), self.i == start) {
    self.i += 1
  }
  if self.i == start {
    raise self.fail()
  }
  self.src[start:self.i].to_owned()
}

///|
fn QParser::starts_int(self : QParser) -> Bool {
  self.here() == 0x2D || (self.here() >= 0x30 && self.here() <= 0x39)
}

///|
let exact : Int64 = 9007199254740991L

///|
fn QParser::integer(self : QParser) -> Int64 raise @moonjson.Refused {
  let negative = self.eat(0x2D)
  let start = self.i
  let mut value = 0L
  while self.here() >= 0x30 && self.here() <= 0x39 {
    value = value * 10L + (self.here() - 0x30).to_int64()
    if value > exact {
      raise self.fail()
    }
    self.i += 1
  }
  if self.i == start {
    raise self.fail()
  }
  if self.i - start > 1 && self.src.at(start).to_int() == 0x30 {
    raise self.fail()
  }
  if negative {
    if value == 0L {
      raise self.fail()
    }
    -value
  } else {
    value
  }
}

///|
fn QParser::string(self : QParser) -> String raise @moonjson.Refused {
  let quote = self.here()
  self.i += 1
  let out = StringBuilder()
  while true {
    let c = self.here()
    if c < 0 {
      raise self.fail()
    }
    if c == quote {
      self.i += 1
      return out.to_string()
    }
    if c == 0x5C {
      self.i += 1
      let e = self.here()
      self.i += 1
      match e {
        0x62 => out.write_char('\u{08}')
        0x66 => out.write_char('\u{0C}')
        0x6E => out.write_char('\n')
        0x72 => out.write_char('\r')
        0x74 => out.write_char('\t')
        0x2F => out.write_char('/')
        0x5C => out.write_char('\\')
        0x75 => out.write_char(self.codepoint())
        _ =>
          if e == quote {
            out.write_char(e.unsafe_to_char())
          } else {
            raise self.fail()
          }
      }
    } else if c < 0x20 {
      raise self.fail()
    } else {
      self.i += 1
      out.write_char(c.unsafe_to_char())
    }
  }
  out.to_string()
}

///|
fn QParser::codepoint(self : QParser) -> Char raise @moonjson.Refused {
  let hi = self.quad()
  if hi < 0xD800 || hi > 0xDFFF {
    return hi.unsafe_to_char()
  }
  if hi >= 0xDC00 {
    raise self.fail()
  }
  if self.here() != 0x5C || self.peek(1) != 0x75 {
    raise self.fail()
  }
  self.i += 2
  let lo = self.quad()
  if lo < 0xDC00 || lo > 0xDFFF {
    raise self.fail()
  }
  (0x10000 + (hi - 0xD800) * 0x400 + (lo - 0xDC00)).unsafe_to_char()
}

///|
fn QParser::quad(self : QParser) -> Int32 raise @moonjson.Refused {
  let mut value = 0
  for _ in 0..<4 {
    let digit = nibble(self.here())
    if digit < 0 {
      raise self.fail()
    }
    value = value * 16 + digit
    self.i += 1
  }
  value
}

///|
fn nibble(c : Int32) -> Int32 {
  if c >= 0x30 && c <= 0x39 {
    c - 0x30
  } else if c >= 0x61 && c <= 0x66 {
    c - 0x61 + 10
  } else if c >= 0x41 && c <= 0x46 {
    c - 0x41 + 10
  } else {
    -1
  }
}

///|
fn QParser::ahead(self : QParser, word : String) -> Bool {
  if self.i + word.length() > self.src.length() {
    return false
  }
  for k in 0..<word.length() {
    if self.src.at(self.i + k) != word.at(k) {
      return false
    }
  }
  true
}

///|
fn QParser::number(self : QParser) -> Double raise @moonjson.Refused {
  let start = self.i
  if self.eat(0x2D) {
    ()
  }
  while self.here() >= 0x30 && self.here() <= 0x39 {
    self.i += 1
  }
  if self.eat(0x2E) {
    while self.here() >= 0x30 && self.here() <= 0x39 {
      self.i += 1
    }
  }
  if self.here() == 0x65 || self.here() == 0x45 {
    self.i += 1
    if self.here() == 0x2B || self.here() == 0x2D {
      self.i += 1
    }
    while self.here() >= 0x30 && self.here() <= 0x39 {
      self.i += 1
    }
  }
  let value = @moonjson.loads(self.src[start:self.i]) catch {
    _ => raise self.fail()
  }
  match value {
    Number(n, ..) => n
    _ => raise self.fail()
  }
}
