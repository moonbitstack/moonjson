// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Run a query against a document, answering the nodes it selects in document
/// order.
pub fn select(
  doc : Json,
  query : StringView,
) -> Array[Json] raise @moonjson.Refused {
  compile(query).select(doc)
}

///|
/// Run a query and return `(normalized_path, node)` pairs (RFC 9535 §2.7).
pub fn select_located(
  doc : Json,
  query : StringView,
) -> Array[(String, Json)] raise @moonjson.Refused {
  compile(query).select_located(doc)
}

///|
/// Run a compiled query against a document, answering the nodes it selects in
/// document order.
pub fn Path::select(self : Path, doc : Json) -> Array[Json] {
  let mut nodes : Array[Json] = [doc]
  for segment in self.segments {
    nodes = apply(nodes, segment, doc)
  }
  nodes
}

///|
/// Run a compiled query and return `(normalized_path, node)` pairs per
/// RFC 9535 §2.7 (e.g. `$['store']['book'][0]['title']`).
pub fn Path::select_located(self : Path, doc : Json) -> Array[(String, Json)] {
  let mut nodes : Array[(String, Json)] = [("$", doc)]
  for segment in self.segments {
    nodes = apply_located(nodes, segment, doc)
  }
  nodes
}

///|
fn format_norm_name(base : String, name : String) -> String {
  let out = StringBuilder()
  out.write_string(base)
  out.write_string("['")
  for ch in name {
    let code = ch.to_int()
    match code {
      0x08 => out.write_string("\\b")
      0x0C => out.write_string("\\f")
      0x0A => out.write_string("\\n")
      0x0D => out.write_string("\\r")
      0x09 => out.write_string("\\t")
      0x27 => out.write_string("\\'")
      0x5C => out.write_string("\\\\")
      _ =>
        if code < 0x20 {
          let hex = "0123456789abcdef"
          out.write_string("\\u00")
          out.write_char(hex[(code >> 4) & 0xF].unsafe_to_char())
          out.write_char(hex[code & 0xF].unsafe_to_char())
        } else {
          out.write_char(ch)
        }
    }
  }
  out.write_string("']")
  out.to_string()
}

///|
fn format_norm_index(base : String, idx : Int32) -> String {
  base + "[" + idx.to_string() + "]"
}

///|
fn apply(nodes : Array[Json], segment : Segment, root : Json) -> Array[Json] {
  let out : Array[Json] = []
  match segment {
    Child(selectors) =>
      for node in nodes {
        pick(out, node, selectors, root)
      }
    Descendant(selectors) =>
      for node in nodes {
        let all : Array[Json] = []
        descend(node, all)
        for each in all {
          pick(out, each, selectors, root)
        }
      }
  }
  out
}

///|
fn apply_located(
  nodes : Array[(String, Json)],
  segment : Segment,
  root : Json,
) -> Array[(String, Json)] {
  let out : Array[(String, Json)] = []
  match segment {
    Child(selectors) =>
      for pair in nodes {
        pick_located(out, pair.0, pair.1, selectors, root)
      }
    Descendant(selectors) =>
      for pair in nodes {
        let all : Array[(String, Json)] = []
        descend_located(pair.0, pair.1, all)
        for each in all {
          pick_located(out, each.0, each.1, selectors, root)
        }
      }
  }
  out
}

///|
fn descend(node : Json, out : Array[Json]) -> Unit {
  out.push(node)
  match node {
    Array(items) =>
      for item in items {
        descend(item, out)
      }
    Object(members) =>
      for _, held in members {
        descend(held, out)
      }
    _ => ()
  }
}

///|
fn descend_located(
  path : String,
  node : Json,
  out : Array[(String, Json)],
) -> Unit {
  out.push((path, node))
  match node {
    Array(items) =>
      for i, item in items {
        descend_located(format_norm_index(path, i), item, out)
      }
    Object(members) =>
      for k, held in members {
        descend_located(format_norm_name(path, k), held, out)
      }
    _ => ()
  }
}

///|
fn pick(
  out : Array[Json],
  node : Json,
  selectors : Array[Selector],
  root : Json,
) -> Unit {
  for selector in selectors {
    choose(out, node, selector, root)
  }
}

///|
fn pick_located(
  out : Array[(String, Json)],
  path : String,
  node : Json,
  selectors : Array[Selector],
  root : Json,
) -> Unit {
  for selector in selectors {
    choose_located(out, path, node, selector, root)
  }
}

