// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Write a tree as SQLite jsonb.
pub fn dump(
  value : Json,
  policy~ : Policy = policy,
) -> Bytes raise @moonjson.Refused {
  let buf = Buffer()
  write(buf, value, policy)
  buf.to_bytes()
}

///|
fn head(buf : Buffer, type_ : Int32, length : Int32) -> Unit {
  if length <= 11 {
    buf.write_byte(((length << 4) | type_).to_byte())
  } else if length <= 0xFF {
    buf.write_byte(((0xC << 4) | type_).to_byte())
    buf.write_byte(length.to_byte())
  } else if length <= 0xFFFF {
    buf.write_byte(((0xD << 4) | type_).to_byte())
    buf.write_uint16_be(length.to_uint16())
  } else {
    buf.write_byte(((0xE << 4) | type_).to_byte())
    buf.write_uint_be(length.reinterpret_as_uint())
  }
}

///|
fn write(
  buf : Buffer,
  value : Json,
  policy : Policy,
) -> Unit raise @moonjson.Refused {
  match value {
    Null => buf.write_byte(0x00)
    True => buf.write_byte(0x01)
    False => buf.write_byte(0x02)
    Number(n, repr~) => number(buf, n, repr)
    String(s) => text(buf, s[:])
    Array(items) => {
      let body = Buffer()
      for item in items {
        write(body, item, policy)
      }
      head(buf, 0xB, body.length())
      buf.write_bytesview(body.to_bytes()[:])
    }
    Object(members) => object(buf, members, policy)
  }
}

///|
fn text(buf : Buffer, s : StringView) -> Unit {
  let bytes = @utf8.encode(s)
  head(buf, 7, bytes.length())
  buf.write_bytesview(bytes[:])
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
        head(buf, 6, bytes.length())
        buf.write_bytesview(bytes[:])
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
  let body = Buffer()
  for name in names {
    text(body, name[:])
    write(body, members.get(name).unwrap(), policy)
  }
  head(buf, 0xC, body.length())
  buf.write_bytesview(body.to_bytes()[:])
}

///|
fn number(buf : Buffer, n : Double, repr : String?) -> Unit {
  match repr {
    Some(text) =>
      if is_integer_text(text) {
        let bytes = @utf8.encode(text[:])
        head(buf, 3, bytes.length())
        buf.write_bytesview(bytes[:])
      } else {
        let bytes = @utf8.encode(text[:])
        head(buf, 5, bytes.length())
        buf.write_bytesview(bytes[:])
      }
    None =>
      if !n.is_nan() && !n.is_inf() && n == @double.trunc(n) {
        let text = n.to_string()
        let bytes = @utf8.encode(text[:])
        head(buf, 3, bytes.length())
        buf.write_bytesview(bytes[:])
      } else {
        let text = float_text(n)
        let bytes = @utf8.encode(text[:])
        head(buf, 5, bytes.length())
        buf.write_bytesview(bytes[:])
      }
  }
}

///|
fn float_text(n : Double) -> String {
  if n == @double.trunc(n) {
    let text = n.to_string()
    if text.contains(".") || text.contains("e") || text.contains("E") {
      text
    } else {
      text + ".0"
    }
  } else {
    n.to_string()
  }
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
