///|
/// Closed-form classification of a constant-coefficient linear ODE.
/// 
/// `RealDistinct`, `RealRepeated` and `ComplexConjugate` describe the roots
/// of the characteristic polynomial of a second-order equation; `FirstOrder`
/// stores the coefficients and printed solution of a first-order equation.
#derive(Eq, Debug)
pub(all) enum OdeSolution {
  RealDistinct(r1~ : Double, r2~ : Double)
  RealRepeated(r~ : Double)
  ComplexConjugate(alpha~ : Double, beta~ : Double)
  FirstOrder(p~ : Double, q~ : Double, expr~ : String)
}

///|
/// Solves `y' + p*y = q` for constants `p` and `q`.
/// 
/// Returns `FirstOrder` with the expression `C*exp(-p*t) + q/p` (steady state
/// is zero when `p` is zero).
pub fn solve_first_order_linear(p : Double, q : Double) -> OdeSolution {
  let steady = if p != 0.0 { q / p } else { 0.0 }
  FirstOrder(p~, q~, expr="C*exp(\{-p}*t) + \{steady}")
}

///|
/// Classifies the roots of the characteristic equation `a*r^2 + b*r + c = 0`.
/// 
/// Roots within `1e-12` of each other are treated as repeated.
pub fn solve_second_order_const(
  a : Double,
  b : Double,
  c : Double,
) -> OdeSolution {
  let disc = b * b - 4.0 * a * c
  let two_a = 2.0 * a
  if disc > 1.0e-12 {
    let s = disc.sqrt()
    RealDistinct(r1=(-b + s) / two_a, r2=(-b - s) / two_a)
  } else if disc < -1.0e-12 {
    let s = (-disc).sqrt()
    ComplexConjugate(alpha=-b / two_a, beta=s / two_a)
  } else {
    RealRepeated(r=-b / two_a)
  }
}

///|
/// Evaluates the solution of the homogeneous equation with initial values
/// `y(0) = y0` and `y'(0) = dy0` at time `t`.
/// 
/// Also accepts a `FirstOrder` solution, in which case `dy0` is ignored.
pub fn eval_second_order_ivp(
  sol : OdeSolution,
  y0 : Double,
  dy0 : Double,
  t : Double,
) -> Double {
  match sol {
    RealDistinct(r1~, r2~) => {
      let denom = r1 - r2
      let c1 = (dy0 - r2 * y0) / denom
      let c2 = y0 - c1
      c1 * @math.exp(r1 * t) + c2 * @math.exp(r2 * t)
    }
    RealRepeated(r~) => {
      let c1 = y0
      let c2 = dy0 - r * y0
      (c1 + c2 * t) * @math.exp(r * t)
    }
    ComplexConjugate(alpha~, beta~) => {
      let c1 = y0
      let c2 = (dy0 - alpha * y0) / beta
      @math.exp(alpha * t) *
      (c1 * @math.cos(beta * t) + c2 * @math.sin(beta * t))
    }
    FirstOrder(p~, q~, ..) => {
      let steady = if p != 0.0 { q / p } else { 0.0 }
      (y0 - steady) * @math.exp(-p * t) + steady
    }
  }
}

///|
/// Formats an expression with `SymArena::to_infix`.
pub fn format_expr(arena : @expr.SymArena, id : @expr.ExprId) -> String {
  arena.to_infix(id)
}
