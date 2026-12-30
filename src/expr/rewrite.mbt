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
fn eval_cost(arena : SymArena, id : ExprId, cost : &CostModel?) -> Int32 {
  match cost {
    Some(cm) => cm.node_cost(arena, id)
    None => expr_cost(arena, id)
  }
}

///|
fn split_coeff(arena : SymArena, id : ExprId) -> (Int64, Int64, ExprId) {
  match arena.node(id) {
    Mul(xs) if xs.length() >= 2 =>
      match arena.node(xs[0]) {
        Rat(n, d) => {
          let rest = if xs.length() == 2 {
            xs[1]
          } else {
            let tail : Array[ExprId] = []
            for i = 1; i < xs.length(); i = i + 1 {
              tail.push(xs[i])
            }
            arena.intern(ExprNode::Mul(tail))
          }
          (n, d, rest)
        }
        _ => (1L, 1L, id)
      }
    _ => (1L, 1L, id)
  }
}

///|
fn simplify_step(
  arena : SymArena,
  id : ExprId,
  custom_rules : Array[RewriteRule],
  cost : &CostModel?,
) -> (ExprId, String) {
  let node = arena.node(id)
  let base = match node {
    Add(xs) => {
      let mut rat_n = 0L
      let mut rat_d = 1L
      let others : Array[ExprId] = []
      for x in xs {
        let (sx, _) = simplify_step(arena, x, custom_rules, cost)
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
      // Combine like terms with rational coefficients: a*x + b*x -> (a+b)*x
      let counts : Array[(ExprId, Int64, Int64)] = []
      for o in others {
        let (cn, cd, base_o) = split_coeff(arena, o)
        let mut found = false
        for i = 0; i < counts.length(); i = i + 1 {
          if counts[i].0 == base_o {
            let (nn, dd) = norm_rat(
              counts[i].1 * cd + cn * counts[i].2,
              counts[i].2 * cd,
            )
            counts[i] = (base_o, nn, dd)
            found = true
            break
          }
        }
        if !found {
          counts.push((base_o, cn, cd))
        }
      }
      let mut acc = if rat_n != 0L {
        arena.rat(rat_n, rat_d)
      } else {
        arena.int(0L)
      }
      for entry in counts {
        if entry.1 == 0L {
          continue
        }
        let term = if entry.1 == entry.2 {
          entry.0
        } else {
          arena.mul(arena.rat(entry.1, entry.2), entry.0)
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
        let (sx, _) = simplify_step(arena, x, custom_rules, cost)
        match arena.node(sx) {
          Rat(0L, _) => return (arena.int(0L), "mul-zero")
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
      let (sb, _) = simplify_step(arena, b, custom_rules, cost)
      match arena.node(sb) {
        Pow(inner, e2) => arena.pow(inner, e2 * e)
        _ => arena.pow(sb, e)
      }
    }
    Sin(x) => arena.sin(simplify_step(arena, x, custom_rules, cost).0)
    Cos(x) => arena.cos(simplify_step(arena, x, custom_rules, cost).0)
    Exp(x) => {
      let (sx, _) = simplify_step(arena, x, custom_rules, cost)
      match arena.node(sx) {
        Ln(u) => u
        _ => arena.exp(sx)
      }
    }
    Ln(x) => {
      let (sx, _) = simplify_step(arena, x, custom_rules, cost)
      match arena.node(sx) {
        Exp(u) => u
        _ => arena.ln(sx)
      }
    }
    Sinh(x) => arena.sinh(simplify_step(arena, x, custom_rules, cost).0)
    Cosh(x) => arena.cosh(simplify_step(arena, x, custom_rules, cost).0)
    Tanh(x) => arena.tanh(simplify_step(arena, x, custom_rules, cost).0)
    Asin(x) => arena.asin(simplify_step(arena, x, custom_rules, cost).0)
    Acos(x) => arena.acos(simplify_step(arena, x, custom_rules, cost).0)
    Atan(x) => arena.atan(simplify_step(arena, x, custom_rules, cost).0)
    Abs(x) => {
      let (sx, _) = simplify_step(arena, x, custom_rules, cost)
      match arena.node(sx) {
        Abs(inner) => arena.abs(inner)
        _ => arena.abs(sx)
      }
    }
    Piecewise(branches) =>
      arena.piecewise(
        branches.map(fn(br) {
          (
            simplify_step(arena, br.0, custom_rules, cost).0,
            simplify_step(arena, br.1, custom_rules, cost).0,
          )
        }),
      )
    _ => id
  }
  let mut best = base
  let mut best_cost = eval_cost(arena, base, cost)
  let mut rule_name = "fold"
  if arena.node(best) is Add([t1, t2]) {
    match (arena.node(t1), arena.node(t2)) {
      (Pow(a, 2), Pow(b, 2)) =>
        match (arena.node(a), arena.node(b)) {
          (Sin(u), Cos(v)) | (Cos(u), Sin(v)) if u == v => {
            best = arena.int(1L)
            best_cost = eval_cost(arena, best, cost)
            rule_name = "pythagorean"
          }
          _ => ()
        }
      (Pow(a, 2), Mul([c, p2])) | (Mul([c, p2]), Pow(a, 2)) =>
        if arena.node(c) is Rat(-1L, 1L) && arena.node(p2) is Pow(b, 2) {
          match (arena.node(a), arena.node(b)) {
            (Cosh(u), Sinh(v)) if u == v => {
              best = arena.int(1L)
              best_cost = eval_cost(arena, best, cost)
              rule_name = "hyperbolic-pythagorean"
            }
            _ => ()
          }
        }
      _ => ()
    }
  }
  for rule in custom_rules {
    if (rule.apply)(arena, best) is Some(cand) {
      let cc = eval_cost(arena, cand, cost)
      if cc < best_cost {
        best = cand
        best_cost = cc
        rule_name = rule.name
      }
    }
  }
  (best, rule_name)
}

///|
/// Simplify `id` to a lower-cost equivalent expression using algebraic folding,
/// inverse-function cancellation (`exp(ln(x))`, `ln(exp(x))`), Pythagorean and
/// hyperbolic identities, and optional user-supplied `custom_rules`.
pub fn SymArena::simplify(
  self : SymArena,
  id : ExprId,
  custom_rules~ : Array[RewriteRule] = [],
  max_iters~ : Int32 = 8,
) -> ExprId {
  let mut cur = id
  for _i = 0; _i < max_iters; _i = _i + 1 {
    let (next, _) = simplify_step(self, cur, custom_rules, None)
    if next == cur {
      break
    }
    cur = next
  }
  cur
}
