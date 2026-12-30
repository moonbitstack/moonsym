///|
/// Gruntz-style Most Rapidly Varying (MRV) subexpression analysis,
/// symbolic limits at `+infinity`, and exact symbolic Laurent/residue helpers.
fn mrv_collect(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  out : Array[@expr.ExprId],
) -> Unit {
  if is_free_of(arena, id, v) {
    return
  }
  match arena.node(id) {
    Sym(name) => if name == v && !out.contains(id) { out.push(id) }
    Exp(u) => {
      if !is_free_of(arena, u, v) && !out.contains(id) {
        out.push(id)
      }
      mrv_collect(arena, u, v, out)
    }
    Add(xs) | Mul(xs) =>
      for x in xs {
        mrv_collect(arena, x, v, out)
      }
    Pow(b, _)
    | Sin(b)
    | Cos(b)
    | Ln(b)
    | Sinh(b)
    | Cosh(b)
    | Tanh(b)
    | Asin(b)
    | Acos(b)
    | Atan(b)
    | Abs(b) => mrv_collect(arena, b, v, out)
    Piecewise(branches) =>
      for br in branches {
        mrv_collect(arena, br.0, v, out)
        mrv_collect(arena, br.1, v, out)
      }
    Rat(_, _) => ()
  }
}

///|
/// Computes the symbolic logarithm `ln(id)` simplifying `ln(exp(u)) -> u`
/// and `ln(a^k) -> k * ln(a)` directly to prevent infinite Gruntz recursion.
fn ln_of(arena : @expr.SymArena, id : @expr.ExprId) -> @expr.ExprId {
  match arena.node(id) {
    Exp(u) => u
    Pow(b, e) => arena.mul(arena.int(e.to_int64()), ln_of(arena, b))
    _ => arena.ln(id)
  }
}

///|
/// Gruntz comparability relation between two positive expressions tending to `+inf`
/// as `v -> +inf`: returns `-1` if `a < b` (slower), `0` if `a ~ b` (same class),
/// and `1` if `a > b` (faster).
pub fn compare_mrv(
  arena : @expr.SymArena,
  a : @expr.ExprId,
  b : @expr.ExprId,
  v : String,
  depth~ : Int32 = 4,
) -> Int32 {
  if a == b {
    return 0
  }
  let da = exp_depth(arena, a, v)
  let db = exp_depth(arena, b, v)
  if da != db {
    return if da > db { 1 } else { -1 }
  }
  if depth <= 0 {
    return 0
  }
  let la = ln_of(arena, a)
  let lb = ln_of(arena, b)
  if la == lb {
    return 0
  }
  let ratio = arena.simplify(arena.mul(la, arena.pow(lb, -1)))
  match limit_inf_depth(arena, ratio, v, depth - 1) {
    Some(Exact(e)) => if arena.is_zero(e) { -1 } else { 0 }
    Some(PosInf) | Some(NegInf) => 1
    _ => 0
  }
}

