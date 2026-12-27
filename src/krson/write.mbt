// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Write a `Json` tree as a KRSON schemaless document.
pub fn dump(
  value : Json,
  policy~ : Policy = policy,
) -> Bytes raise @moonjson.Refused {
  let table : Array[String] = []
  let mut seen : Map[String, Int32] = Map([])
  collect(value, table, seen)
  if policy.deterministic {
    table.sort()
    let rebuilt : Map[String, Int32] = Map([])
    for i, s in table {
      rebuilt[s] = i
    }
    seen = rebuilt
  }
  let buf = Buffer()
  buf.write_byte(0x4B) // 'K'
  buf.write_byte(0x52) // 'R'
  buf.write_byte(1) // version
  buf.write_byte(0) // flags
  write_uint32_le(buf, 0) // schema id 0 == schemaless
  write_varint(buf, table.length().to_uint64())
  for s in table {
    let bytes = @utf8.encode(s[:])
    write_varint(buf, bytes.length().to_uint64())
    buf.write_bytesview(bytes[:])
  }
  write_value(buf, value, seen, policy)
  buf.to_bytes()
}

///|
fn collect(
  value : Json,
  table : Array[String],
  seen : Map[String, Int32],
) -> Unit {
  match value {
    String(s) => intern(s, table, seen)
    Array(items) =>
      for it in items {
        collect(it, table, seen)
      }
    Object(members) =>
      for k, v in members {
        intern(k, table, seen)
        collect(v, table, seen)
      }
    _ => ()
  }
}

///|
fn intern(s : String, table : Array[String], seen : Map[String, Int32]) -> Unit {
  match seen.get(s) {
    Some(_) => ()
    None => {
      seen[s] = table.length()
      table.push(s)
    }
  }
}

///|
fn write_varint(buf : Buffer, v : UInt64) -> Unit {
  let mut v = v
  while true {
    let b = (v & 0x7F).to_byte()
    v = v >> 7
    if v == 0UL {
      buf.write_byte(b)
      break
    } else {
      buf.write_byte((b.to_uint() | 0x80).to_byte())
    }
  }
}

///|
fn write_uint32_le(buf : Buffer, v : UInt32) -> Unit {
  buf.write_byte((v & 0xFF).to_byte())
  buf.write_byte(((v >> 8) & 0xFF).to_byte())
  buf.write_byte(((v >> 16) & 0xFF).to_byte())
  buf.write_byte(((v >> 24) & 0xFF).to_byte())
}

///|
fn write_float(buf : Buffer, n : Double) -> Unit {
  let bits = n.reinterpret_as_uint64()
  buf.write_byte((bits >> 56).to_byte())
  buf.write_byte((bits >> 48).to_byte())
  buf.write_byte((bits >> 40).to_byte())
  buf.write_byte((bits >> 32).to_byte())
  buf.write_byte((bits >> 24).to_byte())
  buf.write_byte((bits >> 16).to_byte())
  buf.write_byte((bits >> 8).to_byte())
  buf.write_byte(bits.to_byte())
}

///|
fn is_integer_text(text : String) -> Bool {
  if text.length() == 0 {
    return false
  }
  for i in 0..<text.length() {
    let c = text.at(i).to_int()
    if i == 0 && c == 0x2D && text.length() > 1 {
      continue
    }
    if c < 0x30 || c > 0x39 {
      return false
    }
  }
  true
}

///|
fn parse_i64(text : String) -> Int64? {
  if text.length() == 0 {
    return None
  }
  let neg = text.at(0).to_int() == 0x2D
  let start = if neg { 1 } else { 0 }
  if start >= text.length() {
    return None
  }
  let mut v = 0L
  for i in start..<text.length() {
    let c = text.at(i).to_int()
    if c < 0x30 || c > 0x39 {
      return None
    }
    let d = (c - 0x30).to_int64()
    if v > (9223372036854775807L - d) / 10L {
      return None
    }
    v = v * 10L + d
  }
  Some(if neg { -v } else { v })
}

///|
fn write_value(
  buf : Buffer,
  value : Json,
  table : Map[String, Int32],
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  match value {
    Null => buf.write_byte(0x00)
    True => {
      buf.write_byte(0x01)
      buf.write_byte(1)
    }
    False => {
      buf.write_byte(0x01)
      buf.write_byte(0)
    }
    Number(n, repr~) => write_number(buf, n, repr)
    String(s) =>
      match table.get(s) {
        Some(idx) => {
          buf.write_byte(0x04)
          write_varint(buf, idx.to_uint64())
        }
        None =>
          raise @moonjson.Unwritable(why="a string missing from the table")
      }
    Array(items) => {
      buf.write_byte(0x05)
      write_varint(buf, items.length().to_uint64())
      for it in items {
        write_value(buf, it, table, policy)
      }
    }
    Object(members) => {
      buf.write_byte(0x06)
      write_varint(buf, members.length().to_uint64())
      let names : Array[String] = []
      for k, _ in members {
        names.push(k)
      }
      if policy.deterministic {
        names.sort()
      }
      for k in names {
        match table.get(k) {
          Some(idx) => write_varint(buf, idx.to_uint64())
          None => raise @moonjson.Unwritable(why="a key missing from the table")
        }
        write_value(buf, members.get(k).unwrap(), table, policy)
      }
    }
  }
}

///|
fn write_number(buf : Buffer, n : Double, repr : String?) -> Unit {
  match repr {
    Some(text) => {
      if is_integer_text(text) {
        match parse_i64(text) {
          Some(i) => {
            buf.write_byte(0x02)
            write_varint(buf, zigzag(i))
            return
          }
          None => ()
        }
      }
      buf.write_byte(0x03)
      write_float(buf, n)
    }
    None =>
      if !(n.is_nan() || n.is_inf()) &&
        n == @double.trunc(n) &&
        n >= -9223372036854775808.0 &&
        n < 9223372036854775808.0 {
        buf.write_byte(0x02)
        write_varint(buf, zigzag(n.to_int64()))
      } else {
        buf.write_byte(0x03)
        write_float(buf, n)
      }
  }
}
