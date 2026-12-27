// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct Parser {
  src : StringView
  mut i : Int32
}

///|
fn Parser::here(self : Parser) -> Int32 {
  if self.i < self.src.length() {
    self.src.at(self.i).to_int()
  } else {
    -1
  }
}

///|
fn Parser::peek(self : Parser, k : Int32) -> Int32 {
  let at = self.i + k
  if at < self.src.length() {
    self.src.at(at).to_int()
  } else {
    -1
  }
}

///|
fn Parser::eat(self : Parser, c : Int32) -> Bool {
  if self.here() == c {
    self.i += 1
    true
  } else {
    false
  }
}

///|
fn Parser::fail(self : Parser) -> @moonjson.Refused {
  @moonjson.Syntax(path=self.src.to_owned(), at=self.i)
}

///|
fn Parser::alternation(self : Parser) -> Node raise @moonjson.Refused {
  let branches : Array[Node] = [self.sequence()]
  while self.eat(0x7C) {
    branches.push(self.sequence())
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    Either(branches)
  }
}

///|
fn Parser::sequence(self : Parser) -> Node raise @moonjson.Refused {
  let items : Array[Node] = []
  while self.here() >= 0 && self.here() != 0x7C && self.here() != 0x29 {
    items.push(self.quantified())
  }
  match items.length() {
    0 => Empty
    1 => items[0]
    _ => Then(items)
  }
}

///|
fn Parser::quantified(self : Parser) -> Node raise @moonjson.Refused {
  let atom = self.atom()
  match self.here() {
    0x2A => {
      self.i += 1
      Repeat(atom, 0, 0x7FFF_FFFF)
    }
    0x2B => {
      self.i += 1
      Repeat(atom, 1, 0x7FFF_FFFF)
    }
    0x3F => {
      self.i += 1
      Repeat(atom, 0, 1)
    }
    0x7B => {
      let save = self.i
      self.i += 1
      let least = self.number()
      if least < 0 {
        self.i = save
        return atom
      }
      let mut most = least
      if self.eat(0x2C) {
        if self.here() == 0x7D {
          most = 0x7FFF_FFFF
        } else {
          most = self.number()
          if most < 0 || most < least {
            raise self.fail()
          }
        }
      }
      if !self.eat(0x7D) || least > repeat_limit || most > repeat_limit {
        raise self.fail()
      }
      Repeat(atom, least, most)
    }
    _ => atom
  }
}

///|
fn Parser::number(self : Parser) -> Int32 {
  let start = self.i
  let mut value = 0
  while self.here() >= 0x30 && self.here() <= 0x39 {
    value = value * 10 + (self.here() - 0x30)
    if value > repeat_limit {
      value = repeat_limit + 1
    }
    self.i += 1
  }
  if self.i == start {
    -1
  } else {
    value
  }
}

///|
fn Parser::atom(self : Parser) -> Node raise @moonjson.Refused {
  let c = self.here()
  match c {
    0x28 => {
      self.i += 1
      if self.here() == 0x3F {
        self.i += 1
        if !self.eat(0x3A) {
          raise self.fail()
        }
      }
      let inner = self.alternation()
      if !self.eat(0x29) {
        raise self.fail()
      }
      inner
    }
    0x2E => {
      self.i += 1
      Any
    }
    0x5E => {
      self.i += 1
      Begin
    }
    0x24 => {
      self.i += 1
      End
    }
    0x5B => self.char_class()
    0x5C => self.escape()
    0x2A | 0x2B | 0x3F | 0x7D | 0x7C | 0x29 | -1 => raise self.fail()
    _ => {
      self.i += 1
      Char(c)
    }
  }
}

///|
fn Parser::escape(self : Parser) -> Node raise @moonjson.Refused {
  self.i += 1
  let c = self.here()
  self.i += 1
  match c {
    0x70 | 0x50 => {
      let (negated, mask) = self.category()
      Class(negated, [], mask)
    }
    0x64 => Class(false, [(0x30, 0x39)], 0)
    0x44 => Class(true, [(0x30, 0x39)], 0)
    0x73 =>
      Class(
        false,
        [(0x09, 0x0D), (0x20, 0x20), (0xA0, 0xA0), (0x2028, 0x2029)],
        0,
      )
    0x53 =>
      Class(
        true,
        [(0x09, 0x0D), (0x20, 0x20), (0xA0, 0xA0), (0x2028, 0x2029)],
        0,
      )
    0x77 =>
      Class(false, [(0x30, 0x39), (0x41, 0x5A), (0x5F, 0x5F), (0x61, 0x7A)], 0)
    0x57 =>
      Class(true, [(0x30, 0x39), (0x41, 0x5A), (0x5F, 0x5F), (0x61, 0x7A)], 0)
    _ => {
      let single = match c {
        0x6E => 0x0A
        0x72 => 0x0D
        0x74 => 0x09
        _ => c
      }
      let allowed = single == 0x6E ||
        single == 0x72 ||
        single == 0x74 ||
        (single >= 0x28 && single <= 0x2B) ||
        single == 0x2D ||
        single == 0x2E ||
        single == 0x3F ||
        (single >= 0x5B && single <= 0x5E) ||
        (single >= 0x7B && single <= 0x7D)
      if !allowed {
        raise self.fail()
      }
      Char(single)
    }
  }
}

///|
fn Parser::category(self : Parser) -> (Bool, Int32) raise @moonjson.Refused {
  let negated = self.src.at(self.i - 1).to_int() == 0x50
  if !self.eat(0x7B) {
    raise self.fail()
  }
  let start = self.i
  while (self.here() >= 0x41 && self.here() <= 0x5A) ||
        (self.here() >= 0x61 && self.here() <= 0x7A) {
    self.i += 1
  }
  let name = self.src[start:self.i]
  if !self.eat(0x7D) {
    raise self.fail()
  }
  match category_mask(name) {
    Some(mask) => (negated, mask)
    None => raise self.fail()
  }
}

///|
fn Parser::char_class(self : Parser) -> Node raise @moonjson.Refused {
  self.i += 1
  let negated = self.eat(0x5E)
  let ranges : Array[(Int32, Int32)] = []
  let mut mask = 0
  let mut members = 0
  while self.here() != 0x5D {
    if self.here() < 0 {
      raise self.fail()
    }
    if self.here() == 0x5C && (self.peek(1) == 0x70 || self.peek(1) == 0x50) {
      self.i += 2
      let (complement, named) = self.category()
      mask = mask | (if complement { every ^ named } else { named })
      members += 1
      continue
    }
    let low = self.class_char()
    if self.here() == 0x2D && self.peek(1) != 0x5D {
      self.i += 1
      let high = self.class_char()
      if high < low {
        raise self.fail()
      }
      ranges.push((low, high))
    } else {
      ranges.push((low, low))
    }
    members += 1
  }
  if members == 0 {
    raise self.fail()
  }
  self.i += 1
  Class(negated, ranges, mask)
}

///|
fn Parser::class_char(self : Parser) -> Int32 raise @moonjson.Refused {
  if self.here() == 0x5C {
    self.i += 1
    let c = self.here()
    self.i += 1
    match c {
      0x6E => 0x0A
      0x72 => 0x0D
      0x74 => 0x09
      0x2D | 0x2E | 0x5B | 0x5C | 0x5D | 0x5E => c
      _ => raise self.fail()
    }
  } else {
    let c = self.here()
    if c < 0 {
      raise self.fail()
    }
    self.i += 1
    c
  }
}
