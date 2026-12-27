// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn count_spaces(s : StringView) -> Int32 {
  let n = s.length()
  let mut k = 0
  while k < n && s.at(k).to_int() == 0x20 {
    k = k + 1
  }
  k
}

///|
fn strip_cr(s : StringView) -> StringView {
  let n = s.length()
  if n > 0 && s.at(n - 1).to_int() == 0x0D {
    s[0:n - 1]
  } else {
    s
  }
}

///|
fn split_newline(s : String) -> Array[StringView] {
  let res : Array[StringView] = []
  let n = s.length()
  let mut start = 0
  let mut i = 0
  while i < n {
    if s.at(i).to_int() == 0x0A {
      res.push(s[start:i])
      i = i + 1
      start = i
    } else {
      i = i + 1
    }
  }
  if start < n {
    res.push(s[start:n])
  }
  res
}

///|
fn has_top_level_colon(s : StringView) -> Bool {
  let n = s.length()
  let mut j = 0
  let mut in_str = 0
  while j < n {
    let c = s.at(j).to_int()
    if in_str != 0 {
      if c == 0x5C {
        j = j + 1
        if j < n {
          j = j + 1
        } else {
          break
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
      in_str = c
      j = j + 1
      continue
    }
    if c == 0x3A {
      return true
    }
    j = j + 1
  }
  false
}

///|
fn index_of_from(s : StringView, sub : String, start : Int32) -> Int32? {
  let n = s.length()
  let m = sub.length()
  if m == 0 {
    return Some(start)
  }
  let mut i = start
  while i + m <= n {
    let mut ok = true
    let mut k = 0
    while k < m {
      if s.at(i + k).to_int() != sub.at(k).to_int() {
        ok = false
        break
      }
      k = k + 1
    }
    if ok {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
fn split_on(s : StringView, ch : Int32) -> Array[StringView] {
  let res : Array[StringView] = []
  let n = s.length()
  let mut start = 0
  let mut i = 0
  while i < n {
    if s.at(i).to_int() == ch {
      res.push(s[start:i])
      i = i + 1
      start = i
    } else {
      i = i + 1
    }
  }
  res.push(s[start:n])
  res
}

///|
fn min_indent(parts : Array[StringView]) -> Int32 {
  let mut m = -1
  for p in parts {
    if p.length() == 0 {
      continue
    }
    let mut k = 0
    while k < p.length() && p.at(k).to_int() == 0x20 {
      k = k + 1
    }
    m = if m < 0 { k } else if k < m { k } else { m }
  }
  m
}

///|
fn remove_leading(p : StringView, k : Int32) -> StringView {
  let mut j = 0
  while j < k && j < p.length() && p.at(j).to_int() == 0x20 {
    j = j + 1
  }
  p[j:]
}

///|
fn join_str(arr : Array[StringView], sep : String) -> String {
  let sb = StringBuilder()
  let n = arr.length()
  for i in 0..<n {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_view(arr[i])
  }
  sb.to_string()
}

///|
fn rstrip(s : StringView) -> String {
  let n = s.length()
  let mut end = n
  while end > 0 {
    let c = s.at(end - 1).to_int()
    if c == 0x20 || c == 0x09 {
      end = end - 1
    } else {
      break
    }
  }
  s[0:end].to_owned()
}

///|
fn trim_leading_spaces(s : StringView) -> String {
  let n = s.length()
  let mut j = 0
  while j < n && (s.at(j).to_int() == 0x20 || s.at(j).to_int() == 0x09) {
    j = j + 1
  }
  s[j:].to_owned()
}

///|
fn trim_trailing_spaces(s : StringView) -> String {
  rstrip(s)
}

///|
fn begins_with(s : StringView, p : String) -> Bool {
  let m = p.length()
  if s.length() < m {
    return false
  }
  let mut k = 0
  while k < m {
    if s.at(k).to_int() != p.at(k).to_int() {
      return false
    }
    k = k + 1
  }
  true
}

///|
fn ends_with(s : StringView, p : String) -> Bool {
  let m = p.length()
  let n = s.length()
  if n < m {
    return false
  }
  let mut k = 0
  while k < m {
    if s.at(n - m + k).to_int() != p.at(k).to_int() {
      return false
    }
    k = k + 1
  }
  true
}

///|
fn hex_value(c : Int32) -> Int32 {
  if c >= 0x30 && c <= 0x39 {
    c - 0x30
  } else if c >= 0x41 && c <= 0x46 {
    c - 0x41 + 10
  } else if c >= 0x61 && c <= 0x66 {
    c - 0x61 + 10
  } else {
    -1
  }
}
