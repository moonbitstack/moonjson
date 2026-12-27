// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Compute an RFC 7396 Merge Patch transforming `source` into `target`.
///
/// Property: `merge(source, diff(source, target)) == target` for every pair
/// of documents whose objects do not rely on explicit `null` member values.
pub fn diff(source : Json, target : Json) -> Json {
  match (source, target) {
    (Object(src), Object(dst)) => {
      let out : Map[String, Json] = Map([])
      for k, _ in src {
        if !dst.contains(k) {
          out[k] = Json::null()
        }
      }
      for k, v in dst {
        match src.get(k) {
          None => out[k] = v
          Some(old) => if !same_value(old, v) { out[k] = diff(old, v) }
        }
      }
      Json::object(out)
    }
    _ => target
  }
}

///|
fn same_value(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) | (True, True) | (False, False) => true
    (Number(x, ..), Number(y, ..)) => x == y
    (String(x), String(y)) => x == y
    (Array(xs), Array(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i in 0..<xs.length() {
        if !same_value(xs[i], ys[i]) {
          return false
        }
      }
      true
    }
    (Object(xs), Object(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for k, v in xs {
        match ys.get(k) {
          Some(w) => if !same_value(v, w) { return false }
          None => return false
        }
      }
      true
    }
    _ => false
  }
}
