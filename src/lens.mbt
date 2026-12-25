// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Extract a `String` from a JSON value if it is `Json::String`.
pub fn as_string(v : Json) -> String? {
  match v {
    String(s) => Some(s)
    _ => None
  }
}

///|
/// Extract a 32-bit integer from a finite integral `Json::Number`.
pub fn as_int(v : Json) -> Int32? {
  match v {
    Number(n, ..) =>
      if !n.is_nan() &&
        !n.is_inf() &&
        n.trunc() == n &&
        n >= -2147483648.0 &&
        n <= 2147483647.0 {
        Some(n.to_int())
      } else {
        None
      }
    _ => None
  }
}

///|
/// Extract a 64-bit integer from a finite integral `Json::Number`.
pub fn as_int64(v : Json) -> Int64? {
  match v {
    Number(n, ..) =>
      if !n.is_nan() &&
        !n.is_inf() &&
        n.trunc() == n &&
        n >= -9223372036854775808.0 &&
        n < 9223372036854775808.0 {
        Some(n.to_int64())
      } else {
        None
      }
    _ => None
  }
}

///|
/// Extract a `Double` from a `Json::Number`.
pub fn as_double(v : Json) -> Double? {
  match v {
    Number(n, ..) => Some(n)
    _ => None
  }
}

///|
/// Extract a `Bool` from a `Json::True` or `Json::False`.
pub fn as_bool(v : Json) -> Bool? {
  match v {
    True => Some(true)
    False => Some(false)
    _ => None
  }
}

///|
/// Extract the element array from a `Json::Array`.
pub fn as_array(v : Json) -> Array[Json]? {
  match v {
    Array(items) => Some(items)
    _ => None
  }
}

///|
/// Extract the member map from a `Json::Object`.
pub fn as_object(v : Json) -> Map[String, Json]? {
  match v {
    Object(obj) => Some(obj)
    _ => None
  }
}

///|
/// Look up `key` on a `Json::Object`, returning `None` if absent or not an object.
pub fn field(v : Json, key : String) -> Json? {
  match v {
    Object(obj) => obj.get(key)
    _ => None
  }
}

///|
/// Look up element `i` on a `Json::Array`, returning `None` if out of bounds or not an array.
pub fn index(v : Json, i : Int32) -> Json? {
  match v {
    Array(items) =>
      if i >= 0 && i < items.length() {
        Some(items[i])
      } else {
        None
      }
    _ => None
  }
}

///|
/// Traverse nested `Json::Object` keys in order, returning `None` at the first missing step.
pub fn dig(v : Json, keys : ArrayView[String]) -> Json? {
  let mut cur = v
  for k in keys {
    match field(cur, k) {
      Some(next) => cur = next
      None => return None
    }
  }
  Some(cur)
}

///|
/// Look up `key` on a `Json::Object` and extract a `String`.
pub fn get_string(v : Json, key : String) -> String? {
  field(v, key).bind(as_string)
}

///|
/// Look up `key` on a `Json::Object` and extract an `Int32`.
pub fn get_int(v : Json, key : String) -> Int32? {
  field(v, key).bind(as_int)
}

///|
/// Look up `key` on a `Json::Object` and extract an `Int64`.
pub fn get_int64(v : Json, key : String) -> Int64? {
  field(v, key).bind(as_int64)
}

///|
/// Look up `key` on a `Json::Object` and extract a `Double`.
pub fn get_double(v : Json, key : String) -> Double? {
  field(v, key).bind(as_double)
}

///|
/// Look up `key` on a `Json::Object` and extract a `Bool`.
pub fn get_bool(v : Json, key : String) -> Bool? {
  field(v, key).bind(as_bool)
}

///|
/// Look up `key` on a `Json::Object` and extract an `Array[Json]`.
pub fn get_array(v : Json, key : String) -> Array[Json]? {
  field(v, key).bind(as_array)
}

///|
/// Look up `key` on a `Json::Object` and extract a `Map[String, Json]`.
pub fn get_object(v : Json, key : String) -> Map[String, Json]? {
  field(v, key).bind(as_object)
}

///|
/// Require `key` to exist on a `Json::Object`, raising `NotContainer` or `Missing`.
pub fn require_field(v : Json, key : String) -> Json raise Refused {
  match v {
    Object(obj) =>
      match obj.get(key) {
        Some(found) => found
        None => raise Missing(path="/" + key, token=key)
      }
    _ => raise NotContainer(path="/", token=key)
  }
}

