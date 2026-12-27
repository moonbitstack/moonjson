// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Parse one EDN document into a lossless `EdnValue`.
pub fn parse(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> EdnValue raise @moonjson.Refused {
  let r : Reader = { src: input, i: 0, depth_limit: flavor.depth, }
  r.skip_ws()
  let val = r.read_value(0)
  r.skip_ws()
  if r.i < r.src.length() {
    raise @moonjson.Trailing(r.spot(r.i))
  }
  val
}

///|
/// Read one EDN document and project it to `@json.Json`.
pub fn loads(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> Json raise @moonjson.Refused {
  parse(input, flavor~).to_json()
}

///|
/// Read one EDN document from UTF-8 bytes and project it to `@json.Json`.
pub fn load(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
  bom~ : Bool = true,
) -> Json raise @moonjson.Refused {
  let text = @utf8.decode(input, ignore_bom=bom) catch {
    _ => raise @moonjson.BadUtf8({ at: 0, line: 1, column: 1, })
  }
  loads(text[:], flavor~)
}

///|
priv struct Reader {
  src : StringView
  mut i : Int32
  depth_limit : Int32
}

///|
fn Reader::spot(self : Reader, at : Int32) -> @moonjson.At {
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
fn Reader::skip_ws(self : Reader) -> Unit {
  while true {
    let c = self.here()
    if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x2C {
      self.i += 1
    } else if c == 0x3B {
      // `;` line comment
      while self.here() >= 0 && self.here() != 0x0A {
        self.i += 1
      }
    } else {
      break
    }
  }
}

///|
fn Reader::read_value(
  self : Reader,
  depth : Int32,
) -> EdnValue raise @moonjson.Refused {
  if depth > self.depth_limit {
    raise @moonjson.TooDeep(self.spot(self.i))
  }
  self.skip_ws()
  let c = self.here()
  if c < 0 {
    raise @moonjson.Truncated(self.spot(self.i))
  }
  match c {
    0x22 => String(self.read_string())
    0x5C => Char(self.read_char())
    0x3A => self.read_keyword()
    0x28 => List(self.read_seq(0x29, depth + 1))
    0x5B => Vector(self.read_seq(0x5D, depth + 1))
    0x7B => self.read_map(depth + 1)
    0x23 => self.read_dispatch(depth)
    _ => {
      if is_digit(c) ||
        ((c == 0x2D || c == 0x2B) && is_digit(self.peek(self.i + 1))) {
        return self.read_number()
      }
      self.read_symbol_or_lit()
    }
  }
}

///|
fn Reader::read_dispatch(
  self : Reader,
  depth : Int32,
) -> EdnValue raise @moonjson.Refused {
  let start = self.i
  self.i += 1
  let c = self.here()
  if c == 0x5F {
    // `#_` structural discard macro (supports nested discards!)
    self.i += 1
    let _ = self.read_value(depth + 1)
    return self.read_value(depth)
  }
  if c == 0x7B {
    self.i += 1
    return Set(self.read_seq_body(0x7D, depth + 1))
  }
  let tag = self.read_token()
  if tag.length() == 0 {
    raise @moonjson.Unexpected(self.spot(start), '#')
  }
  let inner = self.read_value(depth + 1)
  Tag(tag, inner)
}

///|
fn Reader::read_seq(
  self : Reader,
  close : Int32,
  depth : Int32,
) -> Array[EdnValue] raise @moonjson.Refused {
  self.i += 1
  self.read_seq_body(close, depth)
}

///|
fn Reader::read_seq_body(
  self : Reader,
  close : Int32,
  depth : Int32,
) -> Array[EdnValue] raise @moonjson.Refused {
  let out : Array[EdnValue] = []
  while true {
    self.skip_ws()
    if self.here() < 0 {
      raise @moonjson.Truncated(self.spot(self.i))
    }
    if self.here() == close {
      self.i += 1
      return out
    }
    if self.here() == 0x23 && self.peek(self.i + 1) == 0x5F {
      self.i += 2
      let _ = self.read_value(depth + 1)
      continue
    }
    out.push(self.read_value(depth))
  }
  out
}

///|
fn Reader::read_map(
  self : Reader,
  depth : Int32,
) -> EdnValue raise @moonjson.Refused {
  let start = self.i
  self.i += 1
  let items = self.read_seq_body(0x7D, depth)
  if items.length() % 2 != 0 {
    raise @moonjson.Bad(
      at=start,
      why="EDN map literal has an odd number of forms",
    )
  }
  let out : Array[(EdnValue, EdnValue)] = []
  let mut k = 0
  while k < items.length() {
    out.push((items[k], items[k + 1]))
    k += 2
  }
  Map(out)
}

///|
fn Reader::read_string(self : Reader) -> String raise @moonjson.Refused {
  let open = self.i
  self.i += 1
  let out = StringBuilder()
  while self.here() >= 0 {
    let c = self.here()
    self.i += 1
    if c == 0x22 {
      return out.to_string()
    }
    if c == 0x5C {
      let e = self.here()
      if e < 0 {
        raise @moonjson.Truncated(self.spot(open))
      }
      self.i += 1
      match e {
        0x22 => out.write_char('"')
        0x5C => out.write_char('\\')
        0x6E => out.write_char('\n')
        0x72 => out.write_char('\r')
        0x74 => out.write_char('\t')
        _ => raise @moonjson.BadEscape(self.spot(self.i - 1))
      }
    } else {
      out.write_char(c.unsafe_to_char())
    }
  }
  raise @moonjson.Truncated(self.spot(open))
}

///|
fn Reader::read_char(self : Reader) -> Char raise @moonjson.Refused {
  let start = self.i
  self.i += 1
  let tok = self.read_token()
  if tok == "newline" {
    '\n'
  } else if tok == "return" {
    '\r'
  } else if tok == "space" {
    ' '
  } else if tok == "tab" {
    '\t'
  } else if tok.length() == 1 {
    tok.at(0).to_int().unsafe_to_char()
  } else if tok.length() == 5 && tok.at(0).to_int() == 0x75 {
    let mut v = 0
    for k in 1..<5 {
      let d = nibble(tok.at(k).to_int())
      if d < 0 {
        raise @moonjson.BadEscape(self.spot(start))
      }
      v = (v << 4) | d
    }
    v.unsafe_to_char()
  } else {
    raise @moonjson.BadEscape(self.spot(start))
  }
}

///|
fn Reader::read_keyword(self : Reader) -> EdnValue raise @moonjson.Refused {
  let start = self.i
  self.i += 1
  let tok = self.read_token()
  if tok.length() == 0 {
    raise @moonjson.Unexpected(self.spot(start), ':')
  }
  let (ns, name) = split_ns(tok)
  Keyword(ns, name)
}

///|
fn Reader::read_symbol_or_lit(
  self : Reader,
) -> EdnValue raise @moonjson.Refused {
  let start = self.i
  let tok = self.read_token()
  if tok.length() == 0 {
    raise @moonjson.Unexpected(self.spot(start), self.here().unsafe_to_char())
  }
  if tok == "nil" {
    Nil
  } else if tok == "true" {
    Bool(true)
  } else if tok == "false" {
    Bool(false)
  } else {
    let (ns, name) = split_ns(tok)
    Symbol(ns, name)
  }
}

///|
fn Reader::read_number(self : Reader) -> EdnValue raise @moonjson.Refused {
  let start = self.i
  let tok = self.read_token()
  if tok.length() == 0 {
    raise @moonjson.BadNumber(self.spot(start))
  }
  let last = tok.at(tok.length() - 1).to_int()
  if last == 0x4E {
    return BigInt(tok[0:tok.length() - 1].to_owned())
  }
  if last == 0x4D {
    return Decimal(tok[0:tok.length() - 1].to_owned())
  }
  match parse_i64_exact(tok) {
    Some(i) => Int(i)
    None => {
      let d = @string.parse_double(tok[:]) catch {
        _ => raise @moonjson.BadNumber(self.spot(start))
      }
      Float(d)
    }
  }
}

///|
fn Reader::read_token(self : Reader) -> String {
  let start = self.i
  while self.here() >= 0 && !is_delim(self.here()) {
    self.i += 1
  }
  self.src[start:self.i].to_owned()
}

///|
fn split_ns(tok : String) -> (String?, String) {
  for i in 0..<tok.length() {
    if tok.at(i).to_int() == 0x2F && tok.length() > 1 {
      return (Some(tok[0:i].to_owned()), tok[i + 1:].to_owned())
    }
  }
  (None, tok)
}

///|
fn is_delim(c : Int32) -> Bool {
  c == 0x20 ||
  c == 0x09 ||
  c == 0x0A ||
  c == 0x0D ||
  c == 0x2C ||
  c == 0x3B ||
  c == 0x28 ||
  c == 0x29 ||
  c == 0x5B ||
  c == 0x5D ||
  c == 0x7B ||
  c == 0x7D ||
  c == 0x22
}

///|
fn is_digit(c : Int32) -> Bool {
  c >= 0x30 && c <= 0x39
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
