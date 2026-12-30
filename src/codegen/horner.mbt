///|
/// Counts the total number of multiplications required to evaluate `id`
/// (counting `Pow(b, e)` for `|e| > 1` as `|e| - 1` multiplications).
pub fn mul_count(arena : @expr.SymArena, id : @expr.ExprId) -> Int32 {
  match arena.node(id) {
    Rat(_, _) | Sym(_) => 0
    Add(xs) => {
      let mut s = 0
      for x in xs {
        s = s + mul_count(arena, x)
      }
      s
    }
    Mul(xs) => {
      let mut s = if xs.length() > 1 { xs.length() - 1 } else { 0 }
      for x in xs {
        s = s + mul_count(arena, x)
      }
      s
    }
    Pow(b, e) => {
      let ae = if e < 0 { -e } else { e }
      let pm = if ae > 1 { ae - 1 } else { 0 }
      pm + mul_count(arena, b)
    }
    Sin(x)
    | Cos(x)
    | Exp(x)
    | Ln(x)
    | Sinh(x)
    | Cosh(x)
    | Tanh(x)
    | Asin(x)
    | Acos(x)
    | Atan(x)
    | Abs(x) => mul_count(arena, x)
    Piecewise(branches) => {
      let mut s = 0
      for br in branches {
        s = s + mul_count(arena, br.0) + mul_count(arena, br.1)
      }
      s
    }
  }
}

///|
/// Extracts one power of `v` from `term` if present, returning the remaining factor.
fn strip_var(
  arena : @expr.SymArena,
  term : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  match arena.node(term) {
    Sym(name) if name == v => Some(arena.int(1L))
    Pow(b, e) if e > 0 =>
      match arena.node(b) {
        Sym(name) if name == v => Some(arena.pow(b, e - 1))
        _ => None
      }
    Mul(xs) => {
      for i = 0; i < xs.length(); i = i + 1 {
        if strip_var(arena, xs[i], v) is Some(rem) {
          let mut acc = rem
          for j = 0; j < xs.length(); j = j + 1 {
            if j != i {
              acc = arena.mul(acc, xs[j])
            }
          }
          return Some(acc)
        }
      }
      None
    }
    _ => None
  }
}

///|
/// Applies greedy multivariate Horner factorization to `id` over `vars`,
/// recursively pulling out the variable appearing in the most additive terms.
pub fn horner(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  vars : Array[String],
) -> @expr.ExprId {
  horner_depth(arena, id, vars, 16)
}

///|
/// Counts `(additions, multiplications)` required to evaluate `id`.
pub fn flop_count(arena : @expr.SymArena, id : @expr.ExprId) -> (Int32, Int32) {
  match arena.node(id) {
    Rat(_, _) | Sym(_) => (0, 0)
    Add(xs) => {
      let mut a = if xs.length() > 1 { xs.length() - 1 } else { 0 }
      let mut m = 0
      for x in xs {
        let (xa, xm) = flop_count(arena, x)
        a = a + xa
        m = m + xm
      }
      (a, m)
    }
    Mul(xs) => {
      let mut a = 0
      let mut m = if xs.length() > 1 { xs.length() - 1 } else { 0 }
      for x in xs {
        let (xa, xm) = flop_count(arena, x)
        a = a + xa
        m = m + xm
      }
      (a, m)
    }
    Pow(b, e) => {
      let ae = if e < 0 { -e } else { e }
      let pm = if ae > 1 { ae - 1 } else { 0 }
      let (ba, bm) = flop_count(arena, b)
      (ba, pm + bm)
    }
    Sin(x)
    | Cos(x)
    | Exp(x)
    | Ln(x)
    | Sinh(x)
    | Cosh(x)
    | Tanh(x)
    | Asin(x)
    | Acos(x)
    | Atan(x)
    | Abs(x) => flop_count(arena, x)
    Piecewise(branches) => {
      let mut a = 0
      let mut m = 0
      for br in branches {
        let (a0, m0) = flop_count(arena, br.0)
        let (a1, m1) = flop_count(arena, br.1)
        a = a + a0 + a1
        m = m + m0 + m1
      }
      (a, m)
    }
  }
}

///|
fn horner_depth(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  vars : Array[String],
  depth : Int32,
) -> @expr.ExprId {
  if depth <= 0 {
    return id
  }
  match arena.node(id) {
    Add(xs) if xs.length() >= 2 => {
      let mut best_var = ""
      let mut best_count = 1
      for v in vars {
        let mut c = 0
        for x in xs {
          if strip_var(arena, x, v) is Some(_) {
            c = c + 1
          }
        }
        if c > best_count {
          best_count = c
          best_var = v
        }
      }
      if best_var == "" {
        let mut acc = arena.int(0L)
        for x in xs {
          acc = arena.add(acc, horner_depth(arena, x, vars, depth - 1))
        }
        return acc
      }
      let mut with_v = arena.int(0L)
      let mut without_v = arena.int(0L)
      for x in xs {
        match strip_var(arena, x, best_var) {
          Some(q) => with_v = arena.add(with_v, q)
          None => without_v = arena.add(without_v, x)
        }
      }
      let inner = horner_depth(arena, with_v, vars, depth - 1)
      let rest = horner_depth(arena, without_v, vars, depth - 1)
      arena.add(rest, arena.mul(arena.sym(best_var), inner))
    }
    Mul(xs) => {
      let mut acc = arena.int(1L)
      for x in xs {
        acc = arena.mul(acc, horner_depth(arena, x, vars, depth - 1))
      }
      acc
    }
    Pow(b, e) => arena.pow(horner_depth(arena, b, vars, depth - 1), e)
    Sin(x) => arena.sin(horner_depth(arena, x, vars, depth - 1))
    Cos(x) => arena.cos(horner_depth(arena, x, vars, depth - 1))
    Exp(x) => arena.exp(horner_depth(arena, x, vars, depth - 1))
    Ln(x) => arena.ln(horner_depth(arena, x, vars, depth - 1))
    Sinh(x) => arena.sinh(horner_depth(arena, x, vars, depth - 1))
    Cosh(x) => arena.cosh(horner_depth(arena, x, vars, depth - 1))
    Tanh(x) => arena.tanh(horner_depth(arena, x, vars, depth - 1))
    Asin(x) => arena.asin(horner_depth(arena, x, vars, depth - 1))
    Acos(x) => arena.acos(horner_depth(arena, x, vars, depth - 1))
    Atan(x) => arena.atan(horner_depth(arena, x, vars, depth - 1))
    Abs(x) => arena.abs(horner_depth(arena, x, vars, depth - 1))
    _ => id
  }
}

///|
/// Optimizes `roots` with greedy multivariate Horner factorization followed by
/// topological common-subexpression elimination (`cse`).
pub fn optimize_cse(
  arena : @expr.SymArena,
  roots : Array[@expr.ExprId],
  vars : Array[String],
) -> CseProgram {
  let optimized = roots.map(fn(r) { horner(arena, arena.simplify(r), vars) })
  cse(arena, optimized)
}
