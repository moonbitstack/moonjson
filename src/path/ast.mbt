// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One way of choosing from a node.
pub(all) enum Selector {
  /// A member with this name, or nothing.
  Name(String)
  /// An element at this index, or nothing.
  Index(Int64)
  /// Every element of an array, or every member of an object.
  Wildcard
  /// A range of an array (`start:end:step`).
  Slice(start~ : Int64?, end~ : Int64?, step~ : Int64?)
  /// The nodes for which the filter expression holds.
  Filter(Test)
}

///|
/// One step of a query.
pub(all) enum Segment {
  /// The selectors applied to the node itself.
  Child(Array[Selector])
  /// The selectors applied recursively to the node and its descendants (`..`).
  Descendant(Array[Selector])
}

///|
/// A comparable operator.
#derive(Eq, Debug)
pub(all) enum Op {
  /// Equal.
  Eq
  /// Not equal.
  Ne
  /// Less than.
  Lt
  /// Less than or equal.
  Le
  /// Greater than.
  Gt
  /// Greater than or equal.
  Ge
}

///|
pub extend Op with Eq::{equal, not_equal}

///|
pub extend Op with Debug::{to_repr}

///|
/// One side of a comparison, or the thing a test asks about.
pub(all) enum Operand {
  /// A literal written in the query.
  Const(Json)
  /// A query: `@` for the node under test, `$` for the document root.
  Nodes(root~ : Bool, segments~ : Array[Segment])
  /// One of the five functions RFC 9535 §2.4 defines.
  Call(name~ : String, args~ : Array[Operand])
}

///|
/// What a filter asks.
pub(all) enum Test {
  /// Either side holds.
  Or(Test, Test)
  /// Both sides hold.
  And(Test, Test)
  /// The test does not hold.
  Not(Test)
  /// Whether the query selects anything at all.
  Exists(Operand)
  /// Whether two values compare as the operator says.
  Compare(Operand, Op, Operand)
}

///|
/// A compiled query.
pub(all) struct Path {
  /// The segments, from the first to the last.
  segments : Array[Segment]
}

///|
fn Path::new(segments~ : Array[Segment]) -> Path {
  { segments, }
}

///|
priv enum Kind {
  Logical
  Value
  Nodelist
}

///|
priv struct Item {
  kind : Kind
  operand : Operand
  singular : Bool
}

///|
/// Equality of values: numbers by value (`1` == `1.0`) and everything else
/// structurally.
pub fn alike(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) | (True, True) | (False, False) => true
    (Number(x, ..), Number(y, ..)) => x == y
    (String(x), String(y)) => x == y
    (Array(x), Array(y)) => {
      if x.length() != y.length() {
        return false
      }
      for i in 0..<x.length() {
        if !alike(x[i], y[i]) {
          return false
        }
      }
      true
    }
    (Object(x), Object(y)) => {
      if x.length() != y.length() {
        return false
      }
      for name, held in x {
        match y.get(name) {
          Some(other) => if !alike(held, other) { return false }
          None => return false
        }
      }
      true
    }
    _ => false
  }
}

///|
fn compare(a : Json?, op : Op, b : Json?) -> Bool {
  match (a, b) {
    (None, None) => op == Eq
    (Some(left), Some(right)) =>
      match op {
        Eq => alike(left, right)
        Ne => !alike(left, right)
        Lt => less(left, right)
        Le => less(left, right) || alike(left, right)
        Gt => less(right, left)
        Ge => less(right, left) || alike(left, right)
      }
    _ => op == Ne
  }
}

///|
fn less(a : Json, b : Json) -> Bool {
  match order(a, b) {
    Some(d) => d < 0
    None => false
  }
}

///|
fn order(a : Json, b : Json) -> Int32? {
  match (a, b) {
    (Number(x, ..), Number(y, ..)) =>
      Some(if x < y { -1 } else if x > y { 1 } else { 0 })
    (String(x), String(y)) => Some(compare_text(x[:], y[:]))
    _ => None
  }
}

///|
fn compare_text(a : StringView, b : StringView) -> Int32 {
  let left = a.to_array()
  let right = b.to_array()
  let mut i = 0
  while i < left.length() && i < right.length() {
    let x = left[i].to_int()
    let y = right[i].to_int()
    if x != y {
      return x - y
    }
    i += 1
  }
  left.length() - right.length()
}
