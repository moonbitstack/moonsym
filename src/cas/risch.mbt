///|
/// Risch-Norman / parallel heuristic integration helpers covering:
/// - logarithmic derivative `f'(x) / f(x) -> ln(|f(x)|)`
/// - exponential substitution `f'(x) * exp(f(x)) -> exp(f(x))`
/// - trigonometric substitution `f'(x) * sin/cos(f(x))`
/// - irreducible quadratic denominators `1 / (x^2 + a^2) -> (1/a) * atan(x/a)`
/// - `exp(a*x) * sin(b*x)` and `exp(a*x) * cos(b*x)` closed forms
/// - `x^k * ln(x)` closed form
fn strip_rat_coeff(
  arena : @expr.SymArena,
  id : @expr.ExprId,
) -> (Int64, Int64, @expr.ExprId) {
  match arena.node(id) {
    Rat(n, d) => (n, d, arena.int(1L))
    Mul(xs) => {
      let mut rn = 1L
      let mut rd = 1L
      let mut rest = arena.int(1L)
      for x in xs {
        match arena.node(x) {
          Rat(n, d) => {
            let scaled = arena.rat(rn * n, rd * d)
            match arena.node(scaled) {
              Rat(nn, dd) => {
                rn = nn
                rd = dd
              }
              _ => ()
            }
          }
          _ => rest = arena.mul(rest, x)
        }
      }
      (rn, rd, rest)
    }
    _ => (1L, 1L, id)
  }
}

///|
fn const_ratio(
  arena : @expr.SymArena,
  num : @expr.ExprId,
  den : @expr.ExprId,
  v : String,
) -> (Int64, Int64)? {
  let sn = arena.simplify(num)
  let sd = arena.simplify(den)
  if arena.is_zero(sd) {
    return None
  }
  let (nn, nd, n_rest) = strip_rat_coeff(arena, sn)
  let (dn, dd, d_rest) = strip_rat_coeff(arena, sd)
  if dn == 0L {
    return None
  }
  if is_free_of(arena, n_rest, v) && is_free_of(arena, d_rest, v) {
    if arena.is_zero(arena.simplify(arena.sub(n_rest, d_rest))) {
      let r = arena.rat(nn * dd, nd * dn)
      return match arena.node(r) {
        Rat(rn, rd) => Some((rn, rd))
        _ => None
      }
    }
    return None
  }
  if arena.is_zero(arena.simplify(arena.sub(n_rest, d_rest))) {
    let r = arena.rat(nn * dd, nd * dn)
    return match arena.node(r) {
      Rat(rn, rd) => Some((rn, rd))
      _ => None
    }
  }
  None
}

