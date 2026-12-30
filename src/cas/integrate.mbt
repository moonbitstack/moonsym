///|
fn poly_to_expr(
  arena : @expr.SymArena,
  p : @poly.Poly,
  v : String,
) -> @expr.ExprId {
  let mut acc = arena.int(0L)
  for t in p.terms {
    let mut term = arena.rat(t.num, t.den)
    let e = t.powers.get(v).unwrap_or(0)
    if e > 0 {
      term = arena.mul(term, arena.pow(arena.sym(v), e))
    }
    acc = arena.add(acc, term)
  }
  acc
}

///|
/// Integrate a rational function `num / den` with respect to `v` using
/// Hermite rational reduction, Rothstein-Trager logarithmic integration, and
/// `@poly.apart` partial-fraction fallback.
pub fn integrate_rational(
  arena : @expr.SymArena,
  num : @poly.Poly,
  den : @poly.Poly,
  v : String,
) -> @expr.ExprId? {
  let num_c = rp_from_poly(num, v)
  let den_c = rp_from_poly(den, v)
  if den_c.length() == 0 {
    return None
  }
  let (q_c, r_c) = rp_div_rem(num_c, den_c)
  let mut acc = arena.int(0L)
  if q_c.length() > 0 {
    match integrate_expr(arena, rp_to_expr(arena, q_c, v), v) {
      Some(iq) => acc = arena.add(acc, iq)
      None => return None
    }
  }
  if r_c.length() == 0 {
    return Some(acc)
  }
  let (r_poly, den_scaled) = rp_to_poly_pair(r_c, den_c, v)
  let (rat_part, rem_num, rem_den) = hermite_reduce(
    arena, r_poly, den_scaled, v,
  )
  if !arena.is_zero(rat_part) {
    acc = arena.add(acc, rat_part)
  }
  if !rem_num.is_zero() {
    match rothstein_trager(arena, rem_num, rem_den, v) {
      Some(log_part) => return Some(arena.add(acc, log_part))
      None => ()
    }
  } else {
    return Some(acc)
  }
  let (poly_part, pf_terms) = @poly.apart(rem_num, rem_den, v)
  if !poly_part.is_zero() {
    match integrate_expr(arena, poly_to_expr(arena, poly_part, v), v) {
      Some(ip) => acc = arena.add(acc, ip)
      None => return None
    }
  }
  for t in pf_terms {
    let coeff = arena.rat(t.num, t.den)
    let shifted = arena.sub(arena.sym(v), arena.rat(t.root_num, t.root_den))
    if t.power == 1 {
      acc = arena.add(acc, arena.mul(coeff, arena.ln(arena.abs(shifted))))
    } else {
      let np = 1 - t.power
      acc = arena.add(
        acc,
        arena.mul(
          arena.mul(coeff, arena.rat(1L, np.to_int64())),
          arena.pow(shifted, np),
        ),
      )
    }
  }
  Some(acc)
}

///|
fn linear_coeff(
  arena : @expr.SymArena,
  u : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  let du = diff(arena, u, v)
  match arena.node(du) {
    Rat(n, _) if n != 0L => Some(du)
    _ => None
  }
}

///|
fn is_free_of(arena : @expr.SymArena, id : @expr.ExprId, v : String) -> Bool {
  match arena.node(id) {
    Rat(_, _) => true
    Sym(name) => name != v
    Add(xs) | Mul(xs) => {
      for x in xs {
        if !is_free_of(arena, x, v) {
          return false
        }
      }
      true
    }
    Pow(b, _)
    | Sin(b)
    | Cos(b)
    | Exp(b)
    | Ln(b)
    | Sinh(b)
    | Cosh(b)
    | Tanh(b)
    | Asin(b)
    | Acos(b)
    | Atan(b)
    | Abs(b) => is_free_of(arena, b, v)
    Piecewise(branches) => {
      for br in branches {
        if !is_free_of(arena, br.0, v) || !is_free_of(arena, br.1, v) {
          return false
        }
      }
      true
    }
  }
}

///|
fn integrate_ibp(
  arena : @expr.SymArena,
  u : @expr.ExprId,
  dv : @expr.ExprId,
  v : String,
  depth : Int32,
) -> @expr.ExprId? {
  if depth <= 0 {
    return None
  }
  match integrate_expr_depth(arena, dv, v, depth - 1) {
    Some(v_int) => {
      let du = diff(arena, u, v)
      let prod = arena.mul(v_int, du)
      match integrate_expr_depth(arena, prod, v, depth - 1) {
        Some(rest) => Some(arena.sub(arena.mul(u, v_int), rest))
        None => None
      }
    }
    None => None
  }
}

