// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A number, keeping the text it was written as when that text is also valid
/// RFC 8259 — so a twenty-digit integer comes back out unchanged instead of
/// through a double.
fn Reader::number(self : Reader) -> Json raise Refused {
  let start = self.i
  let mut signed = false
  let mut plain = true
  if self.here() == 0x2D {
    signed = true
    self.i += 1
  } else if self.here() == 0x2B {
    if !self.flavor.extra_numbers {
      raise self.fail()
    }
    self.i += 1
    plain = false
  }
  if self.flavor.extra_numbers {
    if self.here() == 0x49 {
      self.word("Infinity")
      return Json::number(
        if signed {
          @double.neg_infinity
        } else {
          @double.infinity
        },
      )
    }
    if self.here() == 0x4E {
      self.word("NaN")
      return Json::number(@double.not_a_number)
    }
    if self.here() == 0x30 &&
      (self.peek(self.i + 1) == 0x78 || self.peek(self.i + 1) == 0x58) {
      return self.hex_number(start, signed)
    }
  }
  let int_start = self.i
  while self.here() >= 0x30 && self.here() <= 0x39 {
    self.i += 1
  }
  let digits = self.i - int_start
  if digits == 0 {
    if !(self.flavor.extra_numbers && self.here() == 0x2E) {
      raise self.fail()
    }
    plain = false
  } else if digits > 1 && self.src.at(int_start).to_int() == 0x30 {
    raise BadNumber(self.spot(start))
  }
  let mut fraction = 0
  if self.here() == 0x2E {
    self.i += 1
    let frac = self.i
    while self.here() >= 0x30 && self.here() <= 0x39 {
      self.i += 1
    }
    fraction = self.i - frac
    if fraction == 0 {
      if !self.flavor.extra_numbers {
        raise BadNumber(self.spot(start))
      }
      plain = false
    }
  }
  if digits + fraction == 0 {
    raise BadNumber(self.spot(start))
  }
  if self.here() == 0x65 || self.here() == 0x45 {
    self.i += 1
    if self.here() == 0x2B || self.here() == 0x2D {
      self.i += 1
    }
    let exp = self.i
    while self.here() >= 0x30 && self.here() <= 0x39 {
      self.i += 1
    }
    if self.i == exp {
      raise BadNumber(self.spot(start))
    }
  }
  let text = self.src[start:self.i]
  let value = @string.parse_double(text) catch { _ => out_of_range(text) }
  if plain {
    Json::number(value, repr=text.to_owned())
  } else {
    Json::number(value)
  }
}

///|
/// A number the grammar admits but a double cannot hold.
fn out_of_range(text : StringView) -> Double {
  let negative = text.at(0).to_int() == 0x2D
  let mut huge = true
  for i in 0..<text.length() {
    let c = text.at(i).to_int()
    if c == 0x65 || c == 0x45 {
      huge = text.at(i + 1).to_int() != 0x2D
      break
    }
    if c == 0x2E {
      huge = !(i == (if negative { 2 } else { 1 }) &&
        text.at(i - 1).to_int() == 0x30)
      break
    }
  }
  if !huge {
    if negative {
      -0.0
    } else {
      0.0
    }
  } else if negative {
    @double.neg_infinity
  } else {
    @double.infinity
  }
}

///|
/// `0xFF` (JSON5 §4). It carries no `repr` so it is not written back as hex.
fn Reader::hex_number(
  self : Reader,
  start : Int32,
  signed : Bool,
) -> Json raise Refused {
  self.i += 2
  let from = self.i
  let mut value = 0.0
  while nibble(self.here()) >= 0 {
    value = value * 16.0 + nibble(self.here()).to_double()
    self.i += 1
  }
  if self.i == from {
    raise BadNumber(self.spot(start))
  }
  Json::number(if signed { -value } else { value })
}