///|
fn choose(
  out : Array[Json],
  node : Json,
  selector : Selector,
  root : Json,
) -> Unit {
  let loc : Array[(String, Json)] = []
  choose_located(loc, "$", node, selector, root)
  for pair in loc {
    out.push(pair.1)
  }
}

///|
fn choose_located(
  out : Array[(String, Json)],
  path : String,
  node : Json,
  selector : Selector,
  root : Json,
) -> Unit {
  match selector {
    Name(name) =>
      if node is Object(members) {
        if members.get(name) is Some(found) {
          out.push((format_norm_name(path, name), found))
        }
      }
    Index(index) =>
      if node is Array(items) {
        let length = items.length().to_int64()
        let at = if index < 0L { length + index } else { index }
        if at >= 0L && at < length {
          let idx = at.to_int()
          out.push((format_norm_index(path, idx), items[idx]))
        }
      }
    Wildcard =>
      match node {
        Array(items) =>
          for i, item in items {
            out.push((format_norm_index(path, i), item))
          }
        Object(members) =>
          for k, held in members {
            out.push((format_norm_name(path, k), held))
          }
        _ => ()
      }
    Slice(start~, end~, step~) =>
      if node is Array(items) {
        slice_located(out, path, items, start, end, step)
      }
    Filter(check) =>
      match node {
        Array(items) =>
          for i, item in items {
            if holds(check, item, root) {
              out.push((format_norm_index(path, i), item))
            }
          }
        Object(members) =>
          for k, held in members {
            if holds(check, held, root) {
              out.push((format_norm_name(path, k), held))
            }
          }
        _ => ()
      }
  }
}

///|
fn slice_located(
  out : Array[(String, Json)],
  path : String,
  items : Array[Json],
  start : Int64?,
  end : Int64?,
  step : Int64?,
) -> Unit {
  let length = items.length().to_int64()
  let by = match step {
    Some(n) => n
    None => 1L
  }
  if by == 0L {
    return
  }
  let count = fn(n : Int64) { if n < 0L { n + length } else { n } }
  if by > 0L {
    let lower = clamp(
      match start {
        Some(n) => count(n)
        None => 0L
      },
      0L,
      length,
    )
    let upper = clamp(
      match end {
        Some(n) => count(n)
        None => length
      },
      0L,
      length,
    )
    let mut i = lower
    while i < upper {
      let idx = i.to_int()
      out.push((format_norm_index(path, idx), items[idx]))
      i += by
    }
  } else {
    let upper = clamp(
      match start {
        Some(n) => count(n)
        None => length - 1L
      },
      -1L,
      length - 1L,
    )
    let lower = clamp(
      match end {
        Some(n) => count(n)
        None => -1L
      },
      -1L,
      length - 1L,
    )
    let mut i = upper
    while lower < i {
      let idx = i.to_int()
      out.push((format_norm_index(path, idx), items[idx]))
      i += by
    }
  }
}

///|
fn clamp(value : Int64, least : Int64, most : Int64) -> Int64 {
  if value < least {
    least
  } else if value > most {
    most
  } else {
    value
  }
}

///|
fn holds(check : Test, node : Json, root : Json) -> Bool {
  match check {
    Or(left, right) => holds(left, node, root) || holds(right, node, root)
    And(left, right) => holds(left, node, root) && holds(right, node, root)
    Not(inner) => !holds(inner, node, root)
    Exists(operand) => exists(operand, node, root)
    Compare(left, op, right) => {
      let a = value_of(left, node, root)
      let b = value_of(right, node, root)
      compare(a, op, b)
    }
  }
}

///|
fn exists(operand : Operand, node : Json, root : Json) -> Bool {
  match operand {
    Call(..) =>
      match value_of(operand, node, root) {
        Some(True) => true
        _ => false
      }
    Const(_) => false
    Nodes(..) => nodes_of(operand, node, root).length() > 0
  }
}

///|
fn nodes_of(operand : Operand, node : Json, doc_root : Json) -> Array[Json] {
  match operand {
    Nodes(root~, segments~) => {
      let mut nodes : Array[Json] = [if root { doc_root } else { node }]
      for segment in segments {
        nodes = apply(nodes, segment, doc_root)
      }
      nodes
    }
    _ => []
  }
}
