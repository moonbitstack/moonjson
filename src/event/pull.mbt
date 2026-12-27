// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Pull-based JSON event cursor over a complete byte or string input.
pub struct PullReader {
  events : Array[Event]
  mut idx : Int32
}

///|
pub fn PullReader::new(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> PullReader raise @moonjson.Refused {
  let value = @moonjson.load(input, flavor~)
  { events: from_json(value), idx: 0, }
}

///|
pub fn PullReader::from_string(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> PullReader raise @moonjson.Refused {
  PullReader::new(@utf8.encode(input)[:], flavor~)
}

///|
/// Pull the next `Event`, or `None` when the stream is exhausted.
pub fn PullReader::next(self : PullReader) -> Event? {
  if self.idx >= self.events.length() {
    return None
  }
  let ev = self.events[self.idx]
  self.idx += 1
  Some(ev)
}

///|
/// Collect all remaining events into an array.
pub fn PullReader::collect(self : PullReader) -> Array[Event] {
  let out : Array[Event] = []
  while true {
    match self.next() {
      Some(ev) => out.push(ev)
      None => break
    }
  }
  out
}
