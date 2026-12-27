// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Read a SQLite `jsonb` payload into a `@json.Json` tree.
pub fn load(
  input : BytesView,
  policy~ : Policy = policy,
) -> Json raise @moonjson.Refused {
  if policy.max_bytes > 0 && input.length() > policy.max_bytes {
    raise @moonjson.Bad(at=0, why="sqlite jsonb input exceeds max_bytes")
  }
  let r : Reader = { src: input, policy, i: 0, items: 0, }
  let value = r.value(0)
  if r.i < input.length() {
    raise @moonjson.Extra(at=r.i)
  }
  value
}

///|
priv struct Reader {
  src : BytesView
  policy : Policy
  mut i : Int32
  mut items : Int32
}

///|
fn Reader::byte(self : Reader) -> Int32 raise @moonjson.Refused {
  if self.i >= self.src.length() {
    raise @moonjson.Short(at=self.i)
  }
  let b = self.src.at(self.i).to_int()
  self.i += 1
  b
}

///|
fn Reader::take(self : Reader, n : Int32) -> BytesView raise @moonjson.Refused {
  if n < 0 || self.i + n > self.src.length() {
    raise @moonjson.Short(at=self.src.length())
  }
  let view = self.src[self.i:self.i + n]
  self.i += n
  view
}

///|
fn Reader::length(self : Reader, high : Int32) -> Int32 raise @moonjson.Refused {
  if high <= 11 {
    return high
  }
  if high == 0xC {
    return self.byte()
  }
  if high == 0xD {
    return (self.byte() << 8) | self.byte()
  }
  if high == 0xE {
    let mut v = 0
    for _ in 0..<4 {
      v = (v << 8) | self.byte()
    }
    return v
  }
  let mut v = 0L
  for _ in 0..<8 {
    v = (v << 8) | self.byte().to_int64()
  }
  if v > 0x7FFF_FFFFL {
    raise @moonjson.Bad(at=self.i, why="a length past the end of any document")
  }
  v.to_int()
}

///|
fn Reader::value(self : Reader, depth : Int32) -> Json raise @moonjson.Refused {
  if depth > self.policy.depth {
    raise @moonjson.Bad(
      at=self.i,
      why="nested deeper than \{self.policy.depth}",
    )
  }
  if self.policy.max_items > 0 {
    self.items += 1
    if self.items > self.policy.max_items {
      raise @moonjson.Bad(at=self.i, why="sqlite jsonb exceeds max_items")
    }
  }
  let head = self.byte()
  let high = head >> 4
  let low = head & 0x0F
  match low {
    0 => Json::null()
    1 => Json::boolean(true)
    2 => Json::boolean(false)
    3 => self.decimal(high)
    5 => self.decimal(high)
    6 => self.blob(high)
    7 => self.text(high)
    0xB => self.array(high, depth)
    0xC => self.object(high, depth)
    _ =>
      raise @moonjson.Bad(
        at=self.i - 1,
        why="a jsonb type this reader does not know",
      )
  }
}

///|
fn Reader::decimal(self : Reader, high : Int32) -> Json raise @moonjson.Refused {
  let n = self.length(high)
  let bytes = self.take(n)
  let text = @utf8.decode(bytes) catch {
    _ => raise @moonjson.Bad(at=self.i, why="a number that is not UTF-8")
  }
  let d = @string.parse_double(text[:]) catch { _ => 0.0 }
  Json::number(d, repr=text)
}

///|
fn Reader::blob(self : Reader, high : Int32) -> Json raise @moonjson.Refused {
  let n = self.length(high)
  let bytes = self.take(n)
  Json::object({ "$bytes": @base16.encode(bytes[:]) })
}

///|
fn Reader::text(self : Reader, high : Int32) -> Json raise @moonjson.Refused {
  let n = self.length(high)
  let bytes = self.take(n)
  let decoded = @utf8.decode(bytes) catch {
    _ => raise @moonjson.Bad(at=self.i, why="a text string that is not UTF-8")
  }
  Json::string(decoded)
}

///|
fn Reader::array(
  self : Reader,
  high : Int32,
  depth : Int32,
) -> Json raise @moonjson.Refused {
  let n = self.length(high)
  let end = self.i + n
  let items : Array[Json] = []
  while self.i < end {
    items.push(self.value(depth + 1))
  }
  if self.i != end {
    raise @moonjson.Bad(at=self.i, why="an array shorter than its length says")
  }
  Json::array(items)
}

///|
fn Reader::object(
  self : Reader,
  high : Int32,
  depth : Int32,
) -> Json raise @moonjson.Refused {
  let n = self.length(high)
  let end = self.i + n
  let out : Map[String, Json] = Map([])
  while self.i < end {
    let name = self.value(depth + 1)
    match name {
      String(key) => {
        let value = self.value(depth + 1)
        out[key] = value
      }
      _ => raise @moonjson.Bad(at=self.i, why="a member name that is not text")
    }
  }
  if self.i != end {
    raise @moonjson.Bad(at=self.i, why="an object shorter than its length says")
  }
  Json::object(out)
}
