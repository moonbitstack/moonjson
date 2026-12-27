// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// What a repeated member name means.
///
/// A reader that fills a map keeps the last one, because that is what a map
/// does, so that is the default. The other two are here because a document with
/// two `"id"` members is usually a mistake, and a reader that wants to hear
/// about it should not have to write its own parser.
#derive(Eq, Debug)
pub(all) enum Duplicates {
  /// The last one wins. What everybody does.
  Last
  /// The first one wins.
  First
  /// A repeated name is an error.
  Reject
}

///|
pub extend Duplicates with Eq::{equal, not_equal}

///|
pub extend Duplicates with Debug::{to_repr}

///|
/// How to read a document: what syntax to accept, and what to do at the edges.
///
/// The dialects in this family differ only in their syntax — the tree they
/// produce is the same — so the scanner is written once and each dialect is a
/// set of switches. A dialect outside this repository can be described the same
/// way without forking anything.
///
/// The last three fields are not syntax but policy. They are here rather than
/// as arguments because they are set once for a deployment and because this
/// family has sixteen entry points: a policy added here costs one line, and a
/// policy added to every signature costs sixteen.
#derive(Eq, Debug)
pub(all) struct Flavor {
  /// `//` to end of line, and `/* … */`.
  comments : Bool
  /// A comma before the closing brace or bracket.
  trailing_commas : Bool
  /// A member name written as an identifier rather than a string.
  unquoted_keys : Bool
  /// `'like this'` as well as `"like this"`.
  single_quotes : Bool
  /// `+1`, `.5`, `5.`, `0xFF`, `Infinity`, `-Infinity`, `NaN`.
  extra_numbers : Bool
  /// `\x41`, `\0`, `\v`, a backslash before a newline, and a backslash before
  /// anything else standing for that character.
  extra_escapes : Bool
  /// The whitespace ECMAScript recognises, not only the four RFC 8259 allows.
  extra_space : Bool
  /// How deep the nesting may go before the document is refused.
  ///
  /// Five hundred is past anything written for a reader and far short of what
  /// exhausts a stack on any backend. Readers disagree on the number — a
  /// thousand in one, a hundred and twenty-eight in another — but not on
  /// having one, because a document of a hundred thousand open brackets is a
  /// denial of service rather than a document.
  depth : Int32
  /// Whether a lone half of a surrogate pair is a character.
  ///
  /// The case is implementation-defined: a reader may keep the half, replace it
  /// with U+FFFD, or refuse the document. This one refuses, because a lone half
  /// cannot be written back out and every value that could replace it is a
  /// guess about what the writer meant.
  surrogates : Bool
  /// What a repeated member name means.
  duplicates : Duplicates
  /// Maximum input size in bytes/code units; `<= 0` means unlimited.
  max_bytes : Int32
  /// Maximum decoded string size in code units; `<= 0` means unlimited.
  max_string_bytes : Int32
  /// Maximum total object members accepted in one document; `<= 0` means unlimited.
  max_keys : Int32
}

///|
pub extend Flavor with Eq::{equal, not_equal}

///|
pub extend Flavor with Debug::{to_repr}

///|
/// RFC 8259 and nothing more.
pub let strict : Flavor = {
  comments: false,
  trailing_commas: false,
  unquoted_keys: false,
  single_quotes: false,
  extra_numbers: false,
  extra_escapes: false,
  extra_space: false,
  depth: 500,
  surrogates: false,
  duplicates: Last,
  max_bytes: 0,
  max_string_bytes: 0,
  max_keys: 0,
}

///|
/// JSON with comments and trailing commas — what editors and their
/// configuration files have settled on, `tsconfig.json` being the best-known.
pub let commented : Flavor = {
  ..strict,
  comments: true,
  trailing_commas: true,
}

