// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Write a tree as PostgreSQL jsonb.
pub fn dump(
  value : Json,
  policy~ : Policy = policy,
) -> Bytes raise @moonjson.Refused {
  let buf = Buffer()
  write(buf, value, policy)
  buf.to_bytes()
}

///|
fn write(
  buf : Buffer,
  value : Json,
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  match value {
    Null => scalar(buf, single(0x06))
    True => scalar(buf, single(0x01))
    False => scalar(buf, single(0x02))
    Number(n, repr~) => {
      let body = Buffer()
      body.write_byte(0x04)
      encode_numeric(body, n, repr)
      scalar(buf, body)
    }
    String(s) => {
      let bytes = @utf8.encode(s[:])
      let body = Buffer()
      body.write_byte(0x05)
      body.write_uint_be(bytes.length().reinterpret_as_uint())
      body.write_bytesview(bytes[:])
      scalar(buf, body)
    }
    Array(items) => array(buf, items, policy)
    Object(members) => object(buf, members, policy)
  }
}

///|
fn single(b : Int32) -> Buffer {
  let body = Buffer()
  body.write_byte(b.to_byte())
  body
}

///|
fn scalar(buf : Buffer, body : Buffer) -> Unit {
  let total : Int32 = 4 + body.length()
  let header : Int32 = (total << 2) | 0
  buf.write_uint_be(header.reinterpret_as_uint())
  buf.write_bytesview(body.to_bytes()[:])
}

///|
fn array(
  buf : Buffer,
  items : Array[Json],
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  let parts : Array[Bytes] = []
  let jentries : Array[UInt32] = []
  let mut has_null = false
  let mut data_len : Int32 = 0
  for item in items {
    match item {
      Null => {
        has_null = true
        jentries.push(0x8000_0000U)
      }
      _ => {
        let child = Buffer()
        write(child, item, policy)
        let bytes = child.to_bytes()
        jentries.push(bytes.length().reinterpret_as_uint())
        parts.push(bytes)
        data_len = data_len + bytes.length()
      }
    }
  }
  let count : Int32 = items.length()
  let total : Int32 = 4 + 4 + 4 * count + data_len
  let header : Int32 = (total << 2) | 2
  buf.write_uint_be(header.reinterpret_as_uint())
  let nentries : Int32 = (count << 1) | (if has_null { 1 } else { 0 })
  buf.write_uint_be(nentries.reinterpret_as_uint())
  for entry in jentries {
    buf.write_uint_be(entry)
  }
  for part in parts {
    buf.write_bytesview(part[:])
  }
}

///|
fn object(
  buf : Buffer,
  members : Map[String, Json],
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  if members.length() == 1 {
    match members.get("$bytes") {
      Some(String(hex)) => {
        let bytes = @base16.decode(hex[:]) catch {
          _ => raise @moonjson.Unwritable(why="\"$bytes\" wants lowercase hex")
        }
        let body = Buffer()
        body.write_byte(0x07)
        body.write_uint_be(bytes.length().reinterpret_as_uint())
        body.write_bytesview(bytes[:])
        scalar(buf, body)
        return
      }
      _ => ()
    }
  }
  let names : Array[String] = []
  for name, _ in members {
    names.push(name)
  }
  names.sort_by(compare_keys)
  let parts : Array[Bytes] = []
  let jentries : Array[UInt32] = []
  let mut has_null = false
  let mut data_len : Int32 = 0
  for name in names {
    let key_body = Buffer()
    write(key_body, Json::string(name), policy)
    let key_bytes = key_body.to_bytes()
    jentries.push(key_bytes.length().reinterpret_as_uint())
    parts.push(key_bytes)
    data_len = data_len + key_bytes.length()
    let value = members.get(name).unwrap()
    match value {
      Null => {
        has_null = true
        jentries.push(0x8000_0000U)
      }
      _ => {
        let val_body = Buffer()
        write(val_body, value, policy)
        let val_bytes = val_body.to_bytes()
        jentries.push(val_bytes.length().reinterpret_as_uint())
        parts.push(val_bytes)
        data_len = data_len + val_bytes.length()
      }
    }
  }
  let count : Int32 = names.length()
  let total : Int32 = 4 + 4 + 4 * (count * 2) + data_len
  let header : Int32 = (total << 2) | 1
  buf.write_uint_be(header.reinterpret_as_uint())
  let nentries : Int32 = (count << 1) | (if has_null { 1 } else { 0 })
  buf.write_uint_be(nentries.reinterpret_as_uint())
  for entry in jentries {
    buf.write_uint_be(entry)
  }
  for part in parts {
    buf.write_bytesview(part[:])
  }
}
