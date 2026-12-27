// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "seq roundtrips records and recovers from corrupt frames" {
  let values : Array[Json] = [
    @moonjson.loads("{\"a\":1}"),
    @moonjson.loads("[2,3]"),
    @moonjson.loads("\"ok\""),
  ]
  let encoded = @seq.dump_all(values[:])
  let decoded = @seq.load_all(encoded[:])
  assert_eq(decoded.length(), 3)
  assert_eq(decoded[0], Ok(values[0]))
  assert_eq(decoded[1], Ok(values[1]))
  assert_eq(decoded[2], Ok(values[2]))

  // Inject a truncated frame between two valid records.
  let buf = Buffer()
  buf.write_bytesview(@seq.dump_all([values[0]])[:])
  buf.write_byte(b'\x1E')
  buf.write_bytesview(b"{\"broken\":"[:])
  buf.write_byte(b'\x0A')
  buf.write_bytesview(@seq.dump_all([values[2]])[:])
  let reader = @seq.SeqReader::new(buf.to_bytes()[:])
  let r0 = reader.next()
  let r1 = reader.next()
  let r2 = reader.next()
  let r3 = reader.next()
  assert_eq(r0, Some(Ok(values[0])))
  assert_true(r1 is Some(Err(_)))
  assert_eq(r2, Some(Ok(values[2])))
  assert_eq(r3, None)
  assert_eq(reader.skipped(), 1)
}
