// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "edn parses elle-cli txn history and discard macro" {
  let src =
    #|;; Elle/Jepsen transaction record
    #|{:type :ok, :f :txn, #_[:ignored {:nested 1}] :value [[:r :x 1] [:w :y 2]]}
  let val = @edn.parse(src[:])
  let roundtrip = @edn.parse(@edn.format(val)[:])
  assert_eq(roundtrip, val)
  let json = @edn.loads(src[:])
  assert_eq(@moonjson.get_str(json, "type"), Some(":ok"))
  assert_eq(@moonjson.get_str(json, "f"), Some(":txn"))
  assert_eq(@moonjson.get_arr(json, "value").map(a => a.length()), Some(2))
}

///|
test "edn supports sets, lists, chars, BigInt, Decimal, and tags" {
  let src = "[42N 3.14M \\newline (1 2) #{:a :b} #inst \"2026-01-01T00:00:00Z\"]"
  let val = @edn.parse(src[:])
  assert_eq(@edn.parse(@edn.format(val)[:]), val)
  let round = @edn.dumps(
    Json::object(Map::from_array([("k", Json::string("v"))])),
  )
  assert_eq(round, "{\"k\" \"v\"}")
}
