///|
/// Differentiates `id` with respect to the variable `v`.
/// 
/// Applies the sum, product, power, trigonometric, exponential and logarithm
/// rules and returns a simplified expression tree.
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
  }
}

///|
/// Computes an antiderivative of `id` with respect to `v`.
/// 
/// Covers constants, single symbols, sums, constant multiples and the basic
/// power, trigonometric, exponential and logarithm patterns. Returns `None`
/// when no rule applies.
pub fn integrate(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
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
        match integrate(arena, x, v) {
          Some(ix) => acc = arena.add(acc, ix)
          None => return None
        }
      }
      Some(acc)
    }
    Mul(xs) => {
      // Handle constant * integratable(v)
      let mut const_part = arena.int(1L)
      let non_const : Array[@expr.ExprId] = []
      for x in xs {
        match arena.node(x) {
          Rat(_, _) => const_part = arena.mul(const_part, x)
          _ => non_const.push(x)
        }
      }
      if non_const.length() == 0 {
        Some(arena.mul(const_part, arena.sym(v)))
      } else if non_const.length() == 1 {
        match integrate(arena, non_const[0], v) {
          Some(ix) => Some(arena.mul(const_part, ix))
          None => None
        }
      } else {
        None
      }
    }
    Pow(base, exp) =>
      match arena.node(base) {
        Sym(name) =>
          if name == v {
            if exp == -1 {
              Some(arena.ln(base))
            } else {
              let np = exp + 1
              Some(arena.mul(arena.rat(1L, np.to_int64()), arena.pow(base, np)))
            }
          } else {
            Some(arena.mul(id, arena.sym(v)))
          }
        _ => None
      }
    Sin(u) =>
      match arena.node(u) {
        Sym(name) =>
          if name == v {
            Some(arena.mul(arena.int(-1L), arena.cos(u)))
          } else {
            None
          }
        _ => None
      }
    Cos(u) =>
      match arena.node(u) {
        Sym(name) => if name == v { Some(arena.sin(u)) } else { None }
        _ => None
      }
    Exp(u) =>
      match arena.node(u) {
        Sym(name) => if name == v { Some(arena.exp(u)) } else { None }
        _ => None
      }
    _ => None
  }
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
    // Round to nearest 1e-9 rational if integer, else scale by 1_000_000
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