///|
/// Require `key` on a `Json::Object` to be a `String`.
pub fn require_string(v : Json, key : String) -> String raise Refused {
  let raw = require_field(v, key)
  match as_string(raw) {
    Some(s) => s
    None => raise Bad(at=0, why="expected string for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be an `Int32`.
pub fn require_int(v : Json, key : String) -> Int32 raise Refused {
  let raw = require_field(v, key)
  match as_int(raw) {
    Some(n) => n
    None => raise Bad(at=0, why="expected int for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be an `Int64`.
pub fn require_int64(v : Json, key : String) -> Int64 raise Refused {
  let raw = require_field(v, key)
  match as_int64(raw) {
    Some(n) => n
    None => raise Bad(at=0, why="expected int64 for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be a `Double`.
pub fn require_double(v : Json, key : String) -> Double raise Refused {
  let raw = require_field(v, key)
  match as_double(raw) {
    Some(d) => d
    None => raise Bad(at=0, why="expected number for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be a `Bool`.
pub fn require_bool(v : Json, key : String) -> Bool raise Refused {
  let raw = require_field(v, key)
  match as_bool(raw) {
    Some(b) => b
    None => raise Bad(at=0, why="expected bool for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be an `Array[Json]`.
pub fn require_array(v : Json, key : String) -> Array[Json] raise Refused {
  let raw = require_field(v, key)
  match as_array(raw) {
    Some(items) => items
    None => raise Bad(at=0, why="expected array for field: " + key)
  }
}

///|
/// Require `key` on a `Json::Object` to be a `Map[String, Json]`.
pub fn require_object(
  v : Json,
  key : String,
) -> Map[String, Json] raise Refused {
  let raw = require_field(v, key)
  match as_object(raw) {
    Some(obj) => obj
    None => raise Bad(at=0, why="expected object for field: " + key)
  }
}

///|
/// Concise alias for [`get_string`].
pub fn get_str(v : Json, key : String) -> String? {
  get_string(v, key)
}

///|
/// Concise alias for [`get_array`].
pub fn get_arr(v : Json, key : String) -> Array[Json]? {
  get_array(v, key)
}

///|
/// Concise alias for [`get_object`].
pub fn get_obj(v : Json, key : String) -> Map[String, Json]? {
  get_object(v, key)
}

///|
/// Look up `key` as a `String`, returning `default` when absent or of another type.
pub fn get_str_or(v : Json, key : String, default : String) -> String {
  get_string(v, key).unwrap_or(default)
}

///|
/// Look up `key` as an `Int32`, returning `default` when absent or of another type.
pub fn get_int_or(v : Json, key : String, default : Int32) -> Int32 {
  get_int(v, key).unwrap_or(default)
}

///|
/// Look up `key` as an `Int64`, returning `default` when absent or of another type.
pub fn get_int64_or(v : Json, key : String, default : Int64) -> Int64 {
  get_int64(v, key).unwrap_or(default)
}

///|
/// Look up `key` as a `Double`, returning `default` when absent or of another type.
pub fn get_double_or(v : Json, key : String, default : Double) -> Double {
  get_double(v, key).unwrap_or(default)
}

///|
/// Look up `key` as a `Bool`, returning `default` when absent or of another type.
pub fn get_bool_or(v : Json, key : String, default : Bool) -> Bool {
  get_bool(v, key).unwrap_or(default)
}

///|
/// Concise alias for [`require_string`].
pub fn req_str(v : Json, key : String) -> String raise Refused {
  require_string(v, key)
}

///|
/// Concise alias for [`require_int`].
pub fn req_int(v : Json, key : String) -> Int32 raise Refused {
  require_int(v, key)
}

///|
/// Concise alias for [`require_int64`].
pub fn req_int64(v : Json, key : String) -> Int64 raise Refused {
  require_int64(v, key)
}

///|
/// Concise alias for [`require_double`].
pub fn req_double(v : Json, key : String) -> Double raise Refused {
  require_double(v, key)
}

///|
/// Concise alias for [`require_bool`].
pub fn req_bool(v : Json, key : String) -> Bool raise Refused {
  require_bool(v, key)
}

///|
/// Concise alias for [`require_array`].
pub fn req_arr(v : Json, key : String) -> Array[Json] raise Refused {
  require_array(v, key)
}

///|
/// Concise alias for [`require_object`].
pub fn req_obj(v : Json, key : String) -> Map[String, Json] raise Refused {
  require_object(v, key)
}
