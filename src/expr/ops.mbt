///|
/// Builds the sum `a + b`.
///
/// Folds nested sums, drops zeros and folds rational constants eagerly.
pub fn SymArena::add(self : SymArena, a : ExprId, b : ExprId) -> ExprId {
  if self.is_zero(a) {
    return b
  }
  if self.is_zero(b) {
    return a
  }
  match (self.node(a), self.node(b)) {
    (Rat(n1, d1), Rat(n2, d2)) => return self.rat(n1 * d2 + n2 * d1, d1 * d2)
    _ => ()
  }
  let terms : Array[ExprId] = []
  match self.node(a) {
    Add(xs) =>
      for x in xs {
        terms.push(x)
      }
    _ => terms.push(a)
  }
  match self.node(b) {
    Add(xs) =>
      for x in xs {
        terms.push(x)
      }
    _ => terms.push(b)
  }
  self.intern(ExprNode::Add(terms))
}

///|
/// Builds the difference `a - b` as `a + (-1) * b`.
pub fn SymArena::sub(self : SymArena, a : ExprId, b : ExprId) -> ExprId {
  let neg_b = self.mul(self.int(-1L), b)
  self.add(a, neg_b)
}

///|
/// Builds the product `a * b`.
///
/// Folds nested products, drops ones, absorbs zero and multiplies rationals.
pub fn SymArena::mul(self : SymArena, a : ExprId, b : ExprId) -> ExprId {
  if self.is_zero(a) || self.is_zero(b) {
    return self.int(0L)
  }
  if self.is_one(a) {
    return b
  }
  if self.is_one(b) {
    return a
  }
  match (self.node(a), self.node(b)) {
    (Rat(n1, d1), Rat(n2, d2)) => return self.rat(n1 * n2, d1 * d2)
    _ => ()
  }
  let factors : Array[ExprId] = []
  match self.node(a) {
    Mul(xs) =>
      for x in xs {
        factors.push(x)
      }
    _ => factors.push(a)
  }
  match self.node(b) {
    Mul(xs) =>
      for x in xs {
        factors.push(x)
      }
    _ => factors.push(b)
  }
  self.intern(ExprNode::Mul(factors))
}

///|
/// Builds `base ^ exp`.
///
/// Powers with exponent `0` become one, exponent `1` returns `base`, and
/// rational bases are raised exactly for positive exponents.
pub fn SymArena::pow(self : SymArena, base : ExprId, exp : Int32) -> ExprId {
  if exp == 0 {
    return self.int(1L)
  }
  if exp == 1 {
    return base
  }
  if self.is_zero(base) && exp > 0 {
    return self.int(0L)
  }
  if self.is_one(base) {
    return self.int(1L)
  }
  match self.node(base) {
    Rat(n, d) =>
      if exp > 0 {
        let mut rn = 1L
        let mut rd = 1L
        for _i = 0; _i < exp; _i = _i + 1 {
          rn = rn * n
          rd = rd * d
        }
        return self.rat(rn, rd)
      }
    _ => ()
  }
  self.intern(ExprNode::Pow(base, exp))
}

///|
/// Builds `sin(a)`.
pub fn SymArena::sin(self : SymArena, a : ExprId) -> ExprId {
  self.intern(ExprNode::Sin(a))
}

///|
/// Builds `cos(a)`.
pub fn SymArena::cos(self : SymArena, a : ExprId) -> ExprId {
  self.intern(ExprNode::Cos(a))
}

///|
/// Builds `exp(a)`; `exp(0)` folds to one.
pub fn SymArena::exp(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(1L)
  }
  self.intern(ExprNode::Exp(a))
}

///|
/// Builds `ln(a)`; `ln(1)` folds to zero.
pub fn SymArena::ln(self : SymArena, a : ExprId) -> ExprId {
  if self.is_one(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Ln(a))
}

///|
/// Builds `sinh(a)`; `sinh(0)` folds to zero.
pub fn SymArena::sinh(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Sinh(a))
}

///|
/// Builds `cosh(a)`; `cosh(0)` folds to one.
pub fn SymArena::cosh(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(1L)
  }
  self.intern(ExprNode::Cosh(a))
}

///|
/// Builds `tanh(a)`; `tanh(0)` folds to zero.
pub fn SymArena::tanh(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Tanh(a))
}

///|
/// Builds `asin(a)`; `asin(0)` folds to zero.
pub fn SymArena::asin(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Asin(a))
}

///|
/// Builds `acos(a)`; `acos(1)` folds to zero.
pub fn SymArena::acos(self : SymArena, a : ExprId) -> ExprId {
  if self.is_one(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Acos(a))
}

///|
/// Builds `atan(a)`; `atan(0)` folds to zero.
pub fn SymArena::atan(self : SymArena, a : ExprId) -> ExprId {
  if self.is_zero(a) {
    return self.int(0L)
  }
  self.intern(ExprNode::Atan(a))
}

///|
/// Builds `abs(a)`, folding rational constants eagerly.
pub fn SymArena::abs(self : SymArena, a : ExprId) -> ExprId {
  match self.node(a) {
    Rat(n, d) => self.rat(if n < 0L { -n } else { n }, d)
    _ => self.intern(ExprNode::Abs(a))
  }
}

///|
/// Builds a piecewise expression from `(value, condition)` branches.
/// A branch matches when its condition evaluates strictly positive (`cond > 0`).
pub fn SymArena::piecewise(
  self : SymArena,
  branches : Array[(ExprId, ExprId)],
) -> ExprId {
  self.intern(ExprNode::Piecewise(branches))
}

