// KRSON — https://crates.io/crates/krson-core (Rust core), https://www.npmjs.com/package/krson-js (JS SDK)
//
// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// How KRSON is read and written.
#derive(Eq, Debug)
pub(all) struct Policy {
  /// Write object members and intern table in sorted key order.
  deterministic : Bool
  /// Maximum nesting depth before refusing input.
  depth : Int32
  /// Maximum input size in bytes; `<= 0` means unlimited.
  max_bytes : Int32
  /// Maximum container/string-table item count; `<= 0` means unlimited.
  max_items : Int32
}

///|
pub extend Policy with Eq::{equal, not_equal}

///|
pub extend Policy with Debug::{to_repr}

///|
/// The defaults: keys in source order, five hundred levels deep.
pub let policy : Policy = {
  deterministic: false,
  depth: 500,
  max_bytes: 0,
  max_items: 0,
}

///|
/// Build a policy by naming the parts that differ from the defaults.
pub fn Policy::new(
  deterministic~ : Bool = policy.deterministic,
  depth~ : Int32 = policy.depth,
  max_bytes~ : Int32 = policy.max_bytes,
  max_items~ : Int32 = policy.max_items,
) -> Policy {
  { deterministic, depth, max_bytes, max_items, }
}

///|
fn zigzag(n : Int64) -> UInt64 {
  let z = (n << 1) ^ (n >> 63)
  z.reinterpret_as_uint64()
}

///|
fn unzigzag(u : UInt64) -> Int64 {
  ((u >> 1) ^ (0UL - (u & 1UL))).reinterpret_as_int64()
}
