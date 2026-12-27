// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
struct CustomTagCodec {
  tag : UInt64
}

///|
impl @ext.ExtensionCodec for CustomTagCodec with fn encode_ext(self, tag, inner) {
  if tag == self.tag {
    match inner {
      String(s) =>
        Some(Json::object(Map::from_array([("$custom99", Json::string(s))])))
      _ => None
    }
  } else {
    None
  }
}

///|
impl @ext.ExtensionCodec for CustomTagCodec with fn decode_ext(self, json) {
  match json {
    Object(m) =>
      if m.length() == 1 {
        match m.get("$custom99") {
          Some(String(s)) => Some((self.tag, @ext.ExtValue::String(s)))
          _ => None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
test "ext roundtrips built-in markers and custom ExtensionCodec" {
  let orig : @ext.ExtValue = Object([
    ("id", ObjectId("507f1f77bcf86cd799439011")),
    ("raw", Bytes(b"\xDE\xAD\xBE\xEF")),
    ("ts", Timestamp(1700000000L)),
    ("dec", Decimal("12.3400")),
    ("tag", Tagged(99UL, String("hello"))),
  ])
  let codec = CustomTagCodec::{ tag: 99UL, }
  let wire = @ext.to_json(orig, codec~)
  let back = @ext.from_json(wire, codec~)
  assert_eq(back, orig)
}
