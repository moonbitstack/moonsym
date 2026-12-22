///|
/// Error raised when parsing or formatting symbolic expressions fails.
#derive(Eq, Debug)
pub(all) suberror SymError {
  ParseError(msg~ : String, pos~ : Int32)
}

///|
pub impl Show for SymError with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
priv struct Parser {
  chars : Array[Char]
  mut pos : Int32
  arena : SymArena
}

///|
fn Parser::skip_ws(self : Parser) -> Unit {
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn Parser::peek(self : Parser) -> Char? {
  self.skip_ws()
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_char(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn Parser::parse_number(self : Parser) -> ExprId raise SymError {
  self.skip_ws()
  let start = self.pos
  let mut int_part = 0L
  while self.pos < self.chars.length() &&
        self.chars[self.pos] >= '0' &&
        self.chars[self.pos] <= '9' {
    int_part = int_part * 10L +
      (self.chars[self.pos].to_int() - '0'.to_int()).to_int64()
    self.pos = self.pos + 1
  }
  if self.pos < self.chars.length() && self.chars[self.pos] == '.' {
    self.pos = self.pos + 1
    let mut num = int_part
    let mut den = 1L
    while self.pos < self.chars.length() &&
          self.chars[self.pos] >= '0' &&
          self.chars[self.pos] <= '9' {
      num = num * 10L +
        (self.chars[self.pos].to_int() - '0'.to_int()).to_int64()
      den = den * 10L
      self.pos = self.pos + 1
    }
    return self.arena.rat(num, den)
  }
  if self.pos == start {
    raise ParseError(msg="expected number", pos=self.pos)
  }
  self.arena.int(int_part)
}

///|
fn Parser::parse_ident(self : Parser) -> String {
  self.skip_ws()
  let sb = StringBuilder()
  while self.pos < self.chars.length() && is_ident_char(self.chars[self.pos]) {
    sb.write_char(self.chars[self.pos])
    self.pos = self.pos + 1
  }
  sb.to_string()
}

///|
fn Parser::parse_primary(self : Parser) -> ExprId raise SymError {
  match self.peek() {
    None => raise ParseError(msg="unexpected end of input", pos=self.pos)
    Some('(') => {
      self.pos = self.pos + 1
      let e = self.parse_expr(0)
      match self.peek() {
        Some(')') => {
          self.pos = self.pos + 1
          e
        }
        _ => raise ParseError(msg="expected ')'", pos=self.pos)
      }
    }
    Some('-') => {
      self.pos = self.pos + 1
      let rhs = self.parse_expr(30)
      self.arena.mul(self.arena.int(-1L), rhs)
    }
    Some('+') => {
      self.pos = self.pos + 1
      self.parse_expr(30)
    }
    Some(c) if c >= '0' && c <= '9' => self.parse_number()
    Some(c) if is_ident_start(c) => {
      let name = self.parse_ident()
      if self.peek() is Some('(') {
        self.pos = self.pos + 1
        let arg = self.parse_expr(0)
        match self.peek() {
          Some(')') => self.pos = self.pos + 1
          _ => raise ParseError(msg="expected ')' after call", pos=self.pos)
        }
        match name {
          "sin" => self.arena.sin(arg)
          "cos" => self.arena.cos(arg)
          "exp" => self.arena.exp(arg)
          "ln" | "log" => self.arena.ln(arg)
          "sinh" => self.arena.sinh(arg)
          "cosh" => self.arena.cosh(arg)
          "tanh" => self.arena.tanh(arg)
          "asin" => self.arena.asin(arg)
          "acos" => self.arena.acos(arg)
          "atan" => self.arena.atan(arg)
          "abs" => self.arena.abs(arg)
          _ => raise ParseError(msg="unknown function: \{name}", pos=self.pos)
        }
      } else {
        self.arena.sym(name)
      }
    }
    Some(c) => raise ParseError(msg="unexpected character '\{c}'", pos=self.pos)
  }
}

///|
fn Parser::parse_expr(self : Parser, min_bp : Int32) -> ExprId raise SymError {
  let mut lhs = self.parse_primary()
  for ;; {
    match self.peek() {
      Some('+') if min_bp <= 10 => {
        self.pos = self.pos + 1
        let rhs = self.parse_expr(11)
        lhs = self.arena.add(lhs, rhs)
      }
      Some('-') if min_bp <= 10 => {
        self.pos = self.pos + 1
        let rhs = self.parse_expr(11)
        lhs = self.arena.sub(lhs, rhs)
      }
      Some('*') if min_bp <= 20 =>
        if self.pos + 1 < self.chars.length() && self.chars[self.pos + 1] == '*' {
          if min_bp > 40 {
            break
          }
          self.pos = self.pos + 2
          let rhs = self.parse_expr(40)
          match self.arena.node(rhs) {
            Rat(n, 1L) => lhs = self.arena.pow(lhs, n.to_int())
            _ =>
              raise ParseError(msg="exponent must be an integer", pos=self.pos)
          }
        } else {
          self.pos = self.pos + 1
          let rhs = self.parse_expr(21)
          lhs = self.arena.mul(lhs, rhs)
        }
      Some('/') if min_bp <= 20 => {
        self.pos = self.pos + 1
        let rhs = self.parse_expr(21)
        match (self.arena.node(lhs), self.arena.node(rhs)) {
          (Rat(n1, d1), Rat(n2, d2)) if n2 != 0L =>
            lhs = self.arena.rat(n1 * d2, d1 * n2)
          _ => lhs = self.arena.mul(lhs, self.arena.pow(rhs, -1))
        }
      }
      Some('^') if min_bp <= 40 => {
        self.pos = self.pos + 1
        let rhs = self.parse_expr(40)
        match self.arena.node(rhs) {
          Rat(n, 1L) => lhs = self.arena.pow(lhs, n.to_int())
          _ => raise ParseError(msg="exponent must be an integer", pos=self.pos)
        }
      }
      _ => break
    }
  }
  lhs
}

///|
/// Parse an infix mathematical expression string into this `SymArena` using a Pratt parser.
pub fn SymArena::parse(
  self : SymArena,
  input : StringView,
) -> ExprId raise SymError {
  let p : Parser = { chars: input.to_owned().to_array(), pos: 0, arena: self, }
  let expr = p.parse_expr(0)
  if p.peek() is Some(c) {
    raise ParseError(msg="unexpected trailing character '\{c}'", pos=p.pos)
  }
  expr
}

///|
/// Render `id` as LaTeX math notation.
pub fn SymArena::to_latex(self : SymArena, id : ExprId) -> String {
  match self.node(id) {
    Rat(n, d) => if d == 1L { "\{n}" } else { "\\frac{\{n}}{\{d}}" }
    Sym(s) => s
    Add(xs) => xs.map(fn(x) { self.to_latex(x) }).join(" + ")
    Mul(xs) => xs.map(fn(x) { self.to_latex(x) }).join(" \\cdot ")
    Pow(b, e) => "{\{self.to_latex(b)}}^{\{e}}"
    Sin(x) => "\\sin(\{self.to_latex(x)})"
    Cos(x) => "\\cos(\{self.to_latex(x)})"
    Exp(x) => "e^{\{self.to_latex(x)}}"
    Ln(x) => "\\ln(\{self.to_latex(x)})"
    Sinh(x) => "\\sinh(\{self.to_latex(x)})"
    Cosh(x) => "\\cosh(\{self.to_latex(x)})"
    Tanh(x) => "\\tanh(\{self.to_latex(x)})"
    Asin(x) => "\\arcsin(\{self.to_latex(x)})"
    Acos(x) => "\\arccos(\{self.to_latex(x)})"
    Atan(x) => "\\arctan(\{self.to_latex(x)})"
    Abs(x) => "\\left|\{self.to_latex(x)}\\right|"
    Piecewise(branches) => {
      let rows = branches.map(fn(b) {
        "\{self.to_latex(b.0)} & \{self.to_latex(b.1)} > 0"
      })
      "\\begin{cases} " + rows.join(" \\\\ ") + " \\end{cases}"
    }
  }
}

///|
/// Render `id` as an SMT-LIB v2.6 prefix expression.
pub fn SymArena::to_smt2(self : SymArena, id : ExprId) -> String {
  match self.node(id) {
    Rat(n, d) =>
      if d == 1L {
        if n < 0L {
          "(- \{-n})"
        } else {
          "\{n}"
        }
      } else {
        "(/ \{n}.0 \{d}.0)"
      }
    Sym(s) => s
    Add(xs) => "(+ " + xs.map(fn(x) { self.to_smt2(x) }).join(" ") + ")"
    Mul(xs) => "(* " + xs.map(fn(x) { self.to_smt2(x) }).join(" ") + ")"
    Pow(b, e) =>
      if e == 0 {
        "1"
      } else if e == 1 {
        self.to_smt2(b)
      } else if e > 0 {
        let bs = self.to_smt2(b)
        let parts : Array[String] = []
        for _i = 0; _i < e; _i = _i + 1 {
          parts.push(bs)
        }
        "(* " + parts.join(" ") + ")"
      } else {
        "(/ 1.0 \{self.to_smt2(self.pow(b, -e))})"
      }
    Sin(x) => "(sin \{self.to_smt2(x)})"
    Cos(x) => "(cos \{self.to_smt2(x)})"
    Exp(x) => "(exp \{self.to_smt2(x)})"
    Ln(x) => "(ln \{self.to_smt2(x)})"
    Sinh(x) => "(sinh \{self.to_smt2(x)})"
    Cosh(x) => "(cosh \{self.to_smt2(x)})"
    Tanh(x) => "(tanh \{self.to_smt2(x)})"
    Asin(x) => "(asin \{self.to_smt2(x)})"
    Acos(x) => "(acos \{self.to_smt2(x)})"
    Atan(x) => "(atan \{self.to_smt2(x)})"
    Abs(x) => "(abs \{self.to_smt2(x)})"
    Piecewise(branches) => {
      if branches.length() == 0 {
        return "0"
      }
      let mut acc = self.to_smt2(branches[branches.length() - 1].0)
      for i = branches.length() - 2; i >= 0; i = i - 1 {
        let (val, cond) = branches[i]
        acc = "(ite (> \{self.to_smt2(cond)} 0) \{self.to_smt2(val)} \{acc})"
      }
      acc
    }
  }
}
