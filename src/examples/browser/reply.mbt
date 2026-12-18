///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for c in s.to_array() {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn json_str(s : String) -> String {
  "\"" + json_escape(s) + "\""
}

///|
fn ok_string(s : String) -> String {
  "{\"ok\":true,\"value\":" + json_str(s) + "}"
}

///|
fn ok_number(value : Double) -> String {
  "{\"ok\":true,\"value\":" + value.to_string() + "}"
}

///|
fn ok_bool(value : Bool) -> String {
  "{\"ok\":true,\"value\":" + (if value { "true" } else { "false" }) + "}"
}

///|
fn fail(msg : String) -> String {
  "{\"ok\":false,\"error\":" + json_str(msg) + "}"
}

///|
fn parse_or_fail(
  arena : @expr.SymArena,
  text : String,
) -> Result[@expr.ExprId, String] {
  parse_text(arena, text)
}

///|
fn hex_byte(byte : Byte) -> String {
  let digits : Array[String] = [
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
  ]
  let value = byte.to_int()
  digits[(value >> 4) & 15] + digits[value & 15]
}
