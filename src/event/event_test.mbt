// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "event pull, 1-byte chunk push, and tape pointer lookup match loads" {
  let text = "{\"store\":{\"name\":\"book\u{1F600}\",\"items\":[1,2,3],\"ok\":true}}"
  let bytes = @utf8.encode(text[:])
  let expected = @moonjson.load(bytes[:])

  // PullReader
  let pull = @event.PullReader::new(bytes[:])
  assert_eq(@event.to_json(pull.collect()[:]), expected)

  // ChunkParser fed 1 byte at a time across multi-byte UTF-8 boundaries.
  let push = @event.ChunkParser::new()
  for i in 0..<bytes.length() {
    let _ = push.feed(bytes[i:i + 1])
  }
  assert_eq(push.to_json(), expected)

  // Tape flat index lookup
  let tape = @event.Tape::build(bytes[:])
  assert_eq(tape.to_json(), expected)
  assert_eq(tape.at_pointer("/store/items/2"), Json::number(3.0, repr="3"))
  assert_eq(tape.at_pointer("/store/ok"), Json::boolean(true))
}
