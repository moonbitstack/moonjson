// PostgreSQL jsonb — binary JSON:
// https://www.postgresql.org/docs/current/datatype-json.html
// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// How PostgreSQL jsonb is read and written.
#derive(Eq, Debug)
pub(all) struct Policy {
  /// The deepest nesting accepted, in levels.
  depth : Int32
  /// Maximum input size in bytes; `<= 0` means unlimited.
  max_bytes : Int32
  /// Maximum container element count; `<= 0` means unlimited.
  max_items : Int32
}

///|
pub extend Policy with Eq::{equal, not_equal}

///|
pub extend Policy with Debug::{to_repr}

///|
/// The default: five hundred levels deep.
pub let policy : Policy = { depth: 500, max_bytes: 0, max_items: 0, }

///|
/// Build a policy by naming the parts that differ from the default.
pub fn Policy::new(
  depth~ : Int32 = policy.depth,
  max_bytes~ : Int32 = policy.max_bytes,
  max_items~ : Int32 = policy.max_items,
) -> Policy {
  { depth, max_bytes, max_items, }
}

///|
/// Bytewise lexicographic order of names.
fn compare_keys(a : String, b : String) -> Int32 {
  let ba = @utf8.encode(a[:])
  let bb = @utf8.encode(b[:])
  let mut i = 0
  while i < ba.length() && i < bb.length() {
    let x = ba.at(i).to_int()
    let y = bb.at(i).to_int()
    if x != y {
      return x - y
    }
    i += 1
  }
  ba.length() - bb.length()
}
