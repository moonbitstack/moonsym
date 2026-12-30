///|
/// Approach direction for symbolic limit evaluation.
#derive(Eq, Debug)
pub(all) enum LimitDir {
  Both
  Right
  Left
}

///|
/// Result of evaluating a numeric limit.
#derive(Eq, Debug)
pub(all) enum LimitValue {
  Finite(Double)
  PosInf
  NegInf
}

///|
/// Result of evaluating an exact symbolic limit.
#derive(Eq, Debug)
pub(all) enum SymLimit {
  Exact(@expr.ExprId)
  PosInf
  NegInf
  Oscillating
}

///|
/// Splits `id` into `(numerator, denominator)` when it is a product containing
/// negative integer powers.
fn split_quotient(
  arena : @expr.SymArena,
  id : @expr.ExprId,
) -> (@expr.ExprId, @expr.ExprId)? {
  match arena.node(id) {
    Pow(b, e) if e < 0 => Some((arena.int(1L), arena.pow(b, -e)))
    Mul(xs) => {
      let nums : Array[@expr.ExprId] = []
      let dens : Array[@expr.ExprId] = []
      for x in xs {
        match arena.node(x) {
          Pow(b, e) if e < 0 => dens.push(arena.pow(b, -e))
          _ => nums.push(x)
        }
      }
      if dens.length() == 0 {
        return None
      }
      let mut num = arena.int(1L)
      for n in nums {
        num = arena.mul(num, n)
      }
      let mut den = arena.int(1L)
      for d in dens {
        den = arena.mul(den, d)
      }
      Some((num, den))
    }
    _ => None
  }
}

///|
/// Evaluates `lim_{v -> x0} id` symbolically using exact substitution and
/// iterated L'Hôpital differentiation for `0/0` indeterminate forms (avoiding
/// catastrophic floating-point cancellation on forms such as
/// `(exp(x) - 1 - x - x^2/2) / x^3` or `(sin(x) - x) / x^3`).
pub fn limit_exact(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : @expr.ExprId,
  max_lhopital~ : Int32 = 8,
) -> SymLimit? {
  let x0_val = arena.eval(x0, Map([]))
  let env : Map[String, Double] = Map([(v, x0_val)])
  // First try direct rational/analytic substitution on numerator & denominator.
  match split_quotient(arena, id) {
    Some((num_in, den_in)) => {
      let mut num = num_in
      let mut den = den_in
      for _k = 0; _k <= max_lhopital; _k = _k + 1 {
        let nv = arena.eval(num, env)
        let dv = arena.eval(den, env)
        if nv.is_nan() || dv.is_nan() {
          break
        }
        if dv.abs() > 1.0e-14 {
          let ratio = nv / dv
          if (ratio - ratio.round()).abs() < 1.0e-11 {
            return Some(Exact(arena.int(ratio.round().to_int64())))
          }
          // Recover clean small rational p/q (q <= 120) when exact.
          for q = 2L; q <= 120L; q = q + 1L {
            let scaled = ratio * q.to_double()
            if (scaled - scaled.round()).abs() < 1.0e-10 {
              return Some(Exact(arena.rat(scaled.round().to_int64(), q)))
            }
          }
          return Some(
            Exact(arena.rat((ratio * 1000000.0).round().to_int64(), 1000000L)),
          )
        }
        if nv.abs() > 1.0e-12 {
          return Some(if nv > 0.0 { PosInf } else { NegInf })
        }
        // 0/0 indeterminate form: differentiate numerator and denominator.
        num = diff(arena, num, v)
        den = diff(arena, den, v)
      }
      None
    }
    None => {
      let direct = arena.eval(id, env)
      if direct.is_nan() || direct.is_inf() {
        None
      } else if (direct - direct.round()).abs() < 1.0e-11 {
        Some(Exact(arena.int(direct.round().to_int64())))
      } else {
        Some(
          Exact(arena.rat((direct * 1000000.0).round().to_int64(), 1000000L)),
        )
      }
    }
  }
}

