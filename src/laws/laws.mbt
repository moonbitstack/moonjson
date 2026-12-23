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