///|
/// Extracts `a` if `id` simplifies to `a * v` with constant rational `a`, else `None`.
fn as_linear_rat(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> (Int64, Int64)? {
  let du = arena.simplify(diff(arena, id, v))
  match arena.node(du) {
    Rat(n, d) if n != 0L => Some((n, d))
    _ => None
  }
}

///|
/// Attempts `exp(a*x) * sin(b*x)` or `exp(a*x) * cos(b*x)` integration.
fn try_exp_trig(
  arena : @expr.SymArena,
  f1 : @expr.ExprId,
  f2 : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  let (e_arg, trig_node, is_sin) = match (arena.node(f1), arena.node(f2)) {
    (Exp(u), Sin(w)) => (u, w, true)
    (Sin(w), Exp(u)) => (u, w, true)
    (Exp(u), Cos(w)) => (u, w, false)
    (Cos(w), Exp(u)) => (u, w, false)
    _ => return None
  }
  guard as_linear_rat(arena, e_arg, v) is Some((an, ad)) else { return None }
  guard as_linear_rat(arena, trig_node, v) is Some((bn, bd)) else {
    return None
  }
  // a = an/ad, b = bn/bd, denom = a^2 + b^2 = (an^2*bd^2 + bn^2*ad^2) / (ad^2*bd^2)
  let a2_b2_n = an * an * bd * bd + bn * bn * ad * ad
  let a2_b2_d = ad * ad * bd * bd
  if a2_b2_n == 0L {
    return None
  }
  let inv_d = arena.rat(a2_b2_d, a2_b2_n)
  let a_expr = arena.rat(an, ad)
  let b_expr = arena.rat(bn, bd)
  let exp_e = arena.exp(e_arg)
  let sin_w = arena.sin(trig_node)
  let cos_w = arena.cos(trig_node)
  let inner = if is_sin {
    // exp(a*x) * (a*sin(b*x) - b*cos(b*x)) / (a^2 + b^2)
    arena.sub(arena.mul(a_expr, sin_w), arena.mul(b_expr, cos_w))
  } else {
    // exp(a*x) * (a*cos(b*x) + b*sin(b*x)) / (a^2 + b^2)
    arena.add(arena.mul(a_expr, cos_w), arena.mul(b_expr, sin_w))
  }
  Some(arena.mul(inv_d, arena.mul(exp_e, inner)))
}

///|
/// Attempts `1 / (x^2 + c)` for positive rational `c`: `(1/sqrt(c)) * atan(x/sqrt(c))`
/// (exact rational `sqrt(c)` when `c` is a perfect square).
fn try_quad_atan(
  arena : @expr.SymArena,
  base : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  match arena.node(base) {
    Add([t1, t2]) => {
      let (is_x2_1, is_x2_2) = (
        match arena.node(t1) {
          Pow(b, 2) => arena.node(b) is Sym(n) && n == v
          _ => false
        },
        match arena.node(t2) {
          Pow(b, 2) => arena.node(b) is Sym(n) && n == v
          _ => false
        },
      )
      let c_id = if is_x2_1 { t2 } else if is_x2_2 { t1 } else { return None }
      match arena.node(c_id) {
        Rat(cn, cd) if cn > 0L && cd > 0L => {
          let cf = cn.to_double() / cd.to_double()
          let s = cf.sqrt()
          let s_round = s.round().to_int64()
          if s_round > 0L && s_round * s_round * cd == cn {
            let inv_s = arena.rat(1L, s_round)
            return Some(
              arena.mul(inv_s, arena.atan(arena.mul(inv_s, arena.sym(v)))),
            )
          }
          // Generic positive rational c: 1 / sqrt(c) * atan(x / sqrt(c))
          let sqrt_c = arena.exp(arena.mul(arena.rat(1L, 2L), arena.ln(c_id)))
          let inv_sqrt_c = arena.pow(sqrt_c, -1)
          Some(
            arena.mul(
              inv_sqrt_c,
              arena.atan(arena.mul(inv_sqrt_c, arena.sym(v))),
            ),
          )
        }
        _ => None
      }
    }
    _ => None
  }
}

///|
/// Risch-Norman / parallel heuristic integrator for elementary differential towers.
/// Handles log-derivative `f'/f`, chain-rule `f'*exp(f)` / `f'*sin(f)` / `f'*cos(f)`,
/// `exp(a*x)*sin/cos(b*x)`, `x^k * ln(x)`, and irreducible quadratics `1/(x^2 + c)`.
pub fn risch_lite(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  // First check 1 / (x^2 + c)
  match arena.node(id) {
    Pow(base, -1) =>
      if try_quad_atan(arena, base, v) is Some(res) {
        return Some(res)
      }
    _ => ()
  }
  match arena.node(id) {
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
      if non_const.length() == 2 {
        let a = non_const[0]
        let b = non_const[1]
        // Check exp(a*x) * sin/cos(b*x)
        if try_exp_trig(arena, a, b, v) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        // Check x^k * ln(x)
        let try_pow_ln = fn(
          p : @expr.ExprId,
          l : @expr.ExprId,
        ) -> @expr.ExprId? {
          match arena.node(l) {
            Ln(u) if arena.node(u) is Sym(n) && n == v =>
              match arena.node(p) {
                Sym(n2) if n2 == v =>
                  // x^2/2 * ln(x) - x^2/4
                  Some(
                    arena.sub(
                      arena.mul(
                        arena.mul(arena.rat(1L, 2L), arena.pow(u, 2)),
                        l,
                      ),
                      arena.mul(arena.rat(1L, 4L), arena.pow(u, 2)),
                    ),
                  )
                Pow(b2, k) if arena.node(b2) is Sym(n2) && n2 == v && k >= 0 => {
                  let kp1 = (k + 1).to_int64()
                  let p_kp1 = arena.pow(u, k + 1)
                  Some(
                    arena.sub(
                      arena.mul(arena.mul(arena.rat(1L, kp1), p_kp1), l),
                      arena.mul(arena.rat(1L, kp1 * kp1), p_kp1),
                    ),
                  )
                }
                _ => None
              }
            _ => None
          }
        }
        if try_pow_ln(a, b) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        if try_pow_ln(b, a) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        // Check log-derivative: g * f^(-1) where g = c * f'
        let try_log_deriv = fn(
          num_f : @expr.ExprId,
          den_f : @expr.ExprId,
        ) -> @expr.ExprId? {
          match arena.node(den_f) {
            Pow(base, -1) => {
              let db = diff(arena, base, v)
              match const_ratio(arena, num_f, db, v) {
                Some((rn, rd)) =>
                  Some(arena.mul(arena.rat(rn, rd), arena.ln(arena.abs(base))))
                None => None
              }
            }
            _ => None
          }
        }
        if try_log_deriv(a, b) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        if try_log_deriv(b, a) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        // Check chain rule: c * u' * exp(u) / sin(u) / cos(u)
        let try_chain = fn(
          outer : @expr.ExprId,
          inner_factor : @expr.ExprId,
        ) -> @expr.ExprId? {
          match arena.node(outer) {
            Exp(u) => {
              let du = diff(arena, u, v)
              if const_ratio(arena, inner_factor, du, v) is Some((rn, rd)) {
                return Some(arena.mul(arena.rat(rn, rd), outer))
              }
            }
            Sin(u) => {
              let du = diff(arena, u, v)
              if const_ratio(arena, inner_factor, du, v) is Some((rn, rd)) {
                return Some(arena.mul(arena.rat(-rn, rd), arena.cos(u)))
              }
            }
            Cos(u) => {
              let du = diff(arena, u, v)
              if const_ratio(arena, inner_factor, du, v) is Some((rn, rd)) {
                return Some(arena.mul(arena.rat(rn, rd), arena.sin(u)))
              }
            }
            _ => ()
          }
          None
        }
        if try_chain(a, b) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
        if try_chain(b, a) is Some(res) {
          return Some(arena.mul(const_part, res))
        }
      }
      None
    }
    _ => None
  }
}
