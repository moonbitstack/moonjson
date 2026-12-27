// Hjson — a user interface for JSON: https://hjson.github.io/
// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn to_char(c : Int32) -> Char {
  c.unsafe_to_char()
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
fn is_ws(c : Int32) -> Bool {
  c == 0x20 || c == 0x09 || c == 0x0D || c == 0x0A
}

///|
priv struct Parser {
  src : StringView
  mut i : Int32
}

///|
fn Parser::peek(self : Parser, k : Int32) -> Int32 {
  if k < self.src.length() {
    self.src.at(k).to_int()
  } else {
    -1
  }
}

///|
fn Parser::here(self : Parser) -> Int32 {
  self.peek(self.i)
}

///|
fn Parser::error(self : Parser, why : String) -> @moonjson.Refused {
  @moonjson.Bad(at=self.i, why~)
}

///|
fn Parser::white(self : Parser) -> Unit raise @moonjson.Refused {
  while true {
    let c = self.here()
    if c < 0 {
      return
    } else if is_ws(c) {
      self.i += 1
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2F {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x23 {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2A {
      self.i += 2
      while true {
        if self.here() < 0 {
          raise self.error("unterminated comment")
        } else if self.here() == 0x2A && self.peek(self.i + 1) == 0x2F {
          self.i += 2
          break
        } else {
          self.i += 1
        }
      }
    } else {
      return
    }
  }
}

///|
fn Parser::white_inline(self : Parser) -> Unit raise @moonjson.Refused {
  while true {
    let c = self.here()
    if c == 0x20 || c == 0x09 || c == 0x0D {
      self.i += 1
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2F {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x23 {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2A {
      self.i += 2
      while true {
        if self.here() < 0 {
          raise self.error("unterminated comment")
        } else if self.here() == 0x2A && self.peek(self.i + 1) == 0x2F {
          self.i += 2
          break
        } else {
          self.i += 1
        }
      }
    } else {
      return
    }
  }
}

///|
fn Parser::line_indent(self : Parser) -> Int32 {
  let mut k = self.i
  while k > 0 {
    let c = self.src.at(k - 1).to_int()
    if c == 0x0A || c == 0x0D {
      break
    }
    k -= 1
  }
  let mut n = 0
  while k + n < self.i {
    let c = self.src.at(k + n).to_int()
    if c == 0x20 || c == 0x09 {
      n += 1
    } else {
      break
    }
  }
  n
}

///|
fn Parser::ws_cont(
  self : Parser,
  brace_open : Bool,
  base : Int32,
) -> Bool raise @moonjson.Refused {
  let mut result = false
  let mut done = false
  while !done {
    let c = self.here()
    if c < 0 {
      result = false
      done = true
    } else if is_ws(c) {
      self.i += 1
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2F {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x23 {
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else if c == 0x2F && self.peek(self.i + 1) == 0x2A {
      self.i += 2
      let mut closed = false
      while !closed {
        if self.here() < 0 {
          raise self.error("unterminated comment")
        } else if self.here() == 0x2A && self.peek(self.i + 1) == 0x2F {
          self.i += 2
          closed = true
        } else {
          self.i += 1
        }
      }
    } else if brace_open {
      result = true
      done = true
    } else if c == 0x7D || c == 0x5D {
      result = false
      done = true
    } else if self.line_indent() < base {
      result = false
      done = true
    } else {
      result = true
      done = true
    }
  }
  result
}

///|
fn Parser::skip_inline_space(self : Parser) -> Unit {
  while true {
    let c = self.here()
    if c == 0x20 || c == 0x09 || c == 0x0D {
      self.i += 1
    } else {
      return
    }
  }
}

///|
fn Parser::bareword_is_member(self : Parser) -> Bool {
  let mut k = self.i
  while k < self.src.length() {
    let c = self.src.at(k).to_int()
    if c == 0x3A {
      return true
    }
    if c == 0x0A || c == 0x0D || c == 0x2C || c == 0x7D || c == 0x5D {
      return false
    }
    k += 1
  }
  false
}

///|
fn Parser::read_string(
  self : Parser,
  q : Int32,
) -> String raise @moonjson.Refused {
  self.i += 1
  let sb = StringBuilder()
  let mut run = self.i
  let mut result = ""
  let mut done = false
  while !done {
    let c = self.here()
    if c < 0 {
      raise self.error("unterminated string")
    } else if c == q {
      sb.write_view(self.src[run:self.i])
      self.i += 1
      result = sb.to_string()
      done = true
    } else if c == 0x5C {
      sb.write_view(self.src[run:self.i])
      self.read_escape(sb)
      run = self.i
    } else if c < 0x20 {
      raise self.error("control character in string")
    } else {
      self.i += 1
    }
  }
  result
}

///|
fn Parser::read_escape(
  self : Parser,
  sb : StringBuilder,
) -> Unit raise @moonjson.Refused {
  self.i += 1
  let c = self.here()
  self.i += 1
  match c {
    0x22 => sb.write_char(to_char(0x22))
    0x5C => sb.write_char(to_char(0x5C))
    0x2F => sb.write_char(to_char(0x2F))
    0x62 => sb.write_char(to_char(0x08))
    0x66 => sb.write_char(to_char(0x0C))
    0x6E => sb.write_char(to_char(0x0A))
    0x72 => sb.write_char(to_char(0x0D))
    0x74 => sb.write_char(to_char(0x09))
    0x75 => {
      let cp = self.read_hex4()
      sb.write_char(to_char(cp))
    }
    _ => raise self.error("invalid escape sequence")
  }
}

///|
fn Parser::read_hex4(self : Parser) -> Int32 raise @moonjson.Refused {
  let mut v = 0
  for _ in 0..<4 {
    let d = nibble(self.here())
    if d < 0 {
      raise self.error("bad \\u escape")
    }
    v = (v << 4) | d
    self.i += 1
  }
  v
}
