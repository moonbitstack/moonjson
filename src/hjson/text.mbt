// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Parser::read_mlstring(
  self : Parser,
  q : Int32,
) -> String raise @moonjson.Refused {
  self.i += 3
  if self.here() == 0x0A {
    self.i += 1
  } else if self.here() == 0x0D {
    self.i += 1
    if self.here() == 0x0A {
      self.i += 1
    }
  }
  let start = self.i
  let mut closed = false
  while !closed {
    let c = self.here()
    if c < 0 {
      raise self.error("unterminated multiline string")
    } else if c == q && self.peek(self.i + 1) == q && self.peek(self.i + 2) == q {
      closed = true
    } else {
      self.i += 1
    }
  }
  let body = self.src[start:self.i].to_owned()
  self.i += 3
  let lines : Array[String] = []
  let mut j = 0
  let n = body.length()
  while j < n {
    let mut k = j
    while k < n && body[k] != '\n' {
      k += 1
    }
    let mut line = body[j:k].to_owned()
    let ll = line.length()
    if ll > 0 && line[ll - 1] == '\r' {
      line = line[0:ll - 1].to_owned()
    }
    lines.push(line)
    j = k + 1
  }
  let mut common = -1
  for line in lines {
    let mut m = 0
    let ll = line.length()
    while m < ll {
      let c = line[m].to_int()
      if c == 0x20 || c == 0x09 {
        m += 1
      } else {
        break
      }
    }
    if common < 0 || m < common {
      common = m
    }
  }
  if common < 0 {
    common = 0
  }
  let out = StringBuilder()
  let last = lines.length() - 1
  let mut idx = 0
  while idx < lines.length() {
    let mut line = lines[idx]
    if idx > 0 {
      out.write_char(to_char(0x0A))
    }
    line = line[common:line.length()].to_owned()
    if idx == last {
      let mut e = line.length()
      while e > 0 {
        let c = line[e - 1].to_int()
        if c == 0x20 || c == 0x09 {
          e -= 1
        } else {
          break
        }
      }
      line = line[0:e].to_owned()
    }
    out.write_string(line)
    idx += 1
  }
  let result = out.to_string()
  let rl = result.length()
  if rl > 0 && result[rl - 1] == '\n' {
    result[0:rl - 1].to_owned()
  } else {
    result
  }
}

///|
fn Parser::read_quoteless(self : Parser) -> String raise @moonjson.Refused {
  let start = self.i
  while true {
    let c = self.here()
    if c < 0 ||
      c == 0x0A ||
      c == 0x0D ||
      c == 0x2C ||
      c == 0x7D ||
      c == 0x5D ||
      c == 0x23 {
      break
    } else if c == 0x2F &&
      (self.peek(self.i + 1) == 0x2F || self.peek(self.i + 1) == 0x2A) {
      break
    } else {
      self.i += 1
    }
  }
  let mut from = start
  let mut to = self.i
  while from < to &&
        (
          self.src.at(from).to_int() == 0x20 ||
          self.src.at(from).to_int() == 0x09
        ) {
    from += 1
  }
  while to > from &&
        (
          self.src.at(to - 1).to_int() == 0x20 ||
          self.src.at(to - 1).to_int() == 0x09
        ) {
    to -= 1
  }
  if from == to {
    raise self.error("empty value")
  }
  self.src[from:to].to_owned()
}
