// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Read a PostgreSQL `jsonb` payload into a `@json.Json` tree.
pub fn load(
  input : BytesView,
  policy~ : Policy = policy,
) -> Json raise @moonjson.Refused {
  if policy.max_bytes > 0 && input.length() > policy.max_bytes {
    raise @moonjson.Bad(at=0, why="jsonb input exceeds max_bytes")
  }
  let r : Reader = { src: input, policy, i: 0, }
  let value = r.node(0)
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
fn Reader::uint32(self : Reader) -> Int32 raise @moonjson.Refused {
  let mut v : Int32 = 0
  for _ in 0..<4 {
    v = (v << 8) | self.byte()
  }
  v
}

///|
fn Reader::node(self : Reader, depth : Int32) -> Json raise @moonjson.Refused {
  if depth > self.policy.depth {
    raise @moonjson.Bad(
      at=self.i,
      why="nested deeper than \{self.policy.depth}",
    )
  }
  let header = self.uint32()
  let type_ = header & 3
  let total = header >> 2
  let end = self.i + total - 4
  match type_ {
    0 => self.scalar_node(end)
    1 => self.object_node(depth, end)
    2 => self.array_node(depth, end)
    _ =>
      raise @moonjson.Bad(
        at=self.i - 4,
        why="a jsonb node type this reader does not know",
      )
  }
}

///|
fn Reader::scalar_node(
  self : Reader,
  end : Int32,
) -> Json raise @moonjson.Refused {
  let tag = self.byte()
  let value = match tag {
    0x06 => Json::null()
    0x01 => Json::boolean(true)
    0x02 => Json::boolean(false)
    0x04 => Json::number(decode_numeric(self))
    0x05 => {
      let n = self.uint32()
      let bytes = self.take(n)
      let decoded = @utf8.decode(bytes) catch {
        _ =>
          raise @moonjson.Bad(at=self.i, why="a text string that is not UTF-8")
      }
      Json::string(decoded)
    }
    0x07 => {
      let n = self.uint32()
      let bytes = self.take(n)
      Json::object({ "$bytes": @base16.encode(bytes[:]) })
    }
    _ =>
      raise @moonjson.Bad(
        at=self.i - 1,
        why="a jsonb scalar tag this reader does not know",
      )
  }
  if self.i != end {
    raise @moonjson.Bad(at=self.i, why="a scalar whose length does not match")
  }
  value
}

///|
fn Reader::array_node(
  self : Reader,
  depth : Int32,
  end : Int32,
) -> Json raise @moonjson.Refused {
  let nentries = self.uint32()
  let count = nentries >> 1
  if count < 0 || (self.policy.max_items > 0 && count > self.policy.max_items) {
    raise @moonjson.Bad(at=self.i, why="jsonb array exceeds max_items")
  }
  let jentries : Array[Int32] = []
  for _ in 0..<count {
    jentries.push(self.uint32())
  }
  let items : Array[Json] = []
  for k in 0..<count {
    let entry = jentries[k]
    if entry < 0 {
      items.push(Json::null())
    } else {
      let probe = self.i + entry
      items.push(self.node(depth + 1))
      if self.i != probe {
        raise @moonjson.Bad(
          at=self.i,
          why="an element shorter than its entry says",
        )
      }
    }
  }
  if self.i != end {
    raise @moonjson.Bad(at=self.i, why="an array shorter than its length says")
  }
  Json::array(items)
}

///|
fn Reader::object_node(
  self : Reader,
  depth : Int32,
  end : Int32,
) -> Json raise @moonjson.Refused {
  let nentries = self.uint32()
  let count = nentries >> 1
  if count < 0 || (self.policy.max_items > 0 && count > self.policy.max_items) {
    raise @moonjson.Bad(at=self.i, why="jsonb object exceeds max_items")
  }
  let jentries : Array[Int32] = []
  for _ in 0..<(count * 2) {
    jentries.push(self.uint32())
  }
  let out : Map[String, Json] = Map([])
  for k in 0..<count {
    let key_entry = jentries[k * 2]
    let val_entry = jentries[k * 2 + 1]
    let key_end = self.i + key_entry
    let key = self.node(depth + 1)
    if self.i != key_end {
      raise @moonjson.Bad(
        at=self.i,
        why="a member name shorter than its entry says",
      )
    }
    let name = match key {
      String(s) => s
      _ => raise @moonjson.Bad(at=self.i, why="a member name that is not text")
    }
    if val_entry < 0 {
      out[name] = Json::null()
    } else {
      let val_end = self.i + val_entry
      out[name] = self.node(depth + 1)
      if self.i != val_end {
        raise @moonjson.Bad(
          at=self.i,
          why="a member value shorter than its entry says",
        )
      }
    }
  }
  if self.i != end {
    raise @moonjson.Bad(at=self.i, why="an object shorter than its length says")
  }
  Json::object(out)
}
