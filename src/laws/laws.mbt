///|
/// Clamp a JSON container nesting depth to `[0, 1024]`.
pub fn clamp_nest_depth(
  depth : Int32,
) -> Int32 where {
  proof_ensure: r => valid_nest_depth(r),
} {
  if depth < 0 {
    0
  } else if depth > 1024 {
    1024
  } else {
    depth
  }
}

///|
/// Compute the remaining input bytes from `pos` to `len`.
pub fn remaining_input_bytes(
  pos : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: pos >= 0 && len >= 0 && pos <= len,
  proof_ensure: r => r >= 0 && pos + r == len,
} {
  len - pos
}

///|
/// Verify that an array index lies strictly within `[0, len)`.
pub fn valid_array_index(
  idx : Int32,
  len : Int32,
) -> Bool where {
  proof_require: len >= 1 && idx >= 0 && idx < len,
  proof_ensure: r => r,
} {
  len >= 1 && idx >= 0 && idx < len
}

///|
/// RFC 6901 `~0`/`~1` escaping never shrinks token length and stays bounded by `2 * len`.
pub fn pointer_escape_len_mono(
  raw_len : Int32,
  special_count : Int32,
) -> Int32 where {
  proof_require: raw_len >= 0 &&
  raw_len <= 1073741823 &&
  special_count >= 0 &&
  special_count <= raw_len,
  proof_ensure: r => r >= raw_len && r <= raw_len + raw_len,
} {
  raw_len + special_count
}

///|
/// JCS UTF-16 code-unit order is antisymmetric: comparing `(a, b)` negates `(b, a)`.
pub fn jcs_order_antisym(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: a >= 0 && a <= 65535 && b >= 0 && b <= 65535,
  proof_ensure: r => r,
} {
  let ab = if a < b { -1 } else if a > b { 1 } else { 0 }
  let ba = if b < a { -1 } else if b > a { 1 } else { 0 }
  ab + ba == 0
}

///|
/// Closing steps required by `PartialParser` never exceed the open container stack depth.
pub fn repair_close_bounded(
  open_depth : Int32,
  max_depth : Int32,
) -> Int32 where {
  proof_require: open_depth >= 0 && max_depth >= 0 && open_depth <= max_depth,
  proof_ensure: r => r >= 0 && r <= max_depth,
} {
  if open_depth <= max_depth {
    open_depth
  } else {
    max_depth
  }
}
