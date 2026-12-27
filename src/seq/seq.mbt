// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
let rs_byte : Byte = b'\x1E'

///|
let lf_byte : Byte = b'\x0A'

///|
/// Read all valid JSON records from an RFC 7464 byte sequence.
/// Truncated or malformed frames are skipped until the next `0x1E` RS byte.
pub fn load_all(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> Array[Result[Json, @moonjson.Refused]] {
  let reader = SeqReader::new(input, flavor~)
  let out : Array[Result[Json, @moonjson.Refused]] = []
  while true {
    match reader.next() {
      Some(item) => out.push(item)
      None => break
    }
  }
  out
}

///|
/// Read all valid JSON records from a string containing RFC 7464 text sequences.
pub fn loads_all(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> Array[Result[Json, @moonjson.Refused]] {
  load_all(@utf8.encode(input)[:], flavor~)
}

///|
/// Encode a slice of JSON values as RFC 7464 bytes (`0x1E <json> 0x0A`).
pub fn dump_all(
  values : ArrayView[Json],
  ascii~ : Bool = false,
  sort~ : Bool = false,
) -> Bytes {
  let writer = SeqWriter::new(ascii~, sort~)
  for value in values {
    writer.write(value)
  }
  writer.to_bytes()
}

///|
/// Encode a slice of JSON values as an RFC 7464 string.
pub fn dumps_all(
  values : ArrayView[Json],
  ascii~ : Bool = false,
  sort~ : Bool = false,
) -> String {
  let writer = SeqWriter::new(ascii~, sort~)
  for value in values {
    writer.write(value)
  }
  writer.to_string()
}

///|
/// Self-synchronizing RFC 7464 frame reader.
pub struct SeqReader {
  src : BytesView
  flavor : @moonjson.Flavor
  mut pos : Int32
  mut skipped : Int32
}

///|
pub fn SeqReader::new(
  input : BytesView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> SeqReader {
  { src: input, flavor, pos: 0, skipped: 0, }
}

///|
/// Number of malformed or truncated frames encountered so far.
pub fn SeqReader::skipped(self : SeqReader) -> Int32 {
  self.skipped
}

///|
/// Read the next RS-delimited record, returning `None` at end of input.
/// If a frame fails to decode, returns `Some(Err(refused))` and positions the
/// cursor at the next `0x1E` RS byte so subsequent records recover cleanly.
pub fn SeqReader::next(self : SeqReader) -> Result[Json, @moonjson.Refused]? {
  let n = self.src.length()
  while self.pos < n && self.src.at(self.pos) != rs_byte {
    self.pos += 1
  }
  if self.pos >= n {
    return None
  }
  while self.pos < n && self.src.at(self.pos) == rs_byte {
    self.pos += 1
  }
  let start = self.pos
  let mut end = start
  while end < n && self.src.at(end) != rs_byte {
    end += 1
  }
  self.pos = end
  let mut trim = end
  while trim > start &&
        (
          self.src.at(trim - 1) == lf_byte ||
          self.src.at(trim - 1) == b'\x0D' ||
          self.src.at(trim - 1) == b'\x20' ||
          self.src.at(trim - 1) == b'\x09'
        ) {
    trim -= 1
  }
  if trim == start {
    self.skipped += 1
    return Some(
      Err(@moonjson.Truncated({ at: start, line: 1, column: start + 1, })),
    )
  }
  let frame = self.src[start:trim]
  try @moonjson.load(frame, flavor=self.flavor, bom=false) catch {
    err => {
      self.skipped += 1
      Some(Err(err))
    }
  } noraise {
    val => Some(Ok(val))
  }
}

///|
/// Incremental RFC 7464 frame writer.
pub struct SeqWriter {
  buf : Buffer
  ascii : Bool
  sort : Bool
  mut count : Int32
}

///|
pub fn SeqWriter::new(ascii~ : Bool = false, sort~ : Bool = false) -> SeqWriter {
  { buf: Buffer(), ascii, sort, count: 0, }
}

///|
pub fn SeqWriter::write(self : SeqWriter, value : Json) -> Unit {
  self.buf.write_byte(rs_byte)
  self.buf.write_bytesview(
    @moonjson.dump(value, ascii=self.ascii, sort=self.sort)[:],
  )
  self.buf.write_byte(lf_byte)
  self.count += 1
}

///|
pub fn SeqWriter::count(self : SeqWriter) -> Int32 {
  self.count
}

///|
pub fn SeqWriter::to_bytes(self : SeqWriter) -> Bytes {
  self.buf.to_bytes()
}

///|
pub fn SeqWriter::to_string(self : SeqWriter) -> String {
  @utf8.decode(self.buf.to_bytes()[:]) catch {
    _ => ""
  }
}
