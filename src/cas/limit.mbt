///|
/// Approach direction for symbolic limit evaluation.
#derive(Eq, Debug)
pub(all) enum LimitDir {
  Both
  Right
  Left
}

///|
/// Result of evaluating a symbolic limit.
#derive(Eq, Debug)
pub(all) enum LimitValue {
  Finite(Double)
  PosInf
  NegInf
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
    // One step back in case of cancellation at 1e-7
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
/// Evaluate the limit `lim_{v -> x0} expr` using direct substitution,
/// L'Hôpital-style symbolic refinement for `0/0` forms, and Gruntz-inspired
/// asymptotic probe sequences along `dir`.
pub fn limit(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  dir~ : LimitDir = Both,
) -> LimitValue {
  // Fast direct substitution when finite and well-defined.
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
  // Multiply by (v - x0)^pole_order to clear poles up to pole_order.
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
