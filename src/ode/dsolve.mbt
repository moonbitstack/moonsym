///|
/// Pure symbolic ODE solvers returning closed-form `ExprId` solutions
/// with zero floating-point sampling in exactness checks.
pub fn is_exact_sym(
  arena : @expr.SymArena,
  m : @expr.ExprId,
  n : @expr.ExprId,
  x_var : String,
  y_var : String,
) -> Bool {
  let dmdy = @cas.diff(arena, m, y_var)
  let dndx = @cas.diff(arena, n, x_var)
  arena.is_zero(arena.simplify(arena.sub(dmdy, dndx)))
}

///|
/// Symbolically solves the first-order linear ODE `y' + p(x)*y = q(x)`
/// via the integrating factor `mu(x) = exp(∫p(x) dx)`, returning
/// `y(x) = exp(-∫p) * (C + ∫(q * exp(∫p)))`.
pub fn dsolve_first_order(
  arena : @expr.SymArena,
  p : @expr.ExprId,
  q : @expr.ExprId,
  x_var : String,
  c_var~ : String = "C",
) -> @expr.ExprId? {
  guard @cas.integrate(arena, p, x_var) is Some(ip) else { return None }
  let mu = arena.exp(ip)
  let mu_inv = arena.exp(arena.mul(arena.int(-1L), ip))
  let rhs_integrand = arena.mul(q, mu)
  guard @cas.integrate(arena, rhs_integrand, x_var) is Some(irhs) else {
    return None
  }
  let c = arena.sym(c_var)
  Some(arena.mul(mu_inv, arena.add(irhs, c)))
}

///|
/// Symbolically simplifies `exp(a) * exp(b) -> exp(a + b)` and distributes
/// products over sums of `exp` terms for exact symbolic ODE residual checks.
fn collapse_exps(arena : @expr.SymArena, id : @expr.ExprId) -> @expr.ExprId {
  match arena.node(id) {
    Add(xs) => {
      let mut acc = arena.int(0L)
      for x in xs {
        acc = arena.add(acc, collapse_exps(arena, x))
      }
      arena.simplify(acc)
    }
    Mul(xs) => {
      let mut exp_sum = arena.int(0L)
      let mut has_exp = false
      let others : Array[@expr.ExprId] = []
      for x in xs {
        let cx = collapse_exps(arena, x)
        match arena.node(cx) {
          Exp(u) => {
            exp_sum = arena.add(exp_sum, u)
            has_exp = true
          }
          Add(terms) => {
            // Distribute over one level of Add
            let mut acc = arena.int(0L)
            let mut rest = arena.int(1L)
            let mut seen = false
            for y in xs {
              if !seen && y == x {
                seen = true
                continue
              }
              rest = arena.mul(rest, y)
            }
            for t in terms {
              acc = arena.add(acc, collapse_exps(arena, arena.mul(t, rest)))
            }
            return arena.simplify(acc)
          }
          _ => others.push(cx)
        }
      }
      let mut prod = arena.int(1L)
      for o in others {
        prod = arena.mul(prod, o)
      }
      if has_exp {
        let es = arena.simplify(exp_sum)
        if arena.is_zero(es) {
          arena.simplify(prod)
        } else {
          arena.simplify(arena.mul(prod, arena.exp(es)))
        }
      } else {
        arena.simplify(prod)
      }
    }
    _ => arena.simplify(id)
  }
}

///|
/// Verifies symbolically that `y(x)` satisfies `y' + p(x)*y = q(x)`.
pub fn verify_first_order_linear(
  arena : @expr.SymArena,
  y : @expr.ExprId,
  p : @expr.ExprId,
  q : @expr.ExprId,
  x_var : String,
) -> Bool {
  let dy = @cas.diff(arena, y, x_var)
  let residual = arena.sub(arena.add(dy, arena.mul(p, y)), q)
  arena.is_zero(arena.simplify(collapse_exps(arena, residual)))
}

