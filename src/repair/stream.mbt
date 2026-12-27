// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Snapshot produced by each `PartialParser::feed` / `finish` call.
#derive(Eq, Debug)
pub(all) struct PartialStep {
  /// Always-valid repaired `Json` snapshot of all input seen so far.
  snapshot : Json
  /// RFC 6902 patch operations transforming the previous snapshot into this one.
  delta : Array[@patch.Operation]
  /// Whether the buffered input parses cleanly as complete strict JSON.
  complete : Bool
}

///|
pub extend PartialStep with Eq::{equal, not_equal}

///|
pub extend PartialStep with Debug::{to_repr}

///|
/// Stateful streaming repair parser for token-by-token LLM JSON output.
pub struct PartialParser {
  buf : StringBuilder
  flavor : @moonjson.Flavor
  mut prev : Json
  mut has_prev : Bool
}

///|
pub fn PartialParser::new(
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> PartialParser {
  { buf: StringBuilder(), flavor, prev: Json::null(), has_prev: false, }
}

///|
/// Append the next text chunk, returning a valid repaired snapshot and its
/// RFC 6902 delta against the previous step.
pub fn PartialParser::feed(
  self : PartialParser,
  chunk : StringView,
) -> PartialStep raise @moonjson.Refused {
  self.buf.write_view(chunk)
  let raw = self.buf.to_string()
  let complete = try {
    let _ = @moonjson.loads(raw[:], flavor=self.flavor)
    true
  } catch {
    _ => false
  }
  let snapshot = if complete {
    @moonjson.loads(raw[:], flavor=self.flavor)
  } else {
    repair(raw[:], flavor=self.flavor)
  }
  let delta = if self.has_prev {
    @patch.diff(self.prev, snapshot)
  } else {
    [@patch.Add(path="", value=snapshot)]
  }
  self.prev = snapshot
  self.has_prev = true
  { snapshot, delta, complete, }
}

///|
/// Finalize the stream and return the last repaired snapshot.
pub fn PartialParser::finish(
  self : PartialParser,
) -> PartialStep raise @moonjson.Refused {
  self.feed("")
}
