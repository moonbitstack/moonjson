// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv enum Node {
  Empty
  Char(Int32)
  Any
  Class(Bool, Array[(Int32, Int32)], Int32)
  Begin
  End
  Then(Array[Node])
  Either(Array[Node])
  Repeat(Node, Int32, Int32)
}

///|
let repeat_limit : Int32 = 1000

///|
priv struct Regexp {
  node : Node
}

///|
fn pattern_of(pattern : StringView) -> Regexp raise @moonjson.Refused {
  let p : Parser = { src: pattern, i: 0, }
  let node = p.alternation()
  if p.i < pattern.length() {
    raise @moonjson.Syntax(path=pattern.to_owned(), at=p.i)
  }
  { node, }
}

///|
/// Whether the I-Regexp pattern (RFC 9485) matches the whole of the text.
pub fn matches(
  pattern : StringView,
  text : StringView,
) -> Bool raise @moonjson.Refused {
  let regexp = pattern_of(pattern)
  let chars = text.to_array()
  let end = chars.length()
  run(regexp.node, chars, 0, fn(k) { k == end })
}

///|
/// Whether the I-Regexp pattern (RFC 9485) matches any part of the text.
pub fn finds(
  pattern : StringView,
  text : StringView,
) -> Bool raise @moonjson.Refused {
  let regexp = pattern_of(pattern)
  let chars = text.to_array()
  let mut start = 0
  while start <= chars.length() {
    if run(regexp.node, chars, start, fn(_) { true }) {
      return true
    }
    start += 1
  }
  false
}

///|
fn run(
  node : Node,
  chars : Array[Char],
  at : Int32,
  next : (Int32) -> Bool,
) -> Bool {
  match node {
    Empty => next(at)
    Char(c) => at < chars.length() && chars[at].to_int() == c && next(at + 1)
    Any =>
      at < chars.length() && !is_line_end(chars[at].to_int()) && next(at + 1)
    Class(negated, ranges, mask) => {
      if at >= chars.length() {
        return false
      }
      let c = chars[at].to_int()
      let mut inside = mask != 0 && (mask & category_of(chars[at])) != 0
      if !inside {
        for range in ranges {
          if c >= range.0 && c <= range.1 {
            inside = true
          }
        }
      }
      inside != negated && next(at + 1)
    }
    Begin => at == 0 && next(at)
    End => at == chars.length() && next(at)
    Then(nodes) => step(nodes, 0, chars, at, next)
    Either(branches) => {
      let mut matched = false
      for branch in branches {
        if run(branch, chars, at, next) {
          matched = true
        }
      }
      matched
    }
    Repeat(inner, least, most) => repeat(inner, least, most, 0, chars, at, next)
  }
}

///|
fn step(
  nodes : Array[Node],
  index : Int32,
  chars : Array[Char],
  at : Int32,
  next : (Int32) -> Bool,
) -> Bool {
  if index == nodes.length() {
    return next(at)
  }
  run(nodes[index], chars, at, fn(end) {
    step(nodes, index + 1, chars, end, next)
  })
}

///|
fn repeat(
  inner : Node,
  least : Int32,
  most : Int32,
  count : Int32,
  chars : Array[Char],
  at : Int32,
  next : (Int32) -> Bool,
) -> Bool {
  if count < least {
    return run(inner, chars, at, fn(end) {
      end != at && repeat(inner, least, most, count + 1, chars, end, next)
    })
  }
  if count == most {
    return next(at)
  }
  run(inner, chars, at, fn(end) {
    end != at && repeat(inner, least, most, count + 1, chars, end, next)
  }) ||
  next(at)
}

///|
fn is_line_end(c : Int32) -> Bool {
  c == 0x0A || c == 0x0D
}

///|
let lu : Int32 = 1 << 0

///|
let ll : Int32 = 1 << 1

///|
let lt : Int32 = 1 << 2

///|
let lm : Int32 = 1 << 3

///|
let lo : Int32 = 1 << 4

///|
let mn : Int32 = 1 << 5

///|
let mc : Int32 = 1 << 6

///|
let me : Int32 = 1 << 7

///|
let nd : Int32 = 1 << 8

///|
let nl : Int32 = 1 << 9

///|
let no : Int32 = 1 << 10

///|
let pc : Int32 = 1 << 11

///|
let pd : Int32 = 1 << 12

///|
let ps : Int32 = 1 << 13

///|
let pe : Int32 = 1 << 14

///|
let pi : Int32 = 1 << 15

///|
let pf : Int32 = 1 << 16

///|
let po : Int32 = 1 << 17

///|
let sm : Int32 = 1 << 18

///|
let sc : Int32 = 1 << 19

///|
let sk : Int32 = 1 << 20

///|
let so : Int32 = 1 << 21

///|
let zs : Int32 = 1 << 22

///|
let zl : Int32 = 1 << 23

///|
let zp : Int32 = 1 << 24

///|
let cc : Int32 = 1 << 25

///|
let cf : Int32 = 1 << 26

///|
let co : Int32 = 1 << 27

///|
let cs : Int32 = 1 << 28

///|
let cn : Int32 = 1 << 29

///|
let every : Int32 = (1 << 30) - 1

///|
fn category_of(c : Char) -> Int32 {
  match @moonucd.category(c) {
    Lu => lu
    Ll => ll
    Lt => lt
    Lm => lm
    Lo => lo
    Mn => mn
    Mc => mc
    Me => me
    Nd => nd
    Nl => nl
    No => no
    Pc => pc
    Pd => pd
    Ps => ps
    Pe => pe
    Pi => pi
    Pf => pf
    Po => po
    Sm => sm
    Sc => sc
    Sk => sk
    So => so
    Zs => zs
    Zl => zl
    Zp => zp
    Cc => cc
    Cf => cf
    Cs => cs
    Co => co
    Cn => cn
  }
}

///|
fn category_mask(name : StringView) -> Int32? {
  match name {
    "L" => Some(lu | ll | lt | lm | lo)
    "M" => Some(mn | mc | me)
    "N" => Some(nd | nl | no)
    "P" => Some(pc | pd | ps | pe | pi | pf | po)
    "S" => Some(sm | sc | sk | so)
    "Z" => Some(zs | zl | zp)
    "C" => Some(cc | cf | co | cs | cn)
    "Lu" => Some(lu)
    "Ll" => Some(ll)
    "Lt" => Some(lt)
    "Lm" => Some(lm)
    "Lo" => Some(lo)
    "Mn" => Some(mn)
    "Mc" => Some(mc)
    "Me" => Some(me)
    "Nd" => Some(nd)
    "Nl" => Some(nl)
    "No" => Some(no)
    "Pc" => Some(pc)
    "Pd" => Some(pd)
    "Ps" => Some(ps)
    "Pe" => Some(pe)
    "Pi" => Some(pi)
    "Pf" => Some(pf)
    "Po" => Some(po)
    "Sm" => Some(sm)
    "Sc" => Some(sc)
    "Sk" => Some(sk)
    "So" => Some(so)
    "Zs" => Some(zs)
    "Zl" => Some(zl)
    "Zp" => Some(zp)
    "Cc" => Some(cc)
    "Cf" => Some(cf)
    "Co" => Some(co)
    "Cs" => Some(cs)
    "Cn" => Some(cn)
    _ => None
  }
}
