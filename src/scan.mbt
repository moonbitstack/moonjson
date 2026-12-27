// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct Reader {
  src : StringView
  flavor : Flavor
  mut i : Int32
  mut keys : Int32
}

///|
/// Line and column are counted only once something has gone wrong, so the
/// reader carries no bookkeeping through the common case.
fn Reader::spot(self : Reader, at : Int32) -> At {
  let mut line = 1
  let mut column = 1
  for k in 0..<at {
    if self.src.at(k).to_int() == 0x0A {
      line += 1
      column = 1
    } else {
      column += 1
    }
  }
  { at, line, column, }
}

///|
/// The code unit at `k`, or -1 past the end.
fn Reader::peek(self : Reader, k : Int32) -> Int32 {
  if k < self.src.length() {
    self.src.at(k).to_int()
  } else {
    -1
  }
}

///|
fn Reader::here(self : Reader) -> Int32 {
  self.peek(self.i)
}

///|
fn Reader::fail(self : Reader) -> Refused {
  let c = self.here()
  if c < 0 {
    Truncated(self.spot(self.i))
  } else {
    Unexpected(self.spot(self.i), c.unsafe_to_char())
  }
}

///|
fn Reader::space(self : Reader) -> Unit raise Refused {
  let mut going = true
  while going {
    let c = self.here()
    if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D {
      self.i += 1
    } else if self.flavor.extra_space && is_extra_space(c) {
      self.i += 1
    } else if self.flavor.comments && c == 0x2F && self.peek(self.i + 1) == 0x2F {
      self.i += 2
      while self.here() >= 0 && !ends_line(self.here()) {
        self.i += 1
      }
    } else if self.flavor.comments && c == 0x2F && self.peek(self.i + 1) == 0x2A {
      let start = self.i
      self.i += 2
      let mut closed = false
      while !closed {
        if self.here() < 0 {
          raise Truncated(self.spot(start))
        } else if self.here() == 0x2A && self.peek(self.i + 1) == 0x2F {
          self.i += 2
          closed = true
        } else {
          self.i += 1
        }
      }
    } else {
      going = false
    }
  }
}

///|
fn ends_line(c : Int32) -> Bool {
  c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
}

///|
/// The whitespace ECMAScript 5 recognises (JSON5 §2).
fn is_extra_space(c : Int32) -> Bool {
  c == 0x0B ||
  c == 0x0C ||
  c == 0xA0 ||
  c == 0xFEFF ||
  c == 0x2028 ||
  c == 0x2029 ||
  c == 0x1680 ||
  (c >= 0x2000 && c <= 0x200A) ||
  c == 0x202F ||
  c == 0x205F ||
  c == 0x3000
}

///|
fn Reader::word(self : Reader, want : String) -> Unit raise Refused {
  let start = self.i
  for k in 0..<want.length() {
    if self.peek(start + k) != want.at(k).to_int() {
      self.i = start + k
      raise self.fail()
    }
  }
  self.i = start + want.length()
}

///|
/// An unquoted member name (JSON5 §4): an ECMAScript identifier.
fn Reader::name(self : Reader) -> String raise Refused {
  let begin = self.i
  let out = StringBuilder()
  let mut run = self.i
  let mut first = true
  let mut escaped = false
  while true {
    let c = self.here()
    if c == 0x5C && self.peek(self.i + 1) == 0x75 {
      out.write_view(self.src[run:self.i])
      let at = self.i
      self.i += 2
      let value = self.quad(at)
      if !is_name_part(value, first) {
        raise BadEscape(self.spot(at))
      }
      out.write_char(value.unsafe_to_char())
      first = false
      escaped = true
      run = self.i
      continue
    }
    if !is_name_part(c, first) {
      break
    }
    self.i += 1
    first = false
  }
  if first {
    raise self.fail()
  }
  let res = if !escaped {
    self.src[begin:self.i].to_owned()
  } else {
    out.write_view(self.src[run:self.i])
    out.to_string()
  }
  if self.flavor.max_string_bytes > 0 &&
    res.length() > self.flavor.max_string_bytes {
    raise Exceeded(self.spot(begin), "string length exceeds max_string_bytes")
  }
  res
}

///|
fn is_name_part(c : Int32, first : Bool) -> Bool {
  c == 0x24 ||
  c == 0x5F ||
  (c >= 0x41 && c <= 0x5A) ||
  (c >= 0x61 && c <= 0x7A) ||
  c > 0x7F ||
  (!first && c >= 0x30 && c <= 0x39)
}

