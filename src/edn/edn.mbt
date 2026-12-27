// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Lossless Clojure EDN value representation.
#derive(Eq, Debug)
pub(all) enum EdnValue {
  Nil
  Bool(Bool)
  Int(Int64)
  BigInt(String)
  Float(Double)
  Decimal(String)
  Char(Char)
  String(String)
  Symbol(String?, String)
  Keyword(String?, String)
  List(Array[EdnValue])
  Vector(Array[EdnValue])
  Set(Array[EdnValue])
  Map(Array[(EdnValue, EdnValue)])
  Tag(String, EdnValue)
}

///|
pub extend EdnValue with Eq::{equal, not_equal}

///|
pub extend EdnValue with Debug::{to_repr}

///|
/// Project a lossless `EdnValue` onto the shared `@json.Json` tree.
/// Keywords and symbols become their canonical string form (`:ns/name` or
/// `name` without leading colon for object keys when `strip_key_colon` is set).
pub fn EdnValue::to_json(self : EdnValue) -> Json {
  match self {
    Nil => Json::null()
    Bool(b) => Json::boolean(b)
    Int(i) => Json::number(i.to_double(), repr=i.to_string())
    BigInt(s) => Json::number(parse_double_lossy(s), repr=s)
    Float(f) => Json::number(f)
    Decimal(s) => Json::number(parse_double_lossy(s), repr=s)
    Char(c) => Json::string(c.to_string())
    String(s) => Json::string(s)
    Symbol(None, name) => Json::string(name)
    Symbol(Some(ns), name) => Json::string(ns + "/" + name)
    Keyword(None, name) => Json::string(":" + name)
    Keyword(Some(ns), name) => Json::string(":" + ns + "/" + name)
    List(items) | Vector(items) | Set(items) => {
      let out : Array[Json] = []
      for item in items {
        out.push(item.to_json())
      }
      Json::array(out)
    }
    Map(entries) => {
      let mut all_str = true
      for pair in entries {
        match pair.0 {
          Keyword(_, _) | Symbol(_, _) | String(_) => ()
          _ => {
            all_str = false
            break
          }
        }
      }
      if all_str {
        let out : Map[String, Json] = Map([])
        for pair in entries {
          out[key_string(pair.0)] = pair.1.to_json()
        }
        Json::object(out)
      } else {
        let pairs : Array[Json] = []
        for pair in entries {
          pairs.push(Json::array([pair.0.to_json(), pair.1.to_json()]))
        }
        Json::object(Map::from_array([("$map", Json::array(pairs))]))
      }
    }
    Tag(tag, inner) =>
      Json::object(
        Map::from_array([
          ("$tag", Json::string(tag)),
          ("value", inner.to_json()),
        ]),
      )
  }
}

///|
/// Convert a `@json.Json` value into a lossless `EdnValue`.
pub fn EdnValue::from_json(value : Json) -> EdnValue {
  match value {
    Null => Nil
    True => Bool(true)
    False => Bool(false)
    Number(n, repr~) =>
      match repr {
        Some(text) =>
          match parse_i64_exact(text) {
            Some(i) => Int(i)
            None => Float(n)
          }
        None => Float(n)
      }
    String(s) => String(s)
    Array(items) => {
      let out : Array[EdnValue] = []
      for item in items {
        out.push(EdnValue::from_json(item))
      }
      Vector(out)
    }
    Object(members) => {
      let out : Array[(EdnValue, EdnValue)] = []
      for k, v in members {
        out.push((String(k), EdnValue::from_json(v)))
      }
      Map(out)
    }
  }
}

///|
fn key_string(k : EdnValue) -> String {
  match k {
    String(s) => s
    Keyword(None, name) => name
    Keyword(Some(ns), name) => ns + "/" + name
    Symbol(None, name) => name
    Symbol(Some(ns), name) => ns + "/" + name
    _ => ""
  }
}

///|
fn parse_double_lossy(text : String) -> Double {
  @string.parse_double(text[:]) catch {
    _ => 0.0
  }
}

///|
fn parse_i64_exact(text : String) -> Int64? {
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
