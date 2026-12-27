// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Lossless rich value model preserving binary, tagged, decimal, and temporal
/// scalars that plain `@json.Json` cannot represent natively.
#derive(Eq, Debug)
pub(all) enum ExtValue {
  Null
  Bool(Bool)
  Int64(Int64)
  UInt64(UInt64)
  Double(Double)
  Decimal(String)
  String(String)
  Bytes(Bytes)
  Array(Array[ExtValue])
  Object(Array[(String, ExtValue)])
  Timestamp(Int64)
  ObjectId(String)
  Tagged(UInt64, ExtValue)
}

///|
pub extend ExtValue with Eq::{equal, not_equal}

///|
pub extend ExtValue with Debug::{to_repr}

///|
/// Open extension codec contract allowing third-party libraries to register
/// custom tagged types (CBOR tags, MessagePack ext IDs, domain value objects)
/// without modifying `moonjson` itself.
pub(open) trait ExtensionCodec {
  fn encode_ext(Self, UInt64, ExtValue) -> Json?
  fn decode_ext(Self, Json) -> (UInt64, ExtValue)?
}

///|
/// Default no-op extension codec using the standard `$tag`/`$bytes`/`$date`/`$oid`
/// JSON envelope markers.
#derive(Eq, Debug)
pub struct DefaultCodec {
  dummy : Unit
}

///|
pub extend DefaultCodec with Eq::{equal, not_equal}

///|
pub extend DefaultCodec with Debug::{to_repr}

///|
pub fn DefaultCodec::new() -> DefaultCodec {
  { dummy: (), }
}

///|
pub impl ExtensionCodec for DefaultCodec with fn encode_ext(_, _, _) {
  None
}

///|
pub impl ExtensionCodec for DefaultCodec with fn decode_ext(_, _) {
  None
}

///|
/// Project a standard `@json.Json` tree into `ExtValue`, decoding built-in
/// markers and consulting an optional custom `ExtensionCodec`.
pub fn from_json(
  value : Json,
  codec~ : &ExtensionCodec = DefaultCodec::new(),
) -> ExtValue {
  match codec.decode_ext(value) {
    Some((tag, inner)) => return Tagged(tag, inner)
    None => ()
  }
  match value {
    Null => Null
    True => Bool(true)
    False => Bool(false)
    Number(n, repr~) =>
      match repr {
        Some(text) =>
          match parse_i64(text) {
            Some(i) => Int64(i)
            None => Double(n)
          }
        None => Double(n)
      }
    String(s) => String(s)
    Array(items) => {
      let out : Array[ExtValue] = []
      for item in items {
        out.push(from_json(item, codec~))
      }
      Array(out)
    }
    Object(members) => {
      if members.length() == 1 {
        match members.get("$bytes") {
          Some(String(hex)) =>
            match decode_hex(hex) {
              Some(b) => return Bytes(b)
              None => ()
            }
          _ => ()
        }
        match members.get("$oid") {
          Some(String(id)) => return ObjectId(id)
          _ => ()
        }
        match members.get("$date") {
          Some(Number(n, ..)) => return Timestamp(n.to_int64())
          _ => ()
        }
        match members.get("$decimal128") {
          Some(String(dec)) => return Decimal(dec)
          _ => ()
        }
      }
      if members.length() == 2 {
        match (members.get("$tag"), members.get("value")) {
          (Some(Number(t, ..)), Some(v)) =>
            return Tagged(t.to_uint64(), from_json(v, codec~))
          _ => ()
        }
      }
      let out : Array[(String, ExtValue)] = []
      for k, v in members {
        out.push((k, from_json(v, codec~)))
      }
      Object(out)
    }
  }
}

///|
/// Convert an `ExtValue` back into `@json.Json`, consulting an optional custom
/// `ExtensionCodec` for `Tagged` values.
pub fn to_json(
  value : ExtValue,
  codec~ : &ExtensionCodec = DefaultCodec::new(),
) -> Json {
  match value {
    Null => Json::null()
    Bool(b) => Json::boolean(b)
    Int64(i) => Json::number(i.to_double(), repr=i.to_string())
    UInt64(u) => Json::number(u.to_double(), repr=u.to_string())
    Double(d) => Json::number(d)
    Decimal(dec) =>
      Json::object(Map::from_array([("$decimal128", Json::string(dec))]))
    String(s) => Json::string(s)
    Bytes(b) =>
      Json::object(Map::from_array([("$bytes", Json::string(encode_hex(b)))]))
    Timestamp(ms) =>
      Json::object(
        Map::from_array([
          ("$date", Json::number(ms.to_double(), repr=ms.to_string())),
        ]),
      )
    ObjectId(id) => Json::object(Map::from_array([("$oid", Json::string(id))]))
    Tagged(tag, inner) =>
      match codec.encode_ext(tag, inner) {
        Some(encoded) => encoded
        None =>
          Json::object(
            Map::from_array([
              ("$tag", Json::number(tag.to_double(), repr=tag.to_string())),
              ("value", to_json(inner, codec~)),
            ]),
          )
      }
    Array(items) => {
      let out : Array[Json] = []
      for item in items {
        out.push(to_json(item, codec~))
      }
      Json::array(out)
    }
    Object(entries) => {
      let out : Map[String, Json] = Map([])
      for pair in entries {
        out[pair.0] = to_json(pair.1, codec~)
      }
      Json::object(out)
    }
  }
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
fn encode_hex(bytes : Bytes) -> String {
  let digits = "0123456789abcdef"
  let out = StringBuilder()
  for b in bytes {
    let v = b.to_int() & 0xFF
    out.write_char(digits[(v >> 4) & 0xF].unsafe_to_char())
    out.write_char(digits[v & 0xF].unsafe_to_char())
  }
  out.to_string()
}

///|
fn nibble(c : Int32) -> Int32 {
  if c >= 0x30 && c <= 0x39 {
    c - 0x30
  } else if c >= 0x61 && c <= 0x66 {
    c - 0x61 + 10
  } else if c >= 0x41 && c <= 0x46 {
    c - 0x41 + 10
  } else {
    -1
  }
}

///|
fn decode_hex(hex : String) -> Bytes? {
  if hex.length() % 2 != 0 {
    return None
  }
  let buf = Buffer()
  let mut i = 0
  while i < hex.length() {
    let hi = nibble(hex.at(i).to_int())
    let lo = nibble(hex.at(i + 1).to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    buf.write_byte(((hi << 4) | lo).to_byte())
    i += 2
  }
  Some(buf.to_bytes())
}
