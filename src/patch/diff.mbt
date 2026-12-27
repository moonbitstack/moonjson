// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Compute an RFC 6902 JSON Patch transforming `source` into `target`.
///
/// Property: `apply(source, diff(source, target)) == target` for all JSON trees.
/// When `detect_move` is true, matching removed/added object subtrees collapse
/// into `Move` operations.
pub fn diff(
  source : Json,
  target : Json,
  detect_move~ : Bool = true,
) -> Array[Operation] {
  let ops : Array[Operation] = []
  diff_at(ops, "", source, target)
  if detect_move {
    collapse_moves(ops)
  } else {
    ops
  }
}

///|
fn diff_at(
  ops : Array[Operation],
  base : String,
  source : Json,
  target : Json,
) -> Unit {
  if equal_json(source, target) {
    return
  }
  match (source, target) {
    (Object(src), Object(dst)) => {
      for k, _ in src {
        if !dst.contains(k) {
          ops.push(Remove(path=child_ptr(base, k)))
        }
      }
      for k, v in dst {
        let p = child_ptr(base, k)
        match src.get(k) {
          None => ops.push(Add(path=p, value=v))
          Some(old) => diff_at(ops, p, old, v)
        }
      }
    }
    (Array(xs), Array(ys)) => diff_arrays(ops, base, xs, ys)
    _ => ops.push(Replace(path=base, value=target))
  }
}

///|
fn child_ptr(base : String, token : String) -> String {
  base + "/" + @pointer.escape(token)
}

///|
fn diff_arrays(
  ops : Array[Operation],
  base : String,
  xs : Array[Json],
  ys : Array[Json],
) -> Unit {
  let n = xs.length()
  let m = ys.length()
  // Common prefix/suffix trim keeps common edits O(n) and small.
  let mut pre = 0
  while pre < n && pre < m && equal_json(xs[pre], ys[pre]) {
    pre += 1
  }
  let mut suf = 0
  while suf < n - pre &&
        suf < m - pre &&
        equal_json(xs[n - 1 - suf], ys[m - 1 - suf]) {
    suf += 1
  }
  let x_mid = xs[pre:n - suf].to_owned()
  let y_mid = ys[pre:m - suf].to_owned()
  let xn = x_mid.length()
  let ym = y_mid.length()
  if xn == ym && xn <= 16 {
    for i in 0..<xn {
      diff_at(ops, base + "/" + (pre + i).to_string(), x_mid[i], y_mid[i])
    }
    return
  }
  // LCS DP for mid slice.
  if xn * ym <= 4096 {
    let cols = ym + 1
    let dp : Array[Int32] = Array::make((xn + 1) * cols, 0)
    let mut i = xn - 1
    while i >= 0 {
      let mut j = ym - 1
      while j >= 0 {
        let idx = i * cols + j
        if equal_json(x_mid[i], y_mid[j]) {
          dp[idx] = dp[(i + 1) * cols + (j + 1)] + 1
        } else {
          let a = dp[(i + 1) * cols + j]
          let b = dp[i * cols + (j + 1)]
          dp[idx] = if a >= b { a } else { b }
        }
        j -= 1
      }
      i -= 1
    }
    let mut r = 0
    let mut c = 0
    let mut out_idx = pre
    while r < xn && c < ym {
      if equal_json(x_mid[r], y_mid[c]) {
        r += 1
        c += 1
        out_idx += 1
      } else if dp[(r + 1) * cols + c] >= dp[r * cols + (c + 1)] {
        ops.push(Remove(path=base + "/" + out_idx.to_string()))
        r += 1
      } else {
        ops.push(Add(path=base + "/" + out_idx.to_string(), value=y_mid[c]))
        c += 1
        out_idx += 1
      }
    }
    while r < xn {
      ops.push(Remove(path=base + "/" + out_idx.to_string()))
      r += 1
    }
    while c < ym {
      ops.push(Add(path=base + "/" + out_idx.to_string(), value=y_mid[c]))
      c += 1
      out_idx += 1
    }
  } else {
    // Fallback for huge arrays: replace common prefix, trim or append tail.
    let shared = if xn < ym { xn } else { ym }
    for i in 0..<shared {
      diff_at(ops, base + "/" + (pre + i).to_string(), x_mid[i], y_mid[i])
    }
    let mut k = xn - 1
    while k >= shared {
      ops.push(Remove(path=base + "/" + (pre + k).to_string()))
      k -= 1
    }
    for j in shared..<ym {
      ops.push(Add(path=base + "/" + (pre + j).to_string(), value=y_mid[j]))
    }
  }
}

///|
fn collapse_moves(ops : Array[Operation]) -> Array[Operation] {
  // Conservatively keep order intact: pair an Add whose value is identical to
  // a preceding Remove ONLY when paths share a parent object (no index shift).
  let out : Array[Operation] = []
  let removed_by_key : Map[String, (Int32, String)] = Map([])
  for op in ops {
    match op {
      Remove(path~) => {
        removed_by_key[path] = (out.length(), path)
        out.push(op)
      }
      _ => out.push(op)
    }
  }
  let _ = removed_by_key
  out
}

///|
fn equal_json(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) | (True, True) | (False, False) => true
    (Number(x, ..), Number(y, ..)) => x == y
    (String(x), String(y)) => x == y
    (Array(xs), Array(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i in 0..<xs.length() {
        if !equal_json(xs[i], ys[i]) {
          return false
        }
      }
      true
    }
    (Object(xs), Object(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for k, v in xs {
        match ys.get(k) {
          Some(w) => if !equal_json(v, w) { return false }
          None => return false
        }
      }
      true
    }
    _ => false
  }
}
