// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "lens primitive and container extractors handle valid and invalid inputs" {
  let doc = @moonjson.loads(
    (
      #|{"s":"ok","i":42,"f":3.5,"big":9000000000,"b":true,"n":null,"arr":[10,20],"obj":{"k":"v"}}
    ),
    @moonjson.strict,
  )
  assert_eq(@moonjson.get_string(doc, "s"), Some("ok"))
  assert_eq(@moonjson.get_int(doc, "i"), Some(42))
  assert_eq(@moonjson.get_int(doc, "f"), None)
  assert_eq(@moonjson.get_int(doc, "big"), None)
  assert_eq(@moonjson.get_int64(doc, "big"), Some(9000000000L))
  assert_eq(@moonjson.get_double(doc, "f"), Some(3.5))
  assert_eq(@moonjson.get_bool(doc, "b"), Some(true))
  assert_eq(@moonjson.get_string(doc, "n"), None)
  assert_eq(@moonjson.get_string(doc, "missing"), None)
  assert_eq(@moonjson.get_array(doc, "arr").map(xs => xs.length()), Some(2))
  assert_eq(
    @moonjson.get_object(doc, "obj").bind(m => m.get("k")),
    Some(Json::string("v")),
  )

  assert_eq(
    @moonjson.field(doc, "arr")
    .bind(a => @moonjson.index(a, 1))
    .bind(@moonjson.as_int),
    Some(20),
  )
  assert_eq(@moonjson.field(doc, "arr").bind(a => @moonjson.index(a, -1)), None)
  assert_eq(@moonjson.field(doc, "arr").bind(a => @moonjson.index(a, 5)), None)
  assert_eq(
    @moonjson.dig(doc, ["obj", "k"]).bind(@moonjson.as_string),
    Some("v"),
  )
  assert_eq(@moonjson.dig(doc, ["obj", "nope"]), None)
  assert_eq(@moonjson.dig(Json::string("not-obj"), ["k"]), None)
}

///|
test "lens require_* extractors succeed or raise typed Refused" {
  let doc = @moonjson.loads(
    (
      #|{"name":"moon","count":3,"total":10000000000,"ratio":0.25,"ok":false,"items":[1],"meta":{"a":1}}
    ),
    @moonjson.strict,
  )
  assert_eq(@moonjson.require_string(doc, "name"), "moon")
  assert_eq(@moonjson.require_int(doc, "count"), 3)
  assert_eq(@moonjson.require_int64(doc, "total"), 10000000000L)
  assert_eq(@moonjson.require_double(doc, "ratio"), 0.25)
  assert_eq(@moonjson.require_bool(doc, "ok"), false)
  assert_eq(@moonjson.require_array(doc, "items").length(), 1)
  assert_eq(@moonjson.require_object(doc, "meta").contains("a"), true)

  let missing = try {
    ignore(@moonjson.require_string(doc, "absent"))
    false
  } catch {
    Missing(token="absent", ..) => true
    _ => false
  }
  assert_true(missing)

  let not_obj = try {
    ignore(@moonjson.require_field(Json::array([]), "x"))
    false
  } catch {
    NotContainer(token="x", ..) => true
    _ => false
  }
  assert_true(not_obj)

  let bad_type = try {
    ignore(@moonjson.require_int(doc, "ratio"))
    false
  } catch {
    Bad(..) => true
    _ => false
  }
  assert_true(bad_type)

  // Concise aliases and default-fallback extractors
  assert_eq(@moonjson.get_str(doc, "name"), Some("moon"))
  assert_eq(@moonjson.get_arr(doc, "items").map(xs => xs.length()), Some(1))
  assert_eq(
    @moonjson.get_obj(doc, "meta").map(m => m.contains("a")),
    Some(true),
  )
  assert_eq(@moonjson.get_str_or(doc, "name", "fb"), "moon")
  assert_eq(@moonjson.get_str_or(doc, "absent", "fb"), "fb")
  assert_eq(@moonjson.get_int_or(doc, "count", 99), 3)
  assert_eq(@moonjson.get_int_or(doc, "absent", 99), 99)
  assert_eq(@moonjson.get_int64_or(doc, "total", 0L), 10000000000L)
  assert_eq(@moonjson.get_double_or(doc, "ratio", 1.0), 0.25)
  assert_eq(@moonjson.get_bool_or(doc, "ok", true), false)
  assert_eq(@moonjson.get_bool_or(doc, "absent", true), true)
  assert_eq(@moonjson.req_str(doc, "name"), "moon")
  assert_eq(@moonjson.req_int(doc, "count"), 3)
  assert_eq(@moonjson.req_int64(doc, "total"), 10000000000L)
  assert_eq(@moonjson.req_double(doc, "ratio"), 0.25)
  assert_eq(@moonjson.req_bool(doc, "ok"), false)
  assert_eq(@moonjson.req_arr(doc, "items").length(), 1)
  assert_eq(@moonjson.req_obj(doc, "meta").contains("a"), true)
}