///|
fn integrate_expr_depth(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  depth : Int32,
) -> @expr.ExprId? {
  if depth <= 0 {
    return None
  }
  if is_free_of(arena, id, v) {
    return Some(arena.mul(id, arena.sym(v)))
  }
  match arena.node(id) {
    Rat(_, _) => Some(arena.mul(id, arena.sym(v)))
    Sym(name) =>
      if name == v {
        Some(arena.mul(arena.rat(1L, 2L), arena.pow(arena.sym(v), 2)))
      } else {
        Some(arena.mul(id, arena.sym(v)))
      }
    Add(xs) => {
      let mut acc = arena.int(0L)
      for x in xs {
        match integrate_expr_depth(arena, x, v, depth - 1) {
          Some(ix) => acc = arena.add(acc, ix)
          None => return None
        }
      }
      Some(acc)
    }
    Mul(xs) => {
      let mut const_part = arena.int(1L)
      let non_const : Array[@expr.ExprId] = []
      for x in xs {
        if is_free_of(arena, x, v) {
          const_part = arena.mul(const_part, x)
        } else {
          non_const.push(x)
        }
      }
      if non_const.length() == 0 {
        return Some(arena.mul(const_part, arena.sym(v)))
      }
      if non_const.length() == 1 {
        return match integrate_expr_depth(arena, non_const[0], v, depth - 1) {
          Some(ix) => Some(arena.mul(const_part, ix))
          None => None
        }
      }
      // 2-factor rules: tabular integration by parts (x^k * exp/sin/cos)
      if non_const.length() == 2 {
        let a = non_const[0]
        let b = non_const[1]
        // Recognize 1 / (1 + x^2) -> atan(x) or simple f(x) * g'(x) substitution
        match (arena.node(a), arena.node(b)) {
          (Pow(_, 1), Exp(_)) | (Sym(_), Exp(_)) | (Pow(_, _), Exp(_)) =>
            if integrate_ibp(arena, a, b, v, depth) is Some(res) {
              return Some(arena.mul(const_part, res))
            }
          (Exp(_), Pow(_, _)) | (Exp(_), Sym(_)) =>
            if integrate_ibp(arena, b, a, v, depth) is Some(res) {
              return Some(arena.mul(const_part, res))
            }
          (Sym(_), Sin(_))
          | (Pow(_, _), Sin(_))
          | (Sym(_), Cos(_))
          | (Pow(_, _), Cos(_)) =>
            if integrate_ibp(arena, a, b, v, depth) is Some(res) {
              return Some(arena.mul(const_part, res))
            }
          (Sin(_), Sym(_))
          | (Sin(_), Pow(_, _))
          | (Cos(_), Sym(_))
          | (Cos(_), Pow(_, _)) =>
            if integrate_ibp(arena, b, a, v, depth) is Some(res) {
              return Some(arena.mul(const_part, res))
            }
          _ => ()
        }
      }
      None
    }
    Pow(base, exp) =>
      match arena.node(base) {
        Sym(name) if name == v =>
          if exp == -1 {
            Some(arena.ln(base))
          } else {
            let np = exp + 1
            Some(arena.mul(arena.rat(1L, np.to_int64()), arena.pow(base, np)))
          }
        // 1 / (1 + x^2) -> atan(x)
        Add([t1, t2]) if exp == -1 => {
          let is_one_plus_x2 = match (arena.node(t1), arena.node(t2)) {
            (Rat(1L, 1L), Pow(b, 2)) | (Pow(b, 2), Rat(1L, 1L)) =>
              arena.node(b) is Sym(n) && n == v
            _ => false
          }
          if is_one_plus_x2 {
            Some(arena.atan(arena.sym(v)))
          } else {
            None
          }
        }
        _ =>
          // Linear substitution (a*x + b)^n
          match linear_coeff(arena, base, v) {
            Some(c) => {
              let inv_c = match arena.node(c) {
                Rat(n, d) => arena.rat(d, n)
                _ => return None
              }
              if exp == -1 {
                Some(arena.mul(inv_c, arena.ln(arena.abs(base))))
              } else {
                let np = exp + 1
                Some(
                  arena.mul(
                    arena.mul(inv_c, arena.rat(1L, np.to_int64())),
                    arena.pow(base, np),
                  ),
                )
              }
            }
            None => None
          }
      }
    Sin(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) => Some(arena.mul(arena.rat(-d, n), arena.cos(u)))
            _ => None
          }
        None => None
      }
    Cos(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) => Some(arena.mul(arena.rat(d, n), arena.sin(u)))
            _ => None
          }
        None => None
      }
    Exp(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) => Some(arena.mul(arena.rat(d, n), arena.exp(u)))
            _ => None
          }
        None => None
      }
    Ln(u) =>
      match arena.node(u) {
        Sym(name) if name == v => Some(arena.sub(arena.mul(u, arena.ln(u)), u))
        _ => None
      }
    Sinh(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) => Some(arena.mul(arena.rat(d, n), arena.cosh(u)))
            _ => None
          }
        None => None
      }
    Cosh(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) => Some(arena.mul(arena.rat(d, n), arena.sinh(u)))
            _ => None
          }
        None => None
      }
    Tanh(u) =>
      match linear_coeff(arena, u, v) {
        Some(c) =>
          match arena.node(c) {
            Rat(n, d) =>
              Some(arena.mul(arena.rat(d, n), arena.ln(arena.cosh(u))))
            _ => None
          }
        None => None
      }
    _ => None
  }
}

///|
/// Symbolic indefinite integration covering elementary rules, rational partial
/// fractions, linear substitution, and bounded Risch-Norman / integration-by-parts search.
pub fn integrate_expr(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  match integrate_expr_depth(arena, id, v, 6) {
    Some(res) => Some(res)
    None => risch_lite(arena, id, v)
  }
}

///|
/// Evaluate definite integral `∫_a^b f(v) dv` using Newton-Leibniz when an antiderivative
/// is found, returning `None` otherwise.
pub fn definite_integrate(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  a : Double,
  b : Double,
) -> Double? {
  match integrate_expr(arena, id, v) {
    Some(antideriv) => {
      let fb = arena.eval(antideriv, Map([(v, b)]))
      let fa = arena.eval(antideriv, Map([(v, a)]))
      Some(fb - fa)
    }
    None => None
  }
}
