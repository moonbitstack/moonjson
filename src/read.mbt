// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Read one document in the given dialect.
///
/// The whole input must be one value: anything after it, other than whitespace
/// and — where the dialect allows them — comments, is [`Trailing`], not silently
/// ignored.
pub fn loads(
  input : StringView,
  flavor~ : Flavor = strict,
) -> Json raise Refused {
  if flavor.max_bytes > 0 && input.length() > flavor.max_bytes {
    raise Exceeded(
      { at: 0, line: 1, column: 1, },
      "input size exceeds max_bytes",
    )
  }
  let r = { src: input, flavor, i: 0, keys: 0, }
  r.space()
  let value = r.value(0)
  r.space()
  if r.i < r.src.length() {
    raise Trailing(r.spot(r.i))
  }
  value
}

///|
/// Read one document from bytes, which is how one arrives over a wire.
/// A leading byte-order mark is skipped by default.
pub fn load(
  input : BytesView,
  flavor~ : Flavor = strict,
  bom~ : Bool = true,
) -> Json raise Refused {
  if flavor.max_bytes > 0 && input.length() > flavor.max_bytes {
    raise Exceeded(
      { at: 0, line: 1, column: 1, },
      "input size exceeds max_bytes",
    )
  }
  let text = @utf8.decode(input, ignore_bom=bom) catch {
    _ => raise BadUtf8({ at: 0, line: 1, column: 1, })
  }
  loads(text[:], flavor~)
}

///|
fn Reader::value(self : Reader, depth : Int32) -> Json raise Refused {
  if depth > self.flavor.depth {
    raise TooDeep(self.spot(self.i))
  }
  match self.here() {
    0x7B => self.object(depth)
    0x5B => self.array(depth)
    0x22 => Json::string(self.text())
    0x27 =>
      if self.flavor.single_quotes {
        Json::string(self.text())
      } else {
        raise self.fail()
      }
    0x74 => {
      self.word("true")
      Json::boolean(true)
    }
    0x66 => {
      self.word("false")
      Json::boolean(false)
    }
    0x6E => {
      self.word("null")
      Json::null()
    }
    _ => self.number()
  }
}

///|
fn Reader::object(self : Reader, depth : Int32) -> Json raise Refused {
  let out : Map[String, Json] = Map([])
  self.i += 1
  self.space()
  if self.here() == 0x7D {
    self.i += 1
    return Json::object(out)
  }
  let mut open = true
  while open {
    self.space()
    let key = if self.here() == 0x22 ||
      (self.flavor.single_quotes && self.here() == 0x27) {
      self.text()
    } else if self.flavor.unquoted_keys {
      self.name()
    } else {
      raise self.fail()
    }
    if self.flavor.max_keys > 0 {
      self.keys += 1
      if self.keys > self.flavor.max_keys {
        raise Exceeded(self.spot(self.i), "object key count exceeds max_keys")
      }
    }
    self.space()
    if self.here() != 0x3A {
      raise self.fail()
    }
    self.i += 1
    self.space()
    let value = self.value(depth + 1)
    match (out.get(key), self.flavor.duplicates) {
      (Some(_), First) => ()
      (Some(_), Reject) => raise Repeated(self.spot(self.i), key)
      _ => out[key] = value
    }
    self.space()
    match self.here() {
      0x2C => {
        self.i += 1
        self.space()
        if self.here() == 0x7D {
          if !self.flavor.trailing_commas {
            raise self.fail()
          }
          self.i += 1
          open = false
        }
      }
      0x7D => {
        self.i += 1
        open = false
      }
      _ => raise self.fail()
    }
  }
  Json::object(out)
}

///|
fn Reader::array(self : Reader, depth : Int32) -> Json raise Refused {
  let out : Array[Json] = []
  self.i += 1
  self.space()
  if self.here() == 0x5D {
    self.i += 1
    return Json::array(out)
  }
  let mut open = true
  while open {
    self.space()
    out.push(self.value(depth + 1))
    self.space()
    match self.here() {
      0x2C => {
        self.i += 1
        self.space()
        if self.here() == 0x5D {
          if !self.flavor.trailing_commas {
            raise self.fail()
          }
          self.i += 1
          open = false
        }
      }
      0x5D => {
        self.i += 1
        open = false
      }
      _ => raise self.fail()
    }
  }
  Json::array(out)
}