///|
/// Evaluates `id` exactly using arbitrary-precision `@moonnum.Fraction` when the
/// expression consists solely of rational constants, arithmetic, integer powers,
/// `abs`, and symbols present in `env`.
pub fn SymArena::eval_exact(
  self : SymArena,
  id : ExprId,
  env : Map[String, @moonnum.Fraction],
) -> @moonnum.Fraction? {
  match self.node(id) {
    Rat(n, d) => {
      if d == 0L {
        return None
      }
      let f = @moonnum.Fraction::new(
        @bigint.BigInt::from_int64(n),
        @bigint.BigInt::from_int64(d),
      ) catch {
        _ => return None
      }
      Some(f)
    }
    Sym(name) => env.get(name)
    Add(xs) => {
      let mut acc = @moonnum.Fraction::of_int(@bigint.BigInt::from_int(0))
      for x in xs {
        guard self.eval_exact(x, env) is Some(v) else { return None }
        acc = acc.add(v)
      }
      Some(acc)
    }
    Mul(xs) => {
      let mut acc = @moonnum.Fraction::of_int(@bigint.BigInt::from_int(1))
      for x in xs {
        guard self.eval_exact(x, env) is Some(v) else { return None }
        acc = acc.mul(v)
      }
      Some(acc)
    }
    Pow(b, e) => {
      guard self.eval_exact(b, env) is Some(v) else { return None }
      let p = v.pow(@bigint.BigInt::from_int(e)) catch { _ => return None }
      Some(p)
    }
    Abs(x) => {
      guard self.eval_exact(x, env) is Some(v) else { return None }
      Some(v.abs())
    }
    _ => None
  }
}

///|
/// Evaluates `id` under `env`.
///
/// Symbols missing from `env` evaluate to `0.0`; rationals and functions use
/// `Double` arithmetic.
pub fn SymArena::eval(
  self : SymArena,
  id : ExprId,
  env : Map[String, Double],
) -> Double {
  match self.node(id) {
    Rat(n, d) => n.to_double() / d.to_double()
    Sym(name) => env.get(name).unwrap_or(0.0)
    Add(xs) => {
      let mut s = 0.0
      for x in xs {
        s = s + self.eval(x, env)
      }
      s
    }
    Mul(xs) => {
      let mut p = 1.0
      for x in xs {
        p = p * self.eval(x, env)
      }
      p
    }
    Pow(b, e) => @math.pow(self.eval(b, env), e.to_double())
    Sin(x) => @math.sin(self.eval(x, env))
    Cos(x) => @math.cos(self.eval(x, env))
    Exp(x) => @math.exp(self.eval(x, env))
    Ln(x) => @math.ln(self.eval(x, env))
    Sinh(x) => {
      let v = self.eval(x, env)
      (@math.exp(v) - @math.exp(-v)) * 0.5
    }
    Cosh(x) => {
      let v = self.eval(x, env)
      (@math.exp(v) + @math.exp(-v)) * 0.5
    }
    Tanh(x) => {
      let v = self.eval(x, env)
      let ep = @math.exp(v)
      let en = @math.exp(-v)
      (ep - en) / (ep + en)
    }
    Asin(x) => @math.asin(self.eval(x, env))
    Acos(x) => @math.acos(self.eval(x, env))
    Atan(x) => @math.atan(self.eval(x, env))
    Abs(x) => self.eval(x, env).abs()
    Piecewise(branches) => {
      for br in branches {
        if self.eval(br.1, env) > 0.0 {
          return self.eval(br.0, env)
        }
      }
      if branches.length() > 0 {
        self.eval(branches[branches.length() - 1].0, env)
      } else {
        0.0
      }
    }
  }
}

///|
/// Renders `id` as a fully parenthesized infix string.
pub fn SymArena::to_infix(self : SymArena, id : ExprId) -> String {
  match self.node(id) {
    Rat(n, d) => if d == 1L { "\{n}" } else { "(\{n}/\{d})" }
    Sym(s) => s
    Add(xs) => {
      let parts = xs.map(fn(x) { self.to_infix(x) })
      "(" + parts.join(" + ") + ")"
    }
    Mul(xs) => {
      let parts = xs.map(fn(x) { self.to_infix(x) })
      "(" + parts.join(" * ") + ")"
    }
    Pow(b, e) => "(\{self.to_infix(b)}^\{e})"
    Sin(x) => "sin(\{self.to_infix(x)})"
    Cos(x) => "cos(\{self.to_infix(x)})"
    Exp(x) => "exp(\{self.to_infix(x)})"
    Ln(x) => "ln(\{self.to_infix(x)})"
    Sinh(x) => "sinh(\{self.to_infix(x)})"
    Cosh(x) => "cosh(\{self.to_infix(x)})"
    Tanh(x) => "tanh(\{self.to_infix(x)})"
    Asin(x) => "asin(\{self.to_infix(x)})"
    Acos(x) => "acos(\{self.to_infix(x)})"
    Atan(x) => "atan(\{self.to_infix(x)})"
    Abs(x) => "abs(\{self.to_infix(x)})"
    Piecewise(branches) => {
      let parts = branches.map(fn(b) {
        "(\{self.to_infix(b.0)}, \{self.to_infix(b.1)})"
      })
      "piecewise(" + parts.join(", ") + ")"
    }
  }
}
