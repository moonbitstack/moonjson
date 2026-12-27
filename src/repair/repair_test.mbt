// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "repair closes fenced and truncated JSON prefixes" {
  let fenced = "```json\n{\"name\": \"moon\", \"ok\": tr"
  assert_eq(
    @repair.repair_text(fenced[:]),
    "{\"name\": \"moon\", \"ok\": true}",
  )
  let val = @repair.repair(fenced[:])
  assert_eq(@moonjson.dumps(val), "{\"name\":\"moon\",\"ok\":true}")
  let dangling = "{\"a\": 1, \"b\":"
  assert_eq(
    @moonjson.dumps(@repair.repair(dangling[:])),
    "{\"a\":1,\"b\":null}",
  )
  let key_only = "{\"a\": 1, \"b\""
  assert_eq(
    @moonjson.dumps(@repair.repair(key_only[:])),
    "{\"a\":1,\"b\":null}",
  )
}

///|
test "PartialParser produces valid snapshots for every byte prefix" {
  let full = "{\"a\":[1,2],\"b\":\"hi\",\"c\":true,\"d\":null}"
  let expected = @moonjson.loads(full[:])
  let parser = @repair.PartialParser::new()
  for i in 0..<full.length() {
    let step = parser.feed(full[i:i + 1]) catch {
      e =>
        abort(
          "prefix " +
          full[0:i + 1].to_owned() +
          " -> " +
          @repair.repair_text(full[0:i + 1]) +
          " err=" +
          e.message(),
        )
    }
    if i == full.length() - 1 {
      assert_true(step.complete)
      assert_eq(step.snapshot, expected)
    }
  }
  assert_eq(parser.finish().snapshot, expected)
}
