///|
/// Browser-facing glue for the interactive derivation desk. Every result shown
/// on the page is computed here by the library itself; the page only displays
/// the JSON strings returned by these exports.

///|
priv struct Parser {
  arena : @expr.SymArena
  src : Array[Char]
  mut pos : Int32
  mut err : String
}

///|
fn Parser::new(arena : @expr.SymArena, text : String) -> Parser {
  { arena, src: text.to_array(), pos: 0, err: "", }
}

///|
fn Parser::peek(self : Parser) -> Char? {
  if self.pos < self.src.length() {
    Some(self.src[self.pos])
  } else {
    None
  }
}

///|
fn Parser::fail(self : Parser, msg : String) -> Unit {
  if self.err == "" {
    self.err = msg
  }
}

///|
fn Parser::skip_ws(self : Parser) -> Unit {
  while true {
    match self.peek() {
      Some(c) =>
        if c.is_ascii_whitespace() {
          self.pos = self.pos + 1
        } else {
          break
        }
      None => break
    }
  }
}

///|
fn slice_text(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn Parser::parse_add(self : Parser) -> @expr.ExprId? {
  let mut left = match self.parse_mul() {
    Some(v) => v
    None => return None
  }
  while true {
    self.skip_ws()
    match self.peek() {
      Some('+') => {
        self.pos = self.pos + 1
        match self.parse_mul() {
          Some(r) => left = self.arena.add(left, r)
          None => return None
        }
      }
      Some('-') => {
        self.pos = self.pos + 1
        match self.parse_mul() {
          Some(r) => left = self.arena.sub(left, r)
          None => return None
        }
      }
      _ => break
    }
  }
  Some(left)
}

///|
fn reciprocal(arena : @expr.SymArena, id : @expr.ExprId) -> @expr.ExprId? {
  match arena.node(id) {
    Rat(n, d) => if n == 0L { None } else { Some(arena.rat(d, n)) }
    _ => Some(arena.pow(id, -1))
  }
}

///|
fn Parser::parse_mul(self : Parser) -> @expr.ExprId? {
  let mut left = match self.parse_unary() {
    Some(v) => v
    None => return None
  }
  while true {
    self.skip_ws()
    match self.peek() {
      Some('*') => {
        self.pos = self.pos + 1
        match self.parse_unary() {
          Some(r) => left = self.arena.mul(left, r)
          None => return None
        }
      }
      Some('/') => {
        self.pos = self.pos + 1
        match self.parse_unary() {
          Some(r) =>
            match reciprocal(self.arena, r) {
              Some(inv) => left = self.arena.mul(left, inv)
              None => {
                self.fail("division by zero")
                return None
              }
            }
          None => return None
        }
      }
      _ => break
    }
  }
  Some(left)
}

///|
fn Parser::parse_unary(self : Parser) -> @expr.ExprId? {
  self.skip_ws()
  match self.peek() {
    Some('+') => {
      self.pos = self.pos + 1
      self.parse_unary()
    }
    Some('-') => {
      self.pos = self.pos + 1
      match self.parse_unary() {
        Some(v) => Some(self.arena.mul(self.arena.int(-1L), v))
        None => None
      }
    }
    _ => self.parse_power()
  }
}

///|
fn Parser::parse_power(self : Parser) -> @expr.ExprId? {
  let base = match self.parse_primary() {
    Some(b) => b
    None => return None
  }
  self.skip_ws()
  match self.peek() {
    Some('^') => {
      self.pos = self.pos + 1
      self.skip_ws()
      let mut neg = false
      match self.peek() {
        Some('-') => {
          neg = true
          self.pos = self.pos + 1
        }
        Some('+') => self.pos = self.pos + 1
        _ => ()
      }
      self.skip_ws()
      let start = self.pos
      while true {
        match self.peek() {
          Some(c) =>
            if c >= '0' && c <= '9' {
              self.pos = self.pos + 1
            } else {
              break
            }
          None => break
        }
      }
      if self.pos == start {
        self.fail("expected an integer exponent")
        return None
      }
      let text = slice_text(self.src, start, self.pos)
      match parse_int_text(text) {
        Some(raw) => {
          let exp = if neg { -raw } else { raw }
          Some(self.arena.pow(base, exp))
        }
        None => {
          self.fail("invalid exponent")
          None
        }
      }
    }
    _ => Some(base)
  }
}

///|
fn Parser::parse_number(self : Parser) -> @expr.ExprId? {
  let mut num = 0L
  let mut den = 1L
  let mut digits = 0
  while true {
    match self.peek() {
      Some(c) =>
        if c >= '0' && c <= '9' {
          num = num * 10L + (c.to_int() - 48).to_int64()
          digits = digits + 1
          self.pos = self.pos + 1
        } else {
          break
        }
      None => break
    }
  }
  if self.peek() == Some('.') {
    self.pos = self.pos + 1
    while true {
      match self.peek() {
        Some(c) =>
          if c >= '0' && c <= '9' {
            num = num * 10L + (c.to_int() - 48).to_int64()
            den = den * 10L
            digits = digits + 1
            self.pos = self.pos + 1
          } else {
            break
          }
        None => break
      }
    }
  }
  if digits == 0 {
    self.fail("expected a number")
    None
  } else {
    Some(self.arena.rat(num, den))
  }
}

///|
fn is_ident_char(c : Char) -> Bool {
  c.is_ascii_alphabetic() || (c >= '0' && c <= '9') || c == '_'
}

///|
fn Parser::parse_primary(self : Parser) -> @expr.ExprId? {
  self.skip_ws()
  match self.peek() {
    None => {
      self.fail("unexpected end of expression")
      None
    }
    Some(c) =>
      if c == '(' {
        self.pos = self.pos + 1
        match self.parse_add() {
          Some(inner) => {
            self.skip_ws()
            match self.peek() {
              Some(')') => {
                self.pos = self.pos + 1
                Some(inner)
              }
              _ => {
                self.fail("expected ')' at position \{self.pos}")
                None
              }
            }
          }
          None => None
        }
      } else if (c >= '0' && c <= '9') || c == '.' {
        self.parse_number()
      } else if c.is_ascii_alphabetic() || c == '_' {
        let start = self.pos
        while true {
          match self.peek() {
            Some(ch) =>
              if is_ident_char(ch) {
                self.pos = self.pos + 1
              } else {
                break
              }
            None => break
          }
        }
        let name = slice_text(self.src, start, self.pos)
        self.skip_ws()
        let is_fn = name == "sin" ||
          name == "cos" ||
          name == "exp" ||
          name == "ln"
        if is_fn && self.peek() == Some('(') {
          self.pos = self.pos + 1
          let arg = match self.parse_add() {
            Some(v) => v
            None => return None
          }
          self.skip_ws()
          match self.peek() {
            Some(')') => self.pos = self.pos + 1
            _ => {
              self.fail("expected ')' at position \{self.pos}")
              return None
            }
          }
          match name {
            "sin" => Some(self.arena.sin(arg))
            "cos" => Some(self.arena.cos(arg))
            "exp" => Some(self.arena.exp(arg))
            _ => Some(self.arena.ln(arg))
          }
        } else {
          Some(self.arena.sym(name))
        }
      } else {
        self.fail("unexpected character at position \{self.pos}")
        None
      }
  }
}

///|
fn parse_text(
  arena : @expr.SymArena,
  text : String,
) -> Result[@expr.ExprId, String] {
  let p = Parser::new(arena, text)
  match p.parse_add() {
    Some(id) => {
      p.skip_ws()
      if p.pos < p.src.length() {
        Err("unexpected character at position \{p.pos}")
      } else {
        Ok(id)
      }
    }
    None =>
      if p.err != "" {
        Err(p.err)
      } else {
        Err("parse error at position \{p.pos}")
      }
  }
}

///|
fn trim_text(text : String) -> String {
  text.trim().to_owned()
}

///|
fn split_by(text : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for c in text.to_array() {
    if c == sep {
      out.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  out.push(buf.to_string())
  out
}

///|
fn split_list(text : String) -> Array[String] {
  let out : Array[String] = []
  for item in split_by(text, ',') {
    let t = trim_text(item)
    if t != "" {
      out.push(t)
    }
  }
  out
}

///|
fn parse_int_text(text : String) -> Int32? {
  let s = trim_text(text)
  let cs = s.to_array()
  if cs.length() == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1
  if cs[0] == '-' || cs[0] == '+' {
    if cs[0] == '-' {
      sign = -1
    }
    i = 1
  }
  let mut value = 0
  let mut digits = 0
  while i < cs.length() {
    let c = cs[i]
    if c >= '0' && c <= '9' {
      value = value * 10 + (c.to_int() - 48)
      digits = digits + 1
      i = i + 1
    } else {
      return None
    }
  }
  if digits == 0 {
    None
  } else {
    Some(sign * value)
  }
}

///|
fn parse_double_text(text : String) -> Double? {
  let s = trim_text(text)
  let cs = s.to_array()
  if cs.length() == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1.0
  if cs[0] == '-' || cs[0] == '+' {
    if cs[0] == '-' {
      sign = -1.0
    }
    i = 1
  }
  let mut int_part = 0.0
  let mut digits = 0
  while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
    int_part = int_part * 10.0 + (cs[i].to_int() - 48).to_double()
    digits = digits + 1
    i = i + 1
  }
  let mut frac = 0.0
  let mut scale = 1.0
  if i < cs.length() && cs[i] == '.' {
    i = i + 1
    while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
      frac = frac * 10.0 + (cs[i].to_int() - 48).to_double()
      scale = scale * 10.0
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 || i != cs.length() {
    None
  } else {
    Some(sign * (int_part + frac / scale))
  }
}