///|
/// JSON5: everything ECMAScript 5 would have accepted.
pub let relaxed : Flavor = {
  comments: true,
  trailing_commas: true,
  unquoted_keys: true,
  single_quotes: true,
  extra_numbers: true,
  extra_escapes: true,
  extra_space: true,
  depth: 500,
  surrogates: false,
  duplicates: Last,
  max_bytes: 0,
  max_string_bytes: 0,
  max_keys: 0,
}

///|
/// Build a dialect by naming the parts that differ from strict JSON.
///
/// The same thing can be written `{ ..@moonjson.strict, depth: 100 }`; this
/// form exists because a named argument reads better when several parts differ.
pub fn Flavor::new(
  comments~ : Bool = strict.comments,
  trailing_commas~ : Bool = strict.trailing_commas,
  unquoted_keys~ : Bool = strict.unquoted_keys,
  single_quotes~ : Bool = strict.single_quotes,
  extra_numbers~ : Bool = strict.extra_numbers,
  extra_escapes~ : Bool = strict.extra_escapes,
  extra_space~ : Bool = strict.extra_space,
  depth~ : Int32 = strict.depth,
  surrogates~ : Bool = strict.surrogates,
  duplicates~ : Duplicates = strict.duplicates,
  max_bytes~ : Int32 = strict.max_bytes,
  max_string_bytes~ : Int32 = strict.max_string_bytes,
  max_keys~ : Int32 = strict.max_keys,
) -> Flavor {
  {
    comments,
    trailing_commas,
    unquoted_keys,
    single_quotes,
    extra_numbers,
    extra_escapes,
    extra_space,
    depth,
    surrogates,
    duplicates,
    max_bytes,
    max_string_bytes,
    max_keys,
  }
}

///|
/// Resolve a base `Flavor` against flat overrides using `@moonknob.Merge`
/// (`preset < flavor < flat overrides`, flipped by `wins=Base`).
#callsite(autofill(loc))
pub fn Flavor::resolve(
  flavor~ : Flavor = strict,
  comments? : Bool,
  trailing_commas? : Bool,
  unquoted_keys? : Bool,
  single_quotes? : Bool,
  extra_numbers? : Bool,
  extra_escapes? : Bool,
  extra_space? : Bool,
  depth? : Int32,
  surrogates? : Bool,
  duplicates? : Duplicates,
  max_bytes? : Int32,
  max_string_bytes? : Int32,
  max_keys? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Flavor] = Ignore,
  loc~ : SourceLoc,
) -> Flavor {
  let merge = @moonknob.Merge::new(wins)
  let merged : Flavor = {
    comments: merge.pick("comments", flavor.comments, comments),
    trailing_commas: merge.pick(
      "trailing_commas",
      flavor.trailing_commas,
      trailing_commas,
    ),
    unquoted_keys: merge.pick(
      "unquoted_keys",
      flavor.unquoted_keys,
      unquoted_keys,
    ),
    single_quotes: merge.pick(
      "single_quotes",
      flavor.single_quotes,
      single_quotes,
    ),
    extra_numbers: merge.pick(
      "extra_numbers",
      flavor.extra_numbers,
      extra_numbers,
    ),
    extra_escapes: merge.pick(
      "extra_escapes",
      flavor.extra_escapes,
      extra_escapes,
    ),
    extra_space: merge.pick("extra_space", flavor.extra_space, extra_space),
    depth: merge.pick("depth", flavor.depth, depth),
    surrogates: merge.pick("surrogates", flavor.surrogates, surrogates),
    duplicates: merge.pick("duplicates", flavor.duplicates, duplicates),
    max_bytes: merge.pick("max_bytes", flavor.max_bytes, max_bytes),
    max_string_bytes: merge.pick(
      "max_string_bytes",
      flavor.max_string_bytes,
      max_string_bytes,
    ),
    max_keys: merge.pick("max_keys", flavor.max_keys, max_keys),
  }
  merge.settle(
    clash,
    flavor,
    merged,
    "Flavor::resolve: flavor and arguments",
    loc~,
  )
}
