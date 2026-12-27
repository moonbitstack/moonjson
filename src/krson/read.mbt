// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Read a KRSON schemaless document and turn it into a `Json` tree.
pub fn load(
  input : BytesView,
  policy~ : Policy = policy,
) -> Json raise @moonjson.Refused {
  if policy.max_bytes > 0 && input.length() > policy.max_bytes {
    raise @moonjson.Bad(at=0, why="KRSON input exceeds max_bytes")
  }
  let r : Reader = { src: input, i: 0, items: 0, }
  if r.rem() < 8 {
    raise @moonjson.Short(at=0)
  }
  if r.byte() != 0x4B || r.byte() != 0x52 {
    raise @moonjson.Bad(at=0, why="not a KRSON buffer (missing the 'KR' magic)")
  }
  let version = r.byte()
  if version != 1 {
    raise @moonjson.Bad(at=2, why="unsupported KRSON version")
  }
  let _flags = r.byte()
  r.uint32_le()
  let count_u = r.varint()
  if count_u > r.rem().to_uint64() {
    raise @moonjson.Bad(
      at=r.i,
      why="string table count exceeds remaining bytes",
    )
  }
  let count = count_u.to_int()
  if policy.max_items > 0 && count > policy.max_items {
    raise @moonjson.Bad(at=r.i, why="string table exceeds max_items")
  }
  let table : Array[String] = []
  for _ in 0..<count {
    let len_u = r.varint()
    if len_u > r.rem().to_uint64() {
      raise @moonjson.Short(at=r.src.length())
    }
    let len = len_u.to_int()
    let bytes = r.take(len)
    let s = @utf8.decode(bytes) catch {
      _ =>
        raise @moonjson.Bad(
          at=r.i,
          why="a string-table entry that is not UTF-8",
        )
    }
    table.push(s)
  }
  let value = r.value(0, table, policy)
  if r.i < r.src.length() {
    raise @moonjson.Extra(at=r.i)
  }
  value
}

///|
priv struct Reader {
  src : BytesView
  mut i : Int32
  mut items : Int32
}

///|
fn Reader::rem(self : Reader) -> Int32 {
  self.src.length() - self.i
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
fn Reader::uint32_le(self : Reader) -> Unit raise @moonjson.Refused {
  let _ = self.byte()
  let _ = self.byte()
  let _ = self.byte()
  let _ = self.byte()
}

///|
fn Reader::varint(self : Reader) -> UInt64 raise @moonjson.Refused {
  let mut result = 0UL
  let mut shift = 0
  while shift < 64 {
    let b = self.byte()
    result = result | ((b & 0x7F).to_uint64() << shift)
    if (b & 0x80) == 0 {
      return result
    }
    shift += 7
  }
  raise @moonjson.Bad(at=self.i, why="a varint longer than 64 bits")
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
fn Reader::uint64_be(self : Reader) -> UInt64 raise @moonjson.Refused {
  let mut v = 0UL
  for _ in 0..<8 {
    v = (v << 8) | self.byte().to_uint64()
  }
  v
}

///|
fn Reader::count_item(
  self : Reader,
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  if policy.max_items > 0 {
    self.items += 1
    if self.items > policy.max_items {
      raise @moonjson.Bad(at=self.i, why="item count exceeds max_items")
    }
  }
}

///|
fn Reader::value(
  self : Reader,
  depth : Int32,
  table : Array[String],
  policy : Policy,
) -> Json raise @moonjson.Refused {
  if depth > policy.depth {
    raise @moonjson.Bad(at=self.i, why="nested deeper than \{policy.depth}")
  }
  self.count_item(policy)
  let tag = self.byte()
  match tag {
    0x00 => Json::null()
    0x01 => {
      let b = self.byte()
      if b == 0 {
        Json::boolean(false)
      } else {
        Json::boolean(true)
      }
    }
    0x02 => {
      let i = unzigzag(self.varint())
      Json::number(i.to_double(), repr=i.to_string())
    }
    0x03 => Json::number(self.uint64_be().reinterpret_as_double())
    0x04 => {
      let idx_u = self.varint()
      if idx_u >= table.length().to_uint64() {
        raise @moonjson.Bad(
          at=self.i,
          why="a string index past the end of the table",
        )
      }
      Json::string(table[idx_u.to_int()])
    }
    0x05 => {
      let len_u = self.varint()
      if len_u > r_rem_u(self) {
        raise @moonjson.Bad(
          at=self.i,
          why="array length exceeds remaining bytes",
        )
      }
      let len = len_u.to_int()
      if policy.max_items > 0 && len > policy.max_items {
        raise @moonjson.Bad(at=self.i, why="array length exceeds max_items")
      }
      let items : Array[Json] = []
      for _ in 0..<len {
        items.push(self.value(depth + 1, table, policy))
      }
      Json::array(items)
    }
    0x06 => {
      let len_u = self.varint()
      if len_u > r_rem_u(self) {
        raise @moonjson.Bad(
          at=self.i,
          why="object length exceeds remaining bytes",
        )
      }
      let len = len_u.to_int()
      if policy.max_items > 0 && len > policy.max_items {
        raise @moonjson.Bad(at=self.i, why="object length exceeds max_items")
      }
      let out : Map[String, Json] = Map([])
      for _ in 0..<len {
        let idx_u = self.varint()
        if idx_u >= table.length().to_uint64() {
          raise @moonjson.Bad(
            at=self.i,
            why="a string index past the end of the table",
          )
        }
        let key = table[idx_u.to_int()]
        let val = self.value(depth + 1, table, policy)
        out[key] = val
      }
      Json::object(out)
    }
    _ => raise @moonjson.Bad(at=self.i - 1, why="an unknown KRSON value tag")
  }
}

///|
fn r_rem_u(r : Reader) -> UInt64 {
  r.rem().to_uint64()
}
