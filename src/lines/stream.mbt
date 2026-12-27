// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Constant-memory line-by-line NDJSON reader with 1-based line tracking.
pub struct LineReader {
  /// The input text being streamed.
  src : StringView
  /// Dialect and limit settings.
  flavor : @moonjson.Flavor
  /// Current cursor offset in code units.
  mut pos : Int32
  /// Current 1-based line number.
  mut line_no : Int32
}

///|
/// Construct a `LineReader` over `input`.
pub fn LineReader::new(
  input : StringView,
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> LineReader {
  { src: input, flavor, pos: 0, line_no: 0, }
}

///|
/// Current 1-based line number of the last line inspected.
pub fn LineReader::line(self : LineReader) -> Int32 {
  self.line_no
}

///|
/// Read the next non-blank JSON document, or `None` at end of input.
/// On parse error, the returned `Refused` position carries the 1-based line number.
pub fn LineReader::next(self : LineReader) -> Json? raise @moonjson.Refused {
  let n = self.src.length()
  while self.pos < n {
    let start = self.pos
    let mut i = start
    while i < n && self.src.at(i).to_int() != 0x0A {
      i += 1
    }
    let mut end = i
    if end > start && self.src.at(end - 1).to_int() == 0x0D {
      end -= 1
    }
    self.pos = if i < n { i + 1 } else { n }
    self.line_no += 1
    let line = self.src[start:end]
    if !line.is_blank() {
      let val = @moonjson.loads(line, flavor=self.flavor) catch {
        err => {
          let at = match err.at() {
            Some(spot) =>
              @moonjson.At::{
                at: start + spot.at,
                line: self.line_no,
                column: spot.column,
              }
            None => @moonjson.At::{ at: start, line: self.line_no, column: 1, }
          }
          match err {
            Unexpected(_, c) => raise @moonjson.Unexpected(at, c)
            Truncated(_) => raise @moonjson.Truncated(at)
            BadEscape(_) => raise @moonjson.BadEscape(at)
            BadNumber(_) => raise @moonjson.BadNumber(at)
            Trailing(_) => raise @moonjson.Trailing(at)
            TooDeep(_) => raise @moonjson.TooDeep(at)
            BadUtf8(_) => raise @moonjson.BadUtf8(at)
            Repeated(_, name) => raise @moonjson.Repeated(at, name)
            Exceeded(_, why) => raise @moonjson.Exceeded(at, why)
            other => raise other
          }
        }
      }
      return Some(val)
    }
  }
  None
}

///|
/// Incremental NDJSON writer emitting one compact JSON document per line.
pub struct LineWriter {
  /// Accumulated NDJSON output buffer.
  buf : StringBuilder
  /// Escape non-ASCII characters when true.
  ascii : Bool
  /// Sort object keys when true.
  sort : Bool
  /// Number of records written so far.
  mut count : Int32
}

///|
/// Construct a `LineWriter`.
pub fn LineWriter::new(
  ascii~ : Bool = false,
  sort~ : Bool = false,
) -> LineWriter {
  { buf: StringBuilder(), ascii, sort, count: 0, }
}

///|
/// Append one JSON record followed by a line feed.
pub fn LineWriter::write(self : LineWriter, value : Json) -> Unit {
  self.buf.write_string(
    @moonjson.dumps(value, ascii=self.ascii, sort=self.sort),
  )
  self.buf.write_char('\n')
  self.count += 1
}

///|
/// Number of records written so far.
pub fn LineWriter::count(self : LineWriter) -> Int32 {
  self.count
}

///|
/// Return the accumulated NDJSON text.
pub fn LineWriter::to_string(self : LineWriter) -> String {
  self.buf.to_string()
}

///|
/// Return the accumulated NDJSON output as UTF-8 bytes.
pub fn LineWriter::to_bytes(self : LineWriter) -> Bytes {
  @utf8.encode(self.buf.to_string()[:])
}
