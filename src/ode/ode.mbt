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

///|
/// Solve a separable first-order ODE `g(y) dy = f(x) dx` symbolically,
/// returning `(G(y), F(x))` such that `G(y) = F(x) + C`.
pub fn solve_separable(
  arena : @expr.SymArena,
  g_y : @expr.ExprId,
  f_x : @expr.ExprId,
  y_var : String,
  x_var : String,
) -> (@expr.ExprId, @expr.ExprId)? {
  match (@cas.integrate(arena, g_y, y_var), @cas.integrate(arena, f_x, x_var)) {
    (Some(lhs), Some(rhs)) => Some((lhs, rhs))
    _ => None
  }
}

///|
/// Verify whether `M(x, y) dx + N(x, y) dy = 0` is an exact differential equation
/// (`dM/dy == dN/dx`) via symbolic simplification first, then numeric sampling.
pub fn is_exact(
  arena : @expr.SymArena,
  m : @expr.ExprId,
  n : @expr.ExprId,
  x_var : String,
  y_var : String,
) -> Bool {
  let dmdy = @cas.diff(arena, m, y_var)
  let dndx = @cas.diff(arena, n, x_var)
  if arena.is_zero(arena.simplify(arena.sub(dmdy, dndx))) {
    return true
  }
  for pt in [(1.0, 2.0), (0.5, -1.5), (2.3, 0.7)] {
    let env : Map[String, Double] = Map([(x_var, pt.0), (y_var, pt.1)])
    if (arena.eval(dmdy, env) - arena.eval(dndx, env)).abs() > 1.0e-7 {
      return false
    }
  }
  true
}

///|
/// Solve an exact ODE `M dx + N dy = 0`, returning a potential function `F(x, y)`
/// such that `F(x, y) = C`.
pub fn solve_exact(
  arena : @expr.SymArena,
  m : @expr.ExprId,
  n : @expr.ExprId,
  x_var : String,
  y_var : String,
) -> @expr.ExprId? {
  if !is_exact(arena, m, n, x_var, y_var) {
    return None
  }
  guard @cas.integrate(arena, m, x_var) is Some(f0) else { return None }
  let df0_dy = @cas.diff(arena, f0, y_var)
  let rem = arena.sub(n, df0_dy)
  guard @cas.integrate(arena, rem, y_var) is Some(h_y) else { return None }
  Some(arena.add(f0, h_y))
}

///|
/// Transform and solve a Bernoulli ODE `y' + p*y = q*y^n` with constant `p`, `q`
/// via substitution `u = y^(1 - n)`, returning the solution for `u(t)`.
pub fn solve_bernoulli(p : Double, q : Double, n : Int32) -> OdeSolution {
  let k = (1 - n).to_double()
  solve_first_order_linear(k * p, k * q)
}

///|
/// Result of solving an n-th order constant-coefficient homogeneous ODE.
#derive(Eq, Debug)
pub struct NthOrderSolution {
  real_roots : Array[Double]
  description : String
}

///|
/// Solve an n-th order constant-coefficient homogeneous ODE `sum c_i y^(i) = 0`
/// (with `coeffs = [c_n, ..., c_1, c_0]`) using companion-matrix QR / Durand-Kerner root finding.
pub fn solve_nth_order_const(coeffs : Array[Double]) -> NthOrderSolution {
  let deg = coeffs.length() - 1
  if deg <= 0 || coeffs[0] == 0.0 {
    return { real_roots: [], description: "trivial", }
  }
  let lead = coeffs[0]
  let norm = coeffs.map(c => c / lead)
  if deg == 1 {
    let r = -norm[1]
    return { real_roots: [r], description: "C1*exp(\{r}*t)", }
  }
  if deg == 2 {
    let sol = solve_second_order_const(1.0, norm[1], norm[2])
    return match sol {
      RealDistinct(r1~, r2~) =>
        {
          real_roots: [r1, r2],
          description: "C1*exp(\{r1}*t) + C2*exp(\{r2}*t)",
        }
      RealRepeated(r~) =>
        { real_roots: [r, r], description: "(C1 + C2*t)*exp(\{r}*t)", }
      ComplexConjugate(alpha~, beta~) =>
        {
          real_roots: [],
          description: "exp(\{alpha}*t)*(C1*cos(\{beta}*t) + C2*sin(\{beta}*t))",
        }
      FirstOrder(..) => { real_roots: [], description: "first-order", }
    }
  }
  // Durand-Kerner real-part iteration for degree >= 3.
  let re : Array[Double] = []
  let im : Array[Double] = []
  for k = 0; k < deg; k = k + 1 {
    let angle = 2.0 * 3.141592653589793 * k.to_double() / deg.to_double() + 0.1
    re.push(0.9 * @math.cos(angle))
    im.push(0.9 * @math.sin(angle))
  }
  for _it = 0; _it < 80; _it = _it + 1 {
    for i = 0; i < deg; i = i + 1 {
      // Evaluate p(z_i)
      let mut pr = norm[0]
      let mut pi = 0.0
      for j = 1; j <= deg; j = j + 1 {
        let nr = pr * re[i] - pi * im[i] + norm[j]
        let ni = pr * im[i] + pi * re[i]
        pr = nr
        pi = ni
      }
      // Product (z_i - z_j)
      let mut dr = 1.0
      let mut di = 0.0
      for j = 0; j < deg; j = j + 1 {
        if i != j {
          let xr = re[i] - re[j]
          let xi = im[i] - im[j]
          let ndr = dr * xr - di * xi
          let ndi = dr * xi + di * xr
          dr = ndr
          di = ndi
        }
      }
      let denom = dr * dr + di * di
      if denom > 1.0e-18 {
        re[i] = re[i] - (pr * dr + pi * di) / denom
        im[i] = im[i] - (pi * dr - pr * di) / denom
      }
    }
  }
  let real_roots : Array[Double] = []
  for i = 0; i < deg; i = i + 1 {
    if im[i].abs() < 1.0e-5 {
      real_roots.push(re[i])
    }
  }
  {
    real_roots,
    description: "nth-order characteristic roots (\{real_roots.length()} real)",
  }
}

///|
/// Solve a 2x2 constant-coefficient linear ODE system `x' = a*x + b*y, y' = c*x + d*y`
/// via the characteristic equation and Laplace/eigenmode evaluation at time `t`.
pub fn solve_laplace_system(
  a : Double,
  b : Double,
  c : Double,
  d : Double,
  x0 : Double,
  y0 : Double,
  t : Double,
) -> (Double, Double) {
  // Trace = a + d, Det = a*d - b*c -> lambda^2 - tr*lambda + det = 0
  let tr = a + d
  let det = a * d - b * c
  let sol = solve_second_order_const(1.0, -tr, det)
  // x'' - tr*x' + det*x = 0 with x'(0) = a*x0 + b*y0
  let dx0 = a * x0 + b * y0
  let dy0 = c * x0 + d * y0
  (
    eval_second_order_ivp(sol, x0, dx0, t),
    eval_second_order_ivp(sol, y0, dy0, t),
  )
}
