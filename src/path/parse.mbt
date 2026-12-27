// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Compile a RFC 9535 JSONPath query.
pub fn compile(query : StringView) -> Path raise @moonjson.Refused {
  let p : QParser = { src: query, i: 0, }
  if !p.eat(0x24) {
    raise p.fail()
  }
  let segments = p.segments(false)
  if p.i < query.length() {
    raise p.fail()
  }
  Path::new(segments~)
}

///|
fn QParser::segments(
  self : QParser,
  stop : Bool,
) -> Array[Segment] raise @moonjson.Refused {
  let out : Array[Segment] = []
  while true {
    if self.i >= self.src.length() {
      return out
    }
    let save = self.i
    self.space()
    let c = self.here()
    if c == 0x5B {
      self.i += 1
      out.push(Child(self.selection()))
    } else if c == 0x2E {
      self.i += 1
      if self.eat(0x2E) {
        out.push(Descendant(self.descendant_selection()))
      } else if self.eat(0x2A) {
        out.push(Child([Wildcard]))
      } else {
        out.push(Child([Name(self.shorthand())]))
      }
    } else if stop {
      self.i = save
      return out
    } else {
      raise self.fail()
    }
  } nobreak {
    out
  }
}

///|
fn QParser::descendant_selection(
  self : QParser,
) -> Array[Selector] raise @moonjson.Refused {
  if self.eat(0x5B) {
    self.selection()
  } else if self.eat(0x2A) {
    [Wildcard]
  } else {
    [Name(self.shorthand())]
  }
}

///|
fn QParser::selection(
  self : QParser,
) -> Array[Selector] raise @moonjson.Refused {
  let out : Array[Selector] = []
  while true {
    self.space()
    out.push(self.selector())
    self.space()
    if self.eat(0x2C) {
      continue
    }
    if self.eat(0x5D) {
      return out
    }
    raise self.fail()
  } nobreak {
    out
  }
}

///|
fn QParser::selector(self : QParser) -> Selector raise @moonjson.Refused {
  match self.here() {
    0x22 | 0x27 => Name(self.string())
    0x2A => {
      self.i += 1
      Wildcard
    }
    0x3F => {
      self.i += 1
      self.space()
      Filter(self.or_expr())
    }
    0x3A => self.slice(None)
    _ =>
      if self.here() == 0x2D || (self.here() >= 0x30 && self.here() <= 0x39) {
        let value = self.integer()
        self.space()
        if self.here() == 0x3A {
          self.slice(Some(value))
        } else {
          Index(value)
        }
      } else {
        raise self.fail()
      }
  }
}

///|
fn QParser::slice(
  self : QParser,
  from : Int64?,
) -> Selector raise @moonjson.Refused {
  if !self.eat(0x3A) {
    raise self.fail()
  }
  self.space()
  let to = if self.starts_int() { Some(self.integer()) } else { None }
  self.space()
  let by = if self.eat(0x3A) {
    self.space()
    if self.starts_int() {
      Some(self.integer())
    } else {
      None
    }
  } else {
    None
  }
  Slice(start=from, end=to, step=by)
}

///|
fn QParser::or_expr(self : QParser) -> Test raise @moonjson.Refused {
  let mut check = self.and_expr()
  while true {
    self.space()
    if self.here() == 0x7C && self.peek(1) == 0x7C {
      self.i += 2
      check = Or(check, self.and_expr())
    } else {
      return check
    }
  } nobreak {
    check
  }
}

///|
fn QParser::and_expr(self : QParser) -> Test raise @moonjson.Refused {
  let mut check = self.basic()
  while true {
    self.space()
    if self.here() == 0x26 && self.peek(1) == 0x26 {
      self.i += 2
      check = And(check, self.basic())
    } else {
      return check
    }
  } nobreak {
    check
  }
}

///|
fn QParser::paren(self : QParser) -> Test raise @moonjson.Refused {
  self.i += 1
  let inner = self.or_expr()
  self.space()
  if !self.eat(0x29) {
    raise self.fail()
  }
  inner
}