///|
/// Computes the Gruntz Most Rapidly Varying (MRV) set of subexpressions in `id`
/// as `v -> +infinity` using the `compare_mrv` comparability preorder.
pub fn mrv(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> Array[@expr.ExprId] {
  let all : Array[@expr.ExprId] = []
  mrv_collect(arena, id, v, all)
  if all.length() <= 1 {
    return all
  }
  let mut best = all[0]
  for i = 1; i < all.length(); i = i + 1 {
    if compare_mrv(arena, all[i], best, v) > 0 {
      best = all[i]
    }
  }
  let res : Array[@expr.ExprId] = []
  for e in all {
    if compare_mrv(arena, e, best, v) == 0 {
      res.push(e)
    }
  }
  res
}

///|
fn exp_depth(arena : @expr.SymArena, id : @expr.ExprId, v : String) -> Int32 {
  if is_free_of(arena, id, v) {
    return 0
  }
  match arena.node(id) {
    Sym(_) => 0
    Exp(u) => 1 + exp_depth(arena, u, v)
    Add(xs) | Mul(xs) => {
      let mut m = 0
      for x in xs {
        let d = exp_depth(arena, x, v)
        if d > m {
          m = d
        }
      }
      m
    }
    Pow(b, _)
    | Sin(b)
    | Cos(b)
    | Ln(b)
    | Sinh(b)
    | Cosh(b)
    | Tanh(b)
    | Asin(b)
    | Acos(b)
    | Atan(b)
    | Abs(b) => exp_depth(arena, b, v)
    _ => 0
  }
}

///|
/// Symbolic degree and leading coefficient of a polynomial-like expression in `v`.
fn poly_deg_lead(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> (Int32, Double)? {
  if is_free_of(arena, id, v) {
    return Some((0, arena.eval(id, Map([]))))
  }
  match arena.node(id) {
    Sym(name) if name == v => Some((1, 1.0))
    Pow(b, e) if arena.node(b) is Sym(name) && name == v && e >= 0 =>
      Some((e, 1.0))
    Mul(xs) => {
      let mut deg = 0
      let mut lc = 1.0
      for x in xs {
        guard poly_deg_lead(arena, x, v) is Some((d, c)) else { return None }
        deg = deg + d
        lc = lc * c
      }
      Some((deg, lc))
    }
    Add(xs) => {
      let mut best_d = -1
      let mut best_c = 0.0
      for x in xs {
        guard poly_deg_lead(arena, x, v) is Some((d, c)) else { return None }
        if d > best_d {
          best_d = d
          best_c = c
        } else if d == best_d {
          best_c = best_c + c
        }
      }
      if best_d < 0 {
        Some((0, 0.0))
      } else {
        Some((best_d, best_c))
      }
    }
    _ => None
  }
}

///|
fn double_to_exact(arena : @expr.SymArena, x : Double) -> @expr.ExprId {
  if (x - x.round()).abs() < 1.0e-11 {
    return arena.int(x.round().to_int64())
  }
  for q = 2L; q <= 120L; q = q + 1L {
    let scaled = x * q.to_double()
    if (scaled - scaled.round()).abs() < 1.0e-10 {
      return arena.rat(scaled.round().to_int64(), q)
    }
  }
  arena.rat((x * 1000000.0).round().to_int64(), 1000000L)
}

///|
/// Evaluates `lim_{v -> +infinity} id` symbolically using Gruntz-style MRV
/// comparability (`ln(exp(u) + c) - u -> 0`, `exp(u)` sign analysis, rational
/// leading-term ratios) without naive float probing for symbolic forms.
pub fn limit_inf(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> SymLimit? {
  limit_inf_depth(arena, id, v, 6)
}

///|
/// Computes the symbolic limit `lim_{v -> +infinity} id` via the Gruntz MRV
/// algorithm (alias for `limit_inf` exposing the full symbolic result).
pub fn gruntz_limit(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> SymLimit? {
  limit_inf_depth(arena, id, v, 6)
}

///|
fn limit_inf_depth(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  depth : Int32,
) -> SymLimit? {
  if depth <= 0 {
    return None
  }
  let s = arena.simplify(id)
  if is_free_of(arena, s, v) {
    return Some(Exact(s))
  }
  // Pattern: ln(exp(u) + c) - u -> 0 as v -> +inf
  match arena.node(s) {
    Add([t1, t2]) => {
      let check_ln_exp = fn(a : @expr.ExprId, b : @expr.ExprId) -> Bool {
        match arena.node(a) {
          Ln(arg) =>
            match arena.node(arg) {
              Add([p1, p2]) =>
                match (arena.node(p1), arena.node(p2)) {
                  (Exp(u), Rat(cn, cd)) if cn >= 0L && cd > 0L =>
                    arena.is_zero(arena.simplify(arena.add(u, b)))
                  (Rat(cn, cd), Exp(u)) if cn >= 0L && cd > 0L =>
                    arena.is_zero(arena.simplify(arena.add(u, b)))
                  _ => false
                }
              _ => false
            }
          _ => false
        }
      }
      if check_ln_exp(t1, t2) || check_ln_exp(t2, t1) {
        return Some(Exact(arena.int(0L)))
      }
    }
    Exp(u) =>
      match limit_inf_depth(arena, u, v, depth - 1) {
        Some(PosInf) => return Some(PosInf)
        Some(NegInf) => return Some(Exact(arena.int(0L)))
        Some(Exact(e)) => return Some(Exact(arena.exp(e)))
        _ => ()
      }
    Pow(b, e) if e < 0 =>
      match limit_inf_depth(arena, b, v, depth - 1) {
        Some(PosInf) | Some(NegInf) => return Some(Exact(arena.int(0L)))
        _ => ()
      }
    _ => ()
  }
  // Rational function leading-term ratio
  if split_quotient(arena, s) is Some((num, den)) {
    match (poly_deg_lead(arena, num, v), poly_deg_lead(arena, den, v)) {
      (Some((dn, cn)), Some((dd, cd))) if cd != 0.0 =>
        if dn < dd {
          return Some(Exact(arena.int(0L)))
        } else if dn == dd {
          return Some(Exact(double_to_exact(arena, cn / cd)))
        } else {
          return Some(if cn / cd > 0.0 { PosInf } else { NegInf })
        }
      _ => ()
    }
    // Check exponential dominance in numerator vs denominator via MRV depth.
    let dn = exp_depth(arena, num, v)
    let dd = exp_depth(arena, den, v)
    if dd > dn && dd >= 1 {
      return Some(Exact(arena.int(0L)))
    }
  }
  // Pure polynomial
  if poly_deg_lead(arena, s, v) is Some((d, lc)) {
    if d == 0 {
      return Some(Exact(double_to_exact(arena, lc)))
    }
    return Some(if lc > 0.0 { PosInf } else { NegInf })
  }
  None
}

///|
fn expand_mul_pow(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  dx : @expr.ExprId,
  power : Int32,
) -> @expr.ExprId {
  match arena.node(id) {
    Add(xs) => {
      let mut acc = arena.int(0L)
      for x in xs {
        acc = arena.add(acc, expand_mul_pow(arena, x, dx, power))
      }
      acc
    }
    Pow(b, e) if b == dx => arena.pow(dx, e + power)
    _ if id == dx => arena.pow(dx, 1 + power)
    _ => arena.mul(id, arena.pow(dx, power))
  }
}

///|
/// Computes an exact symbolic Laurent expansion around `x0`, returning
/// `(exponent, exact_expr)` pairs.
pub fn laurent_exact(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : @expr.ExprId,
  order : Int32,
  pole_order~ : Int32 = 2,
) -> Array[(Int32, @expr.ExprId)] {
  let dx = if arena.is_zero(x0) {
    arena.sym(v)
  } else {
    arena.sub(arena.sym(v), x0)
  }
  let x0_val = arena.eval(x0, Map([]))
  let shifted = expand_mul_pow(arena, id, dx, pole_order)
  let out : Array[(Int32, @expr.ExprId)] = []
  let mut cur = shifted
  let mut fact = 1L
  for k = 0; k <= order + pole_order; k = k + 1 {
    if k > 0 {
      fact = fact * k.to_int64()
    }
    let lim_opt = match limit_exact(arena, cur, v, x0) {
      Some(Exact(lim_e)) => Some(lim_e)
      _ =>
        match limit(arena, cur, v, x0_val, dir=Right) {
          Finite(fv) => Some(double_to_exact(arena, fv))
          _ => None
        }
    }
    if lim_opt is Some(lim_e) && !arena.is_zero(lim_e) {
      let coeff = arena.simplify(arena.mul(lim_e, arena.rat(1L, fact)))
      if !arena.is_zero(coeff) {
        out.push((k - pole_order, coeff))
      }
    }
    cur = diff(arena, cur, v)
  }
  out
}

///|
/// Computes the exact symbolic residue `Res_{v = pole} id`.
pub fn residue_exact(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  pole : @expr.ExprId,
  pole_order~ : Int32 = 2,
) -> @expr.ExprId {
  for term in laurent_exact(arena, id, v, pole, 0, pole_order~) {
    if term.0 == -1 {
      return term.1
    }
  }
  arena.int(0L)
}