///|
fn double_to_expr(arena : @expr.SymArena, v : Double) -> @expr.ExprId {
  if (v - v.round()).abs() < 1.0e-11 {
    return arena.int(v.round().to_int64())
  }
  for q = 2L; q <= 120L; q = q + 1L {
    let scaled = v * q.to_double()
    if (scaled - scaled.round()).abs() < 1.0e-10 {
      return arena.rat(scaled.round().to_int64(), q)
    }
  }
  arena.rat((v * 1000000.0).round().to_int64(), 1000000L)
}

///|
/// Returns the symbolic general solution `ExprId` of the homogeneous second-order
/// constant-coefficient ODE `a*y'' + b*y' + c*y = 0` with constants `C1`, `C2`.
pub fn dsolve_second_order_sym(
  arena : @expr.SymArena,
  a : Double,
  b : Double,
  c : Double,
  t_var : String,
) -> @expr.ExprId? {
  if a == 0.0 {
    return None
  }
  let t = arena.sym(t_var)
  let c1 = arena.sym("C1")
  let c2 = arena.sym("C2")
  match solve_second_order_const(a, b, c) {
    RealDistinct(r1~, r2~) => {
      let e1 = arena.mul(c1, arena.exp(arena.mul(double_to_expr(arena, r1), t)))
      let e2 = arena.mul(c2, arena.exp(arena.mul(double_to_expr(arena, r2), t)))
      Some(arena.add(e1, e2))
    }
    RealRepeated(r~) => {
      let er = arena.exp(arena.mul(double_to_expr(arena, r), t))
      Some(arena.mul(arena.add(c1, arena.mul(c2, t)), er))
    }
    ComplexConjugate(alpha~, beta~) => {
      let ea = arena.exp(arena.mul(double_to_expr(arena, alpha), t))
      let bt = arena.mul(double_to_expr(arena, beta), t)
      let osc = arena.add(
        arena.mul(c1, arena.cos(bt)),
        arena.mul(c2, arena.sin(bt)),
      )
      Some(arena.mul(ea, osc))
    }
    FirstOrder(..) => None
  }
}

///|
/// Returns the symbolic general solution `ExprId` of the Euler-Cauchy ODE
/// `a*x^2*y'' + b*x*y' + c*y = 0` for `x > 0` via the substitution `x = exp(t)`.
pub fn dsolve_euler_cauchy(
  arena : @expr.SymArena,
  a : Double,
  b : Double,
  c : Double,
  x_var : String,
) -> @expr.ExprId? {
  if a == 0.0 {
    return None
  }
  // Characteristic equation: a*m^2 + (b - a)*m + c = 0
  let x = arena.sym(x_var)
  let ln_x = arena.ln(x)
  let c1 = arena.sym("C1")
  let c2 = arena.sym("C2")
  match solve_second_order_const(a, b - a, c) {
    RealDistinct(r1~, r2~) => {
      let m1 = double_to_expr(arena, r1)
      let m2 = double_to_expr(arena, r2)
      let t1 = arena.mul(c1, arena.exp(arena.mul(m1, ln_x)))
      let t2 = arena.mul(c2, arena.exp(arena.mul(m2, ln_x)))
      Some(arena.add(t1, t2))
    }
    RealRepeated(r~) => {
      let mr = double_to_expr(arena, r)
      let xr = arena.exp(arena.mul(mr, ln_x))
      Some(arena.mul(arena.add(c1, arena.mul(c2, ln_x)), xr))
    }
    ComplexConjugate(alpha~, beta~) => {
      let ea = arena.exp(arena.mul(double_to_expr(arena, alpha), ln_x))
      let bt = arena.mul(double_to_expr(arena, beta), ln_x)
      let osc = arena.add(
        arena.mul(c1, arena.cos(bt)),
        arena.mul(c2, arena.sin(bt)),
      )
      Some(arena.mul(ea, osc))
    }
    FirstOrder(..) => None
  }
}
