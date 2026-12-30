///|
/// Substitutes every occurrence of symbol `v` in `id` with `replacement`.
fn subst_expr(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  replacement : @expr.ExprId,
) -> @expr.ExprId {
  match arena.node(id) {
    Rat(_, _) => id
    Sym(name) => if name == v { replacement } else { id }
    Add(xs) => {
      let mut acc = arena.int(0L)
      for x in xs {
        acc = arena.add(acc, subst_expr(arena, x, v, replacement))
      }
      acc
    }
    Mul(xs) => {
      let mut acc = arena.int(1L)
      for x in xs {
        acc = arena.mul(acc, subst_expr(arena, x, v, replacement))
      }
      acc
    }
    Pow(b, e) => arena.pow(subst_expr(arena, b, v, replacement), e)
    Sin(x) => arena.sin(subst_expr(arena, x, v, replacement))
    Cos(x) => arena.cos(subst_expr(arena, x, v, replacement))
    Exp(x) => arena.exp(subst_expr(arena, x, v, replacement))
    Ln(x) => arena.ln(subst_expr(arena, x, v, replacement))
    Sinh(x) => arena.sinh(subst_expr(arena, x, v, replacement))
    Cosh(x) => arena.cosh(subst_expr(arena, x, v, replacement))
    Tanh(x) => arena.tanh(subst_expr(arena, x, v, replacement))
    Asin(x) => arena.asin(subst_expr(arena, x, v, replacement))
    Acos(x) => arena.acos(subst_expr(arena, x, v, replacement))
    Atan(x) => arena.atan(subst_expr(arena, x, v, replacement))
    Abs(x) => arena.abs(subst_expr(arena, x, v, replacement))
    Piecewise(branches) =>
      arena.piecewise(
        branches.map(fn(br) {
          (
            subst_expr(arena, br.0, v, replacement),
            subst_expr(arena, br.1, v, replacement),
          )
        }),
      )
  }
}

///|
/// Computes a closed-form symbolic definite integral `∫_a^b f(v) dv` returning `ExprId?`.
pub fn integrate_exact_definite(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  a : @expr.ExprId,
  b : @expr.ExprId,
) -> @expr.ExprId? {
  guard integrate_expr(arena, id, v) is Some(antideriv) else { return None }
  let fb = subst_expr(arena, antideriv, v, b)
  let fa = subst_expr(arena, antideriv, v, a)
  Some(arena.simplify(arena.sub(fb, fa)))
}
