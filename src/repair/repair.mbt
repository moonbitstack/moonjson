// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Repair a possibly truncated or fenced JSON snippet into a valid `Json` tree.
/// Handles optional Markdown code fences (` ```json ... ``` `), dangling
/// quotes/escapes, partial literals (`tr`, `fal`, `nu`), trailing commas,
/// incomplete object keys/colons, and unclosed brackets/braces.
pub fn repair(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> Json raise @moonjson.Refused {
  let fixed = repair_text(input)
  @moonjson.loads(fixed[:], flavor~)
}

///|
/// Deterministically close a partial JSON prefix into syntactically valid JSON.
pub fn repair_text(input : StringView) -> String {
  let stripped = strip_fence(input)
  let trimmed = trim_start(stripped)
  if trimmed.length() == 0 {
    return "null"
  }
  let out = StringBuilder()
  let stack : Array[Char] = []
  let mut in_str = false
  let mut escape = false
  let mut hex_need = 0
  let n = trimmed.length()
  let mut i = 0
  while i < n {
    let ch = trimmed.at(i).to_int()
    if in_str {
      if escape {
        if ch == 0x75 {
          out.write_char('u')
          hex_need = 4
        } else {
          out.write_char(ch.unsafe_to_char())
        }
        escape = false
      } else if hex_need > 0 {
        if is_hex(ch) {
          out.write_char(ch.unsafe_to_char())
          hex_need -= 1
        } else {
          for _ in 0..<hex_need {
            out.write_char('0')
          }
          hex_need = 0
          continue
        }
      } else if ch == 0x5C {
        out.write_char('\\')
        escape = true
      } else if ch == 0x22 {
        out.write_char('"')
        in_str = false
      } else if ch == 0x0A {
        out.write_string("\\n")
      } else if ch == 0x0D {
        out.write_string("\\r")
      } else if ch == 0x09 {
        out.write_string("\\t")
      } else if ch < 0x20 {
        ()
      } else {
        out.write_char(ch.unsafe_to_char())
      }
    } else {
      match ch {
        0x22 => {
          out.write_char('"')
          in_str = true
        }
        0x7B => {
          out.write_char('{')
          stack.push('}')
        }
        0x5B => {
          out.write_char('[')
          stack.push(']')
        }
        0x7D | 0x5D => {
          let close = ch.unsafe_to_char()
          if stack.length() > 0 && stack[stack.length() - 1] == close {
            let _ = stack.pop()
            out.write_char(close)
          }
        }
        _ => out.write_char(ch.unsafe_to_char())
      }
    }
    i += 1
  }
  if in_str {
    if escape {
      out.write_char('\\')
    } else if hex_need > 0 {
      for _ in 0..<hex_need {
        out.write_char('0')
      }
    }
    out.write_char('"')
  }
  let mut buf = out.to_string()
  buf = trim_end_ws(buf)
  buf = complete_literal(buf)
  buf = fix_dangling_tail(buf, stack)
  let closer = StringBuilder()
  closer.write_string(buf)
  let mut k = stack.length() - 1
  while k >= 0 {
    closer.write_char(stack[k])
    k -= 1
  }
  closer.to_string()
}

///|
fn strip_fence(input : StringView) -> StringView {
  let s = trim_start(input)
  if s.length() >= 3 &&
    s.at(0).to_int() == 0x60 &&
    s.at(1).to_int() == 0x60 &&
    s.at(2).to_int() == 0x60 {
    let mut i = 3
    while i < s.length() && s.at(i).to_int() != 0x0A {
      i += 1
    }
    if i < s.length() {
      let body = s[i + 1:]
      let mut end = body.length()
      while end >= 3 {
        if body.at(end - 1).to_int() == 0x60 &&
          body.at(end - 2).to_int() == 0x60 &&
          body.at(end - 3).to_int() == 0x60 {
          return body[0:end - 3]
        }
        end -= 1
      }
      return body
    }
  }
  s
}

///|
fn trim_start(s : StringView) -> StringView {
  let mut i = 0
  while i < s.length() && is_ws(s.at(i).to_int()) {
    i += 1
  }
  s[i:]
}

///|
fn trim_end_ws(s : String) -> String {
  let mut end = s.length()
  while end > 0 && is_ws(s.at(end - 1).to_int()) {
    end -= 1
  }
  s[0:end].to_owned()
}

///|
fn is_ws(c : Int32) -> Bool {
  c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D
}

///|
fn is_hex(c : Int32) -> Bool {
  (c >= 0x30 && c <= 0x39) ||
  (c >= 0x61 && c <= 0x66) ||
  (c >= 0x41 && c <= 0x46)
}

///|
fn is_alpha(c : Int32) -> Bool {
  (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A)
}

///|
fn complete_literal(s : String) -> String {
  let n = s.length()
  if n == 0 {
    return "null"
  }
  let mut start = n
  while start > 0 && is_alpha(s.at(start - 1).to_int()) {
    start -= 1
  }
  if start == n {
    return s
  }
  if start > 0 && s.at(start - 1).to_int() == 0x22 {
    return s
  }
  let word = s[start:n].to_owned()
  let full = if word == "t" || word == "tr" || word == "tru" {
    "true"
  } else if word == "f" || word == "fa" || word == "fal" || word == "fals" {
    "false"
  } else if word == "n" || word == "nu" || word == "nul" {
    "null"
  } else {
    return s
  }
  s[0:start].to_owned() + full
}

///|
fn fix_dangling_tail(s : String, stack : Array[Char]) -> String {
  let mut buf = trim_end_ws(s)
  if buf.length() == 0 {
    return "null"
  }
  // Remove trailing comma before closing bracket/brace.
  while buf.length() > 0 && buf.at(buf.length() - 1).to_int() == 0x2C {
    buf = trim_end_ws(buf[0:buf.length() - 1].to_owned())
  }
  if buf.length() == 0 {
    return "null"
  }
  let last = buf.at(buf.length() - 1).to_int()
  // Dangling colon inside object: `{"a":` -> `{"a":null`
  if last == 0x3A {
    return buf + "null"
  }
  // Dangling bare `-` or exponent sign `1e` / `1e+` / `1e-` / `1.`
  let prev = if buf.length() >= 2 {
    buf.at(buf.length() - 2).to_int()
  } else {
    0
  }
  let prev_is_digit = prev >= 0x30 && prev <= 0x39
  if (last == 0x2E || last == 0x65 || last == 0x45) && prev_is_digit {
    return buf + "0"
  }
  if last == 0x2B || last == 0x2D {
    return buf + "0"
  }
  // Dangling object key without colon: `{"a"` or `{"a":1,"b"`
  if stack.length() > 0 && stack[stack.length() - 1] == '}' && last == 0x22 {
    if is_dangling_key(buf) {
      return buf + ":null"
    }
  }
  buf
}

///|
fn is_dangling_key(buf : String) -> Bool {
  // Walk backwards past the final quoted string to check the preceding char.
  let mut i = buf.length() - 2
  while i >= 0 {
    let c = buf.at(i).to_int()
    if c == 0x22 {
      let mut bs = 0
      let mut j = i - 1
      while j >= 0 && buf.at(j).to_int() == 0x5C {
        bs += 1
        j -= 1
      }
      if bs % 2 == 0 {
        i -= 1
        break
      }
    }
    i -= 1
  }
  while i >= 0 && is_ws(buf.at(i).to_int()) {
    i -= 1
  }
  if i < 0 {
    return false
  }
  let prev = buf.at(i).to_int()
  prev == 0x7B || prev == 0x2C
}