///|
fn Reader::text(self : Reader) -> String raise Refused {
  let quote = self.here()
  let open = self.i
  let limit = self.flavor.max_string_bytes
  self.i += 1
  let out = StringBuilder()
  let mut run = self.i
  while self.here() >= 0 {
    let c = self.here()
    if c == quote {
      out.write_view(self.src[run:self.i])
      self.i += 1
      let res = out.to_string()
      if limit > 0 && res.length() > limit {
        raise Exceeded(
          self.spot(open),
          "string length exceeds max_string_bytes",
        )
      }
      return res
    }
    if c == 0x5C {
      out.write_view(self.src[run:self.i])
      self.escape(out)
      run = self.i
      continue
    }
    if c < 0x20 {
      raise self.fail()
    }
    if limit > 0 && self.i - open > limit * 6 {
      raise Exceeded(self.spot(open), "string length exceeds max_string_bytes")
    }
    self.i += 1
  }
  raise Truncated(self.spot(open))
}

///|
fn Reader::escape(self : Reader, out : StringBuilder) -> Unit raise Refused {
  let start = self.i
  self.i += 1
  let c = self.here()
  self.i += 1
  match c {
    0x22 => out.write_char('"')
    0x5C => out.write_char('\\')
    0x2F => out.write_char('/')
    0x62 => out.write_char('\u{08}')
    0x66 => out.write_char('\u{0C}')
    0x6E => out.write_char('\n')
    0x72 => out.write_char('\r')
    0x74 => out.write_char('\t')
    0x75 => out.write_char(self.unicode(start))
    _ => self.loose_escape(out, c, start)
  }
}

///|
fn Reader::loose_escape(
  self : Reader,
  out : StringBuilder,
  c : Int32,
  start : Int32,
) -> Unit raise Refused {
  if c < 0 {
    raise Truncated(self.spot(start))
  }
  if !self.flavor.extra_escapes {
    raise BadEscape(self.spot(start))
  }
  match c {
    0x0A | 0x2028 | 0x2029 => ()
    0x0D => if self.here() == 0x0A { self.i += 1 }
    0x76 => out.write_char('\u{0B}')
    0x78 => out.write_char(self.hex_byte(start))
    0x30 =>
      if self.here() >= 0x30 && self.here() <= 0x39 {
        raise BadEscape(self.spot(start))
      } else {
        out.write_char('\u{00}')
      }
    _ =>
      if c >= 0x31 && c <= 0x39 {
        raise BadEscape(self.spot(start))
      } else {
        out.write_char(c.unsafe_to_char())
      }
  }
}

///|
/// `\uXXXX`, joining a surrogate pair into the one character it stands for.
fn Reader::unicode(self : Reader, start : Int32) -> Char raise Refused {
  let hi = self.quad(start)
  if hi < 0xD800 || hi > 0xDFFF {
    return hi.unsafe_to_char()
  }
  if hi >= 0xDC00 {
    if self.flavor.surrogates {
      return replacement
    }
    raise BadEscape(self.spot(start))
  }
  if self.here() != 0x5C || self.peek(self.i + 1) != 0x75 {
    if self.flavor.surrogates {
      return replacement
    }
    raise BadEscape(self.spot(start))
  }
  let pair = self.i
  self.i += 2
  let lo = self.quad(pair)
  if lo < 0xDC00 || lo > 0xDFFF {
    if self.flavor.surrogates {
      return replacement
    }
    raise BadEscape(self.spot(pair))
  }
  (0x10000 + (hi - 0xD800) * 0x400 + (lo - 0xDC00)).unsafe_to_char()
}

///|
fn Reader::quad(self : Reader, start : Int32) -> Int32 raise Refused {
  let mut v = 0
  for _ in 0..<4 {
    let d = nibble(self.here())
    if d < 0 {
      raise BadEscape(self.spot(start))
    }
    v = (v << 4) | d
    self.i += 1
  }
  v
}

///|
fn Reader::hex_byte(self : Reader, start : Int32) -> Char raise Refused {
  let hi = nibble(self.here())
  let lo = nibble(self.peek(self.i + 1))
  if hi < 0 || lo < 0 {
    raise BadEscape(self.spot(start))
  }
  self.i += 2
  ((hi << 4) | lo).unsafe_to_char()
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
let replacement : Char = '\u{FFFD}'
