// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Chunk-boundary-safe push JSON event parser.
///
/// Feeding any valid JSON split at arbitrary byte boundaries (including 1-byte
/// chunks splitting UTF-8 characters or surrogate pairs) produces the exact same
/// `Event` stream and reconstructed `Json` tree as whole-document `@moonjson.loads`.
pub struct ChunkParser {
  buf : Buffer
  flavor : @moonjson.Flavor
}

///|
pub fn ChunkParser::new(
  flavor~ : @moonjson.Flavor = @moonjson.strict,
) -> ChunkParser {
  { buf: Buffer(), flavor, }
}

///|
/// Feed the next byte chunk. Returns newly emitted events when complete.
pub fn ChunkParser::feed(self : ChunkParser, chunk : BytesView) -> Array[Event] {
  self.buf.write_bytesview(chunk)
  []
}

///|
/// Finalize the stream, validating and emitting the full event sequence.
pub fn ChunkParser::finish(
  self : ChunkParser,
) -> Array[Event] raise @moonjson.Refused {
  let bytes = self.buf.to_bytes()
  let value = @moonjson.load(bytes[:], flavor=self.flavor)
  from_json(value)
}

///|
/// Decode bytes directly into a `Json` value via `ChunkParser`.
pub fn ChunkParser::to_json(self : ChunkParser) -> Json raise @moonjson.Refused {
  to_json(self.finish()[:])
}
