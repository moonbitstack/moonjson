// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn value_of(operand : Operand, node : Json, root : Json) -> Json? {
  match operand {
    Const(value) => Some(value)
    Nodes(..) => {
      let found = nodes_of(operand, node, root)
      if found.length() == 1 {
        Some(found[0])
      } else {
        None
      }
    }
    Call(name~, args~) =>
      match name {
        "length" =>
          match single(args, node, root) {
            Some(String(s)) => Some(Json::number(characters(s).to_double()))
            Some(Array(items)) => Some(Json::number(items.length().to_double()))
            Some(Object(members)) =>
              Some(Json::number(members.length().to_double()))
            _ => None
          }
        "count" =>
          if args.length() == 1 {
            Some(
              Json::number(nodes_of(args[0], node, root).length().to_double()),
            )
          } else {
            None
          }
        "value" =>
          if args.length() == 1 {
            let found = nodes_of(args[0], node, root)
            if found.length() == 1 {
              Some(found[0])
            } else {
              None
            }
          } else {
            None
          }
        "match" => boolean_call(true, args, node, root)
        "search" => boolean_call(false, args, node, root)
        _ => None
      }
  }
}

///|
fn characters(text : StringView) -> Int32 {
  let mut count = 0
  for _ in text {
    count += 1
  }
  count
}

///|
fn single(operand : Array[Operand], node : Json, root : Json) -> Json? {
  if operand.length() != 1 {
    return None
  }
  value_of(operand[0], node, root)
}

///|
fn boolean_call(
  whole : Bool,
  args : Array[Operand],
  node : Json,
  root : Json,
) -> Json? {
  if args.length() != 2 {
    return None
  }
  let subject = value_of(args[0], node, root)
  let pattern = value_of(args[1], node, root)
  match (subject, pattern) {
    (Some(String(text)), Some(String(re))) => {
      let found = if whole {
        matches(re[:], text[:]) catch {
          _ => return None
        }
      } else {
        finds(re[:], text[:]) catch {
          _ => return None
        }
      }
      Some(Json::boolean(found))
    }
    _ => None
  }
}
