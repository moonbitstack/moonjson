// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Streaming JSON structural event emitted by `PullReader` and `ChunkParser`.
#derive(Eq, Debug)
pub(all) enum Event {
  ObjectStart
  ObjectEnd
  ArrayStart
  ArrayEnd
  Key(String)
  String(String)
  Number(Double, String?)
  Bool(Bool)
  Null
}

///|
pub extend Event with Eq::{equal, not_equal}

///|
pub extend Event with Debug::{to_repr}

///|
/// Reconstruct a `@json.Json` tree from a complete sequence of `Event`s.
pub fn to_json(events : ArrayView[Event]) -> Json raise @moonjson.Refused {
  let pos = { idx: 0, }
  let val = build_value(events, pos)
  if pos.idx < events.length() {
    raise @moonjson.Trailing({ at: pos.idx, line: 1, column: pos.idx + 1, })
  }
  val
}

///|
priv struct Cursor {
  mut idx : Int32
}

///|
fn build_value(
  events : ArrayView[Event],
  cur : Cursor,
) -> Json raise @moonjson.Refused {
  if cur.idx >= events.length() {
    raise @moonjson.Truncated({ at: cur.idx, line: 1, column: cur.idx + 1, })
  }
  let ev = events[cur.idx]
  cur.idx += 1
  match ev {
    Null => Json::null()
    Bool(b) => Json::boolean(b)
    String(s) => Json::string(s)
    Number(n, Some(r)) => Json::number(n, repr=r)
    Number(n, None) => Json::number(n)
    ArrayStart => {
      let out : Array[Json] = []
      while cur.idx < events.length() {
        match events[cur.idx] {
          ArrayEnd => {
            cur.idx += 1
            return Json::array(out)
          }
          _ => out.push(build_value(events, cur))
        }
      }
      raise @moonjson.Truncated({ at: cur.idx, line: 1, column: cur.idx + 1, })
    }
    ObjectStart => {
      let out : Map[String, Json] = Map([])
      while cur.idx < events.length() {
        match events[cur.idx] {
          ObjectEnd => {
            cur.idx += 1
            return Json::object(out)
          }
          Key(k) => {
            cur.idx += 1
            out[k] = build_value(events, cur)
          }
          _ =>
            raise @moonjson.Bad(
              at=cur.idx,
              why="expected object key or ObjectEnd",
            )
        }
      }
      raise @moonjson.Truncated({ at: cur.idx, line: 1, column: cur.idx + 1, })
    }
    _ => raise @moonjson.Bad(at=cur.idx - 1, why="unexpected event")
  }
}

///|
/// Emit the exact sequence of `Event`s representing a `@json.Json` tree.
pub fn from_json(value : Json) -> Array[Event] {
  let out : Array[Event] = []
  emit_json(value, out)
  out
}

///|
fn emit_json(value : Json, out : Array[Event]) -> Unit {
  match value {
    Null => out.push(Null)
    True => out.push(Bool(true))
    False => out.push(Bool(false))
    Number(n, repr~) => out.push(Number(n, repr))
    String(s) => out.push(String(s))
    Array(items) => {
      out.push(ArrayStart)
      for item in items {
        emit_json(item, out)
      }
      out.push(ArrayEnd)
    }
    Object(members) => {
      out.push(ObjectStart)
      for k, v in members {
        out.push(Key(k))
        emit_json(v, out)
      }
      out.push(ObjectEnd)
    }
  }
}
