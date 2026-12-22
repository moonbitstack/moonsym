///|
/// A user-provided algebraic rewrite rule `(name, transform)` applied during simplification.
pub(all) struct RewriteRule {
  name : String
  apply : (SymArena, ExprId) -> ExprId?
}

///|
/// Estimate the structural AST cost of `id` for minimum-cost extraction.
pub fn expr_cost(arena : SymArena, id : ExprId) -> Int32 {
  match arena.node(id) {
    Rat(_, _) | Sym(_) => 1
    Add(xs) | Mul(xs) => {
      let mut s = 1
      for x in xs {
        s = s + expr_cost(arena, x)
      }
      s
    }
    Pow(b, _) => 2 + expr_cost(arena, b)
    Sin(x)
    | Cos(x)
    | Exp(x)
    | Ln(x)
    | Sinh(x)
    | Cosh(x)
    | Tanh(x)
    | Asin(x)
    | Acos(x)
    | Atan(x)
    | Abs(x) => 3 + expr_cost(arena, x)
    Piecewise(branches) => {
      let mut s = 2
      for br in branches {
        s = s + expr_cost(arena, br.0) + expr_cost(arena, br.1)
      }
      s
    }
  }
}

///|
fn simplify_once(
  arena : SymArena,
  id : ExprId,
  custom_rules : Array[RewriteRule],
) -> ExprId {
  let node = arena.node(id)
  let base = match node {
    Add(xs) => {
      let mut rat_n = 0L
      let mut rat_d = 1L
      let others : Array[ExprId] = []
      for x in xs {
        let sx = simplify_once(arena, x, custom_rules)
        match arena.node(sx) {
          Rat(n, d) => {
            let (nn, dd) = norm_rat(rat_n * d + n * rat_d, rat_d * d)
            rat_n = nn
            rat_d = dd
          }
          Add(inner) =>
            for y in inner {
              others.push(y)
            }
          _ => others.push(sx)
        }
      }
      // Combine identical terms: x + x -> 2*x
      let counts : Array[(ExprId, Int64)] = []
      for o in others {
        let mut found = false
        for i = 0; i < counts.length(); i = i + 1 {
          if counts[i].0 == o {
            counts[i] = (o, counts[i].1 + 1L)
            found = true
            break
          }
        }
        if !found {
          counts.push((o, 1L))
        }
      }
      let mut acc = if rat_n != 0L {
        arena.rat(rat_n, rat_d)
      } else {
        arena.int(0L)
      }
      for pair in counts {
        let term = if pair.1 == 1L {
          pair.0
        } else {
          arena.mul(arena.int(pair.1), pair.0)
        }
        acc = arena.add(acc, term)
      }
      acc
    }
    Mul(xs) => {
      let mut rat_n = 1L
      let mut rat_d = 1L
      let others : Array[ExprId] = []
      for x in xs {
        let sx = simplify_once(arena, x, custom_rules)
        match arena.node(sx) {
          Rat(0L, _) => return arena.int(0L)
          Rat(n, d) => {
            let (nn, dd) = norm_rat(rat_n * n, rat_d * d)
            rat_n = nn
            rat_d = dd
          }
          Mul(inner) =>
            for y in inner {
              others.push(y)
            }
          _ => others.push(sx)
        }
      }
      // Combine identical factors: x * x -> x^2
      let pows : Array[(ExprId, Int32)] = []
      for o in others {
        let (base_id, exp) = match arena.node(o) {
          Pow(b, e) => (b, e)
          _ => (o, 1)
        }
        let mut found = false
        for i = 0; i < pows.length(); i = i + 1 {
          if pows[i].0 == base_id {
            pows[i] = (base_id, pows[i].1 + exp)
            found = true
            break
          }
        }
        if !found {
          pows.push((base_id, exp))
        }
      }
      let mut acc = arena.rat(rat_n, rat_d)
      for pair in pows {
        acc = arena.mul(acc, arena.pow(pair.0, pair.1))
      }
      acc
    }
    Pow(b, e) => {
      let sb = simplify_once(arena, b, custom_rules)
      match arena.node(sb) {
        Pow(inner, e2) => arena.pow(inner, e2 * e)
        _ => arena.pow(sb, e)
      }
    }
    Sin(x) => arena.sin(simplify_once(arena, x, custom_rules))
    Cos(x) => arena.cos(simplify_once(arena, x, custom_rules))
    Exp(x) => {
      let sx = simplify_once(arena, x, custom_rules)
      match arena.node(sx) {
        Ln(u) => u
        _ => arena.exp(sx)
      }
    }
    Ln(x) => {
      let sx = simplify_once(arena, x, custom_rules)
      match arena.node(sx) {
        Exp(u) => u
        _ => arena.ln(sx)
      }
    }
    Sinh(x) => arena.sinh(simplify_once(arena, x, custom_rules))
    Cosh(x) => arena.cosh(simplify_once(arena, x, custom_rules))
    Tanh(x) => arena.tanh(simplify_once(arena, x, custom_rules))
    Asin(x) => arena.asin(simplify_once(arena, x, custom_rules))
    Acos(x) => arena.acos(simplify_once(arena, x, custom_rules))
    Atan(x) => arena.atan(simplify_once(arena, x, custom_rules))
    Abs(x) => {
      let sx = simplify_once(arena, x, custom_rules)
      match arena.node(sx) {
        Abs(inner) => arena.abs(inner)
        _ => arena.abs(sx)
      }
    }
    Piecewise(branches) =>
      arena.piecewise(
        branches.map(fn(br) {
          (
            simplify_once(arena, br.0, custom_rules),
            simplify_once(arena, br.1, custom_rules),
          )
        }),
      )
    _ => id
  }
  let mut best = base
  let mut best_cost = expr_cost(arena, base)
  // Built-in algebraic identities: sin^2(u) + cos^2(u) -> 1
  if arena.node(best) is Add([t1, t2]) {
    match (arena.node(t1), arena.node(t2)) {
      (Pow(a, 2), Pow(b, 2)) =>
        match (arena.node(a), arena.node(b)) {
          (Sin(u), Cos(v)) | (Cos(u), Sin(v)) if u == v => {
            best = arena.int(1L)
            best_cost = 1
          }
          _ => ()
        }
      _ => ()
    }
  }
  for rule in custom_rules {
    if (rule.apply)(arena, best) is Some(cand) {
      let cc = expr_cost(arena, cand)
      if cc < best_cost {
        best = cand
        best_cost = cc
      }
    }
  }
  best
}

///|
/// Simplify `id` to a lower-cost equivalent expression using algebraic folding,
/// inverse-function cancellation (`exp(ln(x))`, `ln(exp(x))`), Pythagorean identity,
/// and optional user-supplied `custom_rules`.
pub fn SymArena::simplify(
  self : SymArena,
  id : ExprId,
  custom_rules~ : Array[RewriteRule] = [],
  max_iters~ : Int32 = 8,
) -> ExprId {
  let mut cur = id
  for _i = 0; _i < max_iters; _i = _i + 1 {
    let next = simplify_once(self, cur, custom_rules)
    if next == cur {
      break
    }
    cur = next
  }
  cur
}
