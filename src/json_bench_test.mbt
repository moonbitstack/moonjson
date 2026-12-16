// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Flavor::resolve arbitrates overrides via @moonknob.Merge" {
  let f1 = @moonjson.Flavor::resolve(
    flavor=@moonjson.commented,
    comments=false,
    wins=Extra,
  )
  assert_eq(f1.comments, false)
  assert_eq(f1.trailing_commas, true)
  let f2 = @moonjson.Flavor::resolve(
    flavor=@moonjson.commented,
    comments=false,
    wins=Base,
  )
  assert_eq(f2.comments, true)
}

///|
test "bench @json.loads and @json.dumps" (b : @bench.T) {
  let src = "{\"host\":\"localhost\",\"port\":8080,\"tags\":[\"a\",\"b\",\"c\"]}"
  b.bench(fn() {
    let v = @json.loads(src[:]) catch { _ => abort("bad json") }
    b.keep(@json.dumps(v))
  })
}
