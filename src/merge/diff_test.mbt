// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "merge.diff roundtrips objects" {
  let a = @json.loads("{\"a\":\"b\",\"c\":{\"d\":\"e\",\"f\":\"g\"}}")
  let b = @json.loads("{\"a\":\"z\",\"c\":{\"f\":\"g\"}}")
  let p = @merge.diff(a, b)
  assert_eq(@merge.merge(a, p), b)
}