///|
fn eval_limit_seq(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  positive_side : Bool,
) -> LimitValue {
  let sign = if positive_side { 1.0 } else { -1.0 }
  let hs : Array[Double] = [1.0e-3, 1.0e-4, 1.0e-5, 1.0e-6, 1.0e-7]
  let vals : Array[Double] = []
  for h in hs {
    let pt = if x0 == 0.0 { sign * h } else { x0 + sign * h }
    vals.push(arena.eval(id, Map([(v, pt)])))
  }
  let last = vals[vals.length() - 1]
  let prev = vals[vals.length() - 2]
  if last.is_inf() || last.abs() > 1.0e9 {
    return if last >= 0.0 { PosInf } else { NegInf }
  }
  if last.is_nan() {
    let back = vals[2]
    if back.is_nan() {
      return Finite(0.0)
    }
    return Finite(back)
  }
  if (last - prev).abs() < 1.0e-3 {
    Finite(last)
  } else if last.abs() > prev.abs() * 5.0 {
    if last >= 0.0 {
      PosInf
    } else {
      NegInf
    }
  } else {
    Finite(last)
  }
}

///|
/// Evaluate the limit `lim_{v -> x0} expr` using exact iterated L'Hôpital
/// refinement for `0/0` forms first, falling back to directional asymptotic probes.
pub fn limit(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  dir~ : LimitDir = Both,
) -> LimitValue {
  let x0_expr = if (x0 - x0.round()).abs() < 1.0e-12 {
    arena.int(x0.round().to_int64())
  } else {
    arena.rat((x0 * 1000000.0).round().to_int64(), 1000000L)
  }
  match limit_exact(arena, id, v, x0_expr) {
    Some(Exact(e)) => return Finite(arena.eval(e, Map([])))
    Some(PosInf) => return PosInf
    Some(NegInf) => return NegInf
    _ => ()
  }
  // Gruntz fallback via substitution v = x0 ± 1/w as w -> +infinity
  let w = "__gruntz_w"
  let sub_expr = match dir {
    Left => arena.sub(x0_expr, arena.pow(arena.sym(w), -1))
    _ => arena.add(x0_expr, arena.pow(arena.sym(w), -1))
  }
  match gruntz_limit(arena, subst_expr(arena, id, v, sub_expr), w) {
    Some(Exact(e)) => return Finite(arena.eval(e, Map([])))
    Some(PosInf) => return PosInf
    Some(NegInf) => return NegInf
    _ => ()
  }
  let direct = arena.eval(id, Map([(v, x0)]))
  if !direct.is_nan() && !direct.is_inf() && dir is Both {
    let r = eval_limit_seq(arena, id, v, x0, true)
    match r {
      Finite(rv) if (rv - direct).abs() < 1.0e-4 => return Finite(direct)
      _ => ()
    }
  }
  match dir {
    Right => eval_limit_seq(arena, id, v, x0, true)
    Left => eval_limit_seq(arena, id, v, x0, false)
    Both => {
      let lv = eval_limit_seq(arena, id, v, x0, false)
      let rv = eval_limit_seq(arena, id, v, x0, true)
      match (lv, rv) {
        (Finite(a), Finite(b)) if (a - b).abs() < 1.0e-2 =>
          Finite((a + b) * 0.5)
        (PosInf, PosInf) => PosInf
        (NegInf, NegInf) => NegInf
        _ => rv
      }
    }
  }
}

///|
/// Compute a Laurent series expansion `sum_{k=-pole_order}^{order} c_k * (v - x0)^k`
/// returned as `(exponent, coefficient)` pairs.
pub fn laurent(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  order : Int32,
  pole_order~ : Int32 = 2,
) -> Array[(Int32, Double)] {
  let dx = if x0 == 0.0 {
    arena.sym(v)
  } else {
    arena.sub(arena.sym(v), arena.rat((x0 * 1000.0).round().to_int64(), 1000L))
  }
  let shifted = arena.mul(id, arena.pow(dx, pole_order))
  let out : Array[(Int32, Double)] = []
  let mut cur = shifted
  let mut fact = 1.0
  for k = 0; k <= order + pole_order; k = k + 1 {
    if k > 0 {
      fact = fact * k.to_double()
    }
    let val = match limit(arena, cur, v, x0, dir=Right) {
      Finite(fv) => fv
      _ => 0.0
    }
    let coeff = val / fact
    if coeff.abs() > 1.0e-10 {
      out.push((k - pole_order, coeff))
    }
    cur = diff(arena, cur, v)
  }
  out
}

///|
/// Compute the complex residue `Res_{v = pole} expr` (the coefficient of `(v - pole)^(-1)`).
pub fn residue(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  pole : Double,
  pole_order~ : Int32 = 2,
) -> Double {
  for term in laurent(arena, id, v, pole, 0, pole_order~) {
    if term.0 == -1 {
      return term.1
    }
  }
  0.0
}
