///|
/// Differentiates `id` with respect to the variable `v`.
/// 
/// Applies the sum, product, power, trigonometric, hyperbolic, inverse
/// trigonometric, exponential, logarithm, absolute-value and piecewise rules.
pub fn diff(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId {
  match arena.node(id) {
    Rat(_, _) => arena.int(0L)
    Sym(name) => if name == v { arena.int(1L) } else { arena.int(0L) }
    Add(xs) => {
      let mut acc = arena.int(0L)
      for x in xs {
        acc = arena.add(acc, diff(arena, x, v))
      }
      acc
    }
    Mul(xs) => {
      if xs.length() == 0 {
        return arena.int(0L)
      }
      if xs.length() == 1 {
        return diff(arena, xs[0], v)
      }
      let mut acc = arena.int(0L)
      for i = 0; i < xs.length(); i = i + 1 {
        let mut prod = diff(arena, xs[i], v)
        for j = 0; j < xs.length(); j = j + 1 {
          if i != j {
            prod = arena.mul(prod, xs[j])
          }
        }
        acc = arena.add(acc, prod)
      }
      acc
    }
    Pow(base, exp) => {
      if exp == 0 {
        return arena.int(0L)
      }
      let coeff = arena.int(exp.to_int64())
      let p = arena.pow(base, exp - 1)
      let d_base = diff(arena, base, v)
      arena.mul(arena.mul(coeff, p), d_base)
    }
    Sin(u) => arena.mul(arena.cos(u), diff(arena, u, v))
    Cos(u) =>
      arena.mul(arena.mul(arena.int(-1L), arena.sin(u)), diff(arena, u, v))
    Exp(u) => arena.mul(arena.exp(u), diff(arena, u, v))
    Ln(u) => arena.mul(arena.pow(u, -1), diff(arena, u, v))
    Sinh(u) => arena.mul(arena.cosh(u), diff(arena, u, v))
    Cosh(u) => arena.mul(arena.sinh(u), diff(arena, u, v))
    Tanh(u) => {
      let sech2 = arena.sub(arena.int(1L), arena.pow(arena.tanh(u), 2))
      arena.mul(sech2, diff(arena, u, v))
    }
    Asin(u) => {
      let one_m_u2 = arena.sub(arena.int(1L), arena.pow(u, 2))
      arena.mul(
        arena.exp(arena.mul(arena.rat(-1L, 2L), arena.ln(one_m_u2))),
        diff(arena, u, v),
      )
    }
    Acos(u) => {
      let one_m_u2 = arena.sub(arena.int(1L), arena.pow(u, 2))
      arena.mul(
        arena.mul(
          arena.int(-1L),
          arena.exp(arena.mul(arena.rat(-1L, 2L), arena.ln(one_m_u2))),
        ),
        diff(arena, u, v),
      )
    }
    Atan(u) => {
      let denom = arena.add(arena.int(1L), arena.pow(u, 2))
      arena.mul(arena.pow(denom, -1), diff(arena, u, v))
    }
    Abs(u) => {
      let sign = arena.mul(u, arena.pow(arena.abs(u), -1))
      arena.mul(sign, diff(arena, u, v))
    }
    Piecewise(branches) =>
      arena.piecewise(branches.map(fn(br) { (diff(arena, br.0, v), br.1) }))
  }
}

///|
/// Computes an antiderivative of `id` with respect to `v`.
/// 
/// Delegates to `integrate_expr` in `integrate.mbt`, supporting constants,
/// powers, trigonometric/hyperbolic/exponential/logarithm forms, rational
/// partial-fraction integration, integration by parts, and linear substitution.
pub fn integrate(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  integrate_expr(arena, id, v)
}

///|
/// Expands `id` into a Taylor polynomial of degree `order` around `x0`.
/// 
/// Coefficients are exact rationals: integers are kept as is and other values
/// are rounded to six decimal places before dividing by `k!`.
pub fn taylor(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  order : Int32,
) -> @expr.ExprId {
  let mut cur = id
  let mut acc = arena.int(0L)
  let mut fact = 1L
  let env : Map[String, Double] = Map([(v, x0)])
  let x_sym = arena.sym(v)
  for k = 0; k <= order; k = k + 1 {
    if k > 0 {
      fact = fact * k.to_int64()
    }
    let val = arena.eval(cur, env)
    let coeff = if (val - val.round()).abs() < 1.0e-12 {
      arena.rat(val.round().to_int64(), fact)
    } else {
      let scaled = (val * 1000000.0).round().to_int64()
      arena.rat(scaled, 1000000L * fact)
    }
    let dx = if x0 == 0.0 {
      x_sym
    } else {
      let x0_i = (x0 * 1000.0).round().to_int64()
      arena.sub(x_sym, arena.rat(x0_i, 1000L))
    }
    acc = arena.add(acc, arena.mul(coeff, arena.pow(dx, k)))
    cur = diff(arena, cur, v)
  }
  acc
}

///|
/// Runs `smt2_script` through `moonsmt` and reports whether any line of the
/// solver output is `sat`.
/// 
/// Returns `false` when the solver rejects the script.
pub fn check_assumption_sat(smt2_script : String) -> Bool {
  let lines = @moonsmt.solve_smt2(smt2_script[:]) catch { _ => return false }
  for line in lines {
    if line == "sat" {
      return true
    }
  }
  false
}
