// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "patch.diff roundtrips objects and arrays" {
  let a = @json.loads("{\"x\":1,\"y\":[1,2,3],\"z\":\"drop\"}")
  let b = @json.loads("{\"x\":2,\"y\":[1,4,3,5],\"w\":true}")
  let ops = @patch.diff(a, b)
  assert_eq(@patch.apply(a, ops), b)
}