///|
fn QParser::basic(self : QParser) -> Test raise @moonjson.Refused {
  self.space()
  if self.here() == 0x21 {
    self.i += 1
    self.space()
    if self.here() == 0x28 {
      return Not(self.paren())
    }
    match as_test(self.operand()) {
      Some(check) => return Not(check)
      None => raise self.fail()
    }
  }
  if self.here() == 0x28 {
    return self.paren()
  }
  let left = self.operand()
  self.space()
  match self.comparison() {
    Some(op) => {
      let a = match as_value(left) {
        Some(operand) => operand
        None => raise self.fail()
      }
      self.space()
      let right = self.operand()
      let b = match as_value(right) {
        Some(operand) => operand
        None => raise self.fail()
      }
      Compare(a, op, b)
    }
    None =>
      match as_test(left) {
        Some(check) => check
        None => raise self.fail()
      }
  }
}

///|
fn QParser::comparison(self : QParser) -> Op? {
  match self.here() {
    0x3D =>
      if self.peek(1) == 0x3D {
        self.i += 2
        Some(Eq)
      } else {
        None
      }
    0x21 =>
      if self.peek(1) == 0x3D {
        self.i += 2
        Some(Ne)
      } else {
        None
      }
    0x3C =>
      if self.peek(1) == 0x3D {
        self.i += 2
        Some(Le)
      } else {
        self.i += 1
        Some(Lt)
      }
    0x3E =>
      if self.peek(1) == 0x3D {
        self.i += 2
        Some(Ge)
      } else {
        self.i += 1
        Some(Gt)
      }
    _ => None
  }
}

///|
fn QParser::operand(self : QParser) -> Item raise @moonjson.Refused {
  match self.here() {
    0x22 | 0x27 =>
      {
        kind: Value,
        operand: Const(Json::string(self.string())),
        singular: false,
      }
    0x2D
    | 0x30
    | 0x31
    | 0x32
    | 0x33
    | 0x34
    | 0x35
    | 0x36
    | 0x37
    | 0x38
    | 0x39 =>
      {
        kind: Value,
        operand: Const(Json::number(self.number())),
        singular: false,
      }
    0x40 | 0x24 => {
      let root = self.here() == 0x24
      self.i += 1
      let segments = self.segments(true)
      {
        kind: Nodelist,
        operand: Nodes(root~, segments~),
        singular: singular(segments),
      }
    }
    _ =>
      if self.ahead("true") {
        self.i += 4
        { kind: Value, operand: Const(Json::boolean(true)), singular: false, }
      } else if self.ahead("false") {
        self.i += 5
        { kind: Value, operand: Const(Json::boolean(false)), singular: false, }
      } else if self.ahead("null") {
        self.i += 4
        { kind: Value, operand: Const(Json::null()), singular: false, }
      } else {
        let name = self.shorthand()
        if !self.eat(0x28) {
          raise self.fail()
        }
        self.call(name)
      }
  }
}

///|
fn QParser::call(self : QParser, name : String) -> Item raise @moonjson.Refused {
  let wants : Array[Kind] = match name {
    "length" => [Value]
    "count" | "value" => [Nodelist]
    "match" | "search" => [Value, Value]
    _ => raise self.fail()
  }
  let answer = if name == "match" || name == "search" { Logical } else { Value }
  let args : Array[Operand] = []
  self.space()
  if !self.eat(0x29) {
    while true {
      self.space()
      let item = self.operand()
      if args.length() >= wants.length() {
        raise self.fail()
      }
      let operand = match wants[args.length()] {
        Value =>
          match as_value(item) {
            Some(operand) => operand
            None => raise self.fail()
          }
        Nodelist =>
          match item.kind {
            Nodelist => item.operand
            _ => raise self.fail()
          }
        Logical => raise self.fail()
      }
      args.push(operand)
      self.space()
      if self.eat(0x2C) {
        continue
      }
      if self.eat(0x29) {
        break
      }
      raise self.fail()
    }
  }
  if args.length() != wants.length() {
    raise self.fail()
  }
  { kind: answer, operand: Call(name~, args~), singular: false, }
}

///|
fn as_value(item : Item) -> Operand? {
  match item.kind {
    Value => Some(item.operand)
    Nodelist => if item.singular { Some(item.operand) } else { None }
    Logical => None
  }
}

///|
fn as_test(item : Item) -> Test? {
  match item.kind {
    Nodelist | Logical => Some(Exists(item.operand))
    Value => None
  }
}

///|
fn singular(segments : Array[Segment]) -> Bool {
  for segment in segments {
    match segment {
      Descendant(_) => return false
      Child(selectors) =>
        if selectors.length() != 1 {
          return false
        } else {
          match selectors[0] {
            Name(_) | Index(_) => ()
            _ => return false
          }
        }
    }
  }
  true
}
