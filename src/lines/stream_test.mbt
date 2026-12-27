// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "LineReader skips blanks and reports 1-based line numbers" {
  let reader = @lines.LineReader::new("{\"a\":1}\n\n{\"b\":2}\r\n"[:])
  assert_eq(reader.next().map(v => @moonjson.dumps(v)), Some("{\"a\":1}"))
  assert_eq(reader.line(), 1)
  assert_eq(reader.next().map(v => @moonjson.dumps(v)), Some("{\"b\":2}"))
  assert_eq(reader.line(), 3)
  assert_eq(reader.next(), None)

  let bad = @lines.LineReader::new("{\"a\":1}\n\n{\"bad\":}\n"[:])
  let _ = bad.next()
  let line_no = try {
    let _ = bad.next()
    0
  } catch {
    err =>
      match err.at() {
        Some(spot) => spot.line
        None => 0
      }
  }
  assert_eq(line_no, 3)
}
