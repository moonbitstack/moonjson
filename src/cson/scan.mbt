// CSON — CoffeeScript Object Notation: https://github.com/bevry/cson
// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct Line {
  indent : Int32
  content : StringView
  line_no : Int32
}

///|
fn to_lines(text : String) -> Array[Line] raise @moonjson.Refused {
  let phys0 = split_newline(text)
  let phys : Array[StringView] = []
  for p in phys0 {
    phys.push(strip_cr(p))
  }
  let out : Array[Line] = []
  let n = phys.length()
  let mut i = 0
  while i < n {
    let (line, next) = scan_one(phys, i)
    match line {
      Some(l) => out.push(l)
      None => ()
    }
    i = next
  }
  split_array_elements(out)
}

///|
fn scan_one(
  phys : Array[StringView],
  i : Int32,
) -> (Line?, Int32) raise @moonjson.Refused {
  let n = phys.length()
  let first_line = phys[i]
  let indent = count_spaces(first_line)
  let rest = first_line[indent:]
  let (prefix, quote, bco) = scan_rest(rest)
  let content = StringBuilder()
  content.write_string(prefix)
  let mut idx = i + 1
  if quote != 0 {
    let op_start = prefix.length()
    let opener = rest[op_start:op_start + 3]
    content.write_view(opener)
    let remainder = rest[op_start + 3:]
    let mut closed = false
    match remainder.find(opener) {
      Some(k) => {
        content.write_view(remainder[0:k])
        content.write_view(opener)
        closed = true
        idx = i + 1
      }
      None => {
        content.write_view(remainder)
        content.write_char(Int32::unsafe_to_char(0x0A))
        idx = i + 1
        while idx < n && !closed {
          let piece = phys[idx]
          match piece.find(opener) {
            Some(k2) => {
              content.write_view(piece[0:k2])
              content.write_view(opener)
              closed = true
              idx = idx + 1
            }
            None => {
              content.write_view(piece)
              content.write_char(Int32::unsafe_to_char(0x0A))
              idx = idx + 1
            }
          }
        }
      }
    }
    if !closed {
      raise @moonjson.Truncated(@moonjson.At::{ at: 0, line: 1, column: 1, })
    }
  } else if bco {
    let piece = rest[prefix.length() + 3:]
    let mut closed = false
    match piece.find("###") {
      Some(k) => {
        let after = piece[k + 3:]
        let (mp, _, _) = scan_rest(after)
        content.write_string(mp)
        closed = true
        idx = i + 1
      }
      None => {
        idx = i + 1
        while idx < n && !closed {
          let pc = phys[idx]
          match pc.find("###") {
            Some(k2) => {
              let after = pc[k2 + 3:]
              let (mp, _, _) = scan_rest(after)
              content.write_string(mp)
              closed = true
              idx = idx + 1
            }
            None => idx = idx + 1
          }
        }
      }
    }
  }
  let text = content.to_string()
  if text.length() == 0 {
    (None, idx)
  } else {
    (Some(Line::{ indent, content: text, line_no: i + 1, }), idx)
  }
}

///|
fn scan_rest(rest : StringView) -> (String, Int32, Bool) {
  let n = rest.length()
  let sb = StringBuilder()
  let mut j = 0
  let mut in_str = 0
  while j < n {
    let c = rest.at(j).to_int()
    if in_str != 0 {
      sb.write_char(Int32::unsafe_to_char(c))
      if c == 0x5C {
        j = j + 1
        if j < n {
          sb.write_char(Int32::unsafe_to_char(rest.at(j).to_int()))
          j = j + 1
        }
        continue
      }
      if c == in_str {
        in_str = 0
      }
      j = j + 1
      continue
    }
    if c == 0x22 || c == 0x27 {
      if c == 0x27 &&
        j + 2 < n &&
        rest.at(j + 1).to_int() == 0x27 &&
        rest.at(j + 2).to_int() == 0x27 {
        return (sb.to_string(), 0x27, false)
      }
      if c == 0x22 &&
        j + 2 < n &&
        rest.at(j + 1).to_int() == 0x22 &&
        rest.at(j + 2).to_int() == 0x22 {
        return (sb.to_string(), 0x22, false)
      }
      in_str = c
      sb.write_char(Int32::unsafe_to_char(c))
      j = j + 1
      continue
    }
    if c == 0x23 {
      if j + 2 < n &&
        rest.at(j + 1).to_int() == 0x23 &&
        rest.at(j + 2).to_int() == 0x23 {
        return (sb.to_string(), 0, true)
      }
      return (sb.to_string(), 0, false)
    }
    sb.write_char(Int32::unsafe_to_char(c))
    j = j + 1
  }
  (sb.to_string(), 0, false)
}

///|
fn split_array_elements(lines : Array[Line]) -> Array[Line] {
  let out : Array[Line] = []
  for line in lines {
    if begins_with(line.content, "- ") {
      let raw = line.content[2:]
      let is_block = begins_with(raw, "'''") || begins_with(raw, "\"\"\"")
      if !is_block && has_top_level_colon(raw) {
        out.push(Line::{
          indent: line.indent,
          content: "- ",
          line_no: line.line_no,
        })
        out.push(Line::{
          indent: line.indent + 2,
          content: raw,
          line_no: line.line_no,
        })
      } else {
        out.push(line)
      }
    } else {
      out.push(line)
    }
  }
  out
}
