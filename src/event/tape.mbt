// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One flat tape entry inspired by `simdjson`'s tape layout.
#derive(Eq, Debug)
pub(all) enum TapeEntry {
  ObjectStart(Int32)
  ObjectEnd(Int32)
  ArrayStart(Int32)
  ArrayEnd(Int32)
  Key(String)
  String(String)
  Number(Double, String?)
  Bool(Bool)
  Null
}

///|
pub extend TapeEntry with Eq::{equal, not_equal}

///|
pub extend TapeEntry with Debug::{to_repr}

///|
/// Flat indexed representation of a JSON document with O(1) container skip
/// links and RFC 6901 pointer lookup without allocating intermediate subtrees.
#derive(Eq, Debug)
pub struct Tape {
  entries : Array[TapeEntry]
}

///|
pub extend Tape with Eq::{equal, not_equal}

///|
pub extend Tape with Debug::{to_repr}

///|
/// Build a flat `Tape` from UTF-8 JSON bytes.
pub fn Tape::build(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> Tape raise @moonjson.Refused {
  let events = from_json(@moonjson.load(input, flavor~))
  Tape::from_events(events[:])
}

///|
/// Build a flat `Tape` from an event slice.
pub fn Tape::from_events(events : ArrayView[Event]) -> Tape {
  let entries : Array[TapeEntry] = []
  let stack : Array[Int32] = []
  for ev in events {
    match ev {
      ObjectStart => {
        stack.push(entries.length())
        entries.push(ObjectStart(0))
      }
      ObjectEnd => {
        let end_idx = entries.length()
        match stack.pop() {
          Some(open_idx) => {
            entries[open_idx] = ObjectStart(end_idx)
            entries.push(ObjectEnd(open_idx))
          }
          None => entries.push(ObjectEnd(0))
        }
      }
      ArrayStart => {
        stack.push(entries.length())
        entries.push(ArrayStart(0))
      }
      ArrayEnd => {
        let end_idx = entries.length()
        match stack.pop() {
          Some(open_idx) => {
            entries[open_idx] = ArrayStart(end_idx)
            entries.push(ArrayEnd(open_idx))
          }
          None => entries.push(ArrayEnd(0))
        }
      }
      Key(k) => entries.push(Key(k))
      String(s) => entries.push(String(s))
      Number(n, r) => entries.push(Number(n, r))
      Bool(b) => entries.push(Bool(b))
      Null => entries.push(Null)
    }
  }
  { entries, }
}

///|
/// Number of entries in the tape.
pub fn Tape::length(self : Tape) -> Int32 {
  self.entries.length()
}

///|
/// Look up an RFC 6901 JSON Pointer directly on the tape using skip links.
pub fn Tape::at_pointer(
  self : Tape,
  path : StringView,
) -> Json raise @moonjson.Refused {
  let toks = @pointer.tokens(path)
  if self.entries.length() == 0 {
    raise @moonjson.Truncated({ at: 0, line: 1, column: 1, })
  }
  let mut idx = 0
  for tok in toks {
    match self.entries[idx] {
      ObjectStart(end_idx) => {
        let mut p = idx + 1
        let mut found = false
        while p < end_idx {
          match self.entries[p] {
            Key(k) => {
              let val_idx = p + 1
              if k == tok {
                idx = val_idx
                found = true
                break
              }
              p = next_entry(self.entries, val_idx)
            }
            _ => break
          }
        }
        if !found {
          raise @moonjson.Missing(path=path.to_owned(), token=tok)
        }
      }
      ArrayStart(end_idx) => {
        let want = parse_index(tok, path)
        let mut p = idx + 1
        let mut cur = 0
        let mut found = false
        while p < end_idx {
          if cur == want {
            idx = p
            found = true
            break
          }
          p = next_entry(self.entries, p)
          cur += 1
        }
        if !found {
          raise @moonjson.Missing(path=path.to_owned(), token=tok)
        }
      }
      _ => raise @moonjson.NotContainer(path=path.to_owned(), token=tok)
    }
  }
  read_tape_value(self.entries, idx)
}

///|
/// Materialize the entire tape back into a `@json.Json` tree.
pub fn Tape::to_json(self : Tape) -> Json raise @moonjson.Refused {
  if self.entries.length() == 0 {
    raise @moonjson.Truncated({ at: 0, line: 1, column: 1, })
  }
  read_tape_value(self.entries, 0)
}

///|
fn next_entry(entries : Array[TapeEntry], idx : Int32) -> Int32 {
  match entries[idx] {
    ObjectStart(end_idx) | ArrayStart(end_idx) => end_idx + 1
    _ => idx + 1
  }
}

///|
fn read_tape_value(
  entries : Array[TapeEntry],
  idx : Int32,
) -> Json raise @moonjson.Refused {
  match entries[idx] {
    Null => Json::null()
    Bool(b) => Json::boolean(b)
    String(s) => Json::string(s)
    Number(n, Some(r)) => Json::number(n, repr=r)
    Number(n, None) => Json::number(n)
    ArrayStart(end_idx) => {
      let out : Array[Json] = []
      let mut p = idx + 1
      while p < end_idx {
        out.push(read_tape_value(entries, p))
        p = next_entry(entries, p)
      }
      Json::array(out)
    }
    ObjectStart(end_idx) => {
      let out : Map[String, Json] = Map([])
      let mut p = idx + 1
      while p < end_idx {
        match entries[p] {
          Key(k) => {
            out[k] = read_tape_value(entries, p + 1)
            p = next_entry(entries, p + 1)
          }
          _ => break
        }
      }
      Json::object(out)
    }
    _ => raise @moonjson.Bad(at=idx, why="unexpected tape entry")
  }
}

///|
fn parse_index(
  tok : String,
  path : StringView,
) -> Int32 raise @moonjson.Refused {
  if tok.length() == 0 || (tok.length() > 1 && tok.at(0).to_int() == 0x30) {
    raise @moonjson.BadIndex(path=path.to_owned(), token=tok)
  }
  let mut v = 0
  for i in 0..<tok.length() {
    let c = tok.at(i).to_int()
    if c < 0x30 || c > 0x39 {
      raise @moonjson.BadIndex(path=path.to_owned(), token=tok)
    }
    v = v * 10 + (c - 0x30)
  }
  v
}
