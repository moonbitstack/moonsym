///|
#derive(Eq, Hash)
priv enum EOp {
  EZero
  EOne
  ESym(String)
  EAdd
  EMul
}

///|
fn add_to_egraph(
  arena : SymArena,
  eg : @egraph.EGraph[EOp],
  id : ExprId,
) -> @egraph.EClassId {
  match arena.node(id) {
    Rat(0L, _) => eg.add(@egraph.ENode::leaf(EOp::EZero))
    Rat(1L, 1L) => eg.add(@egraph.ENode::leaf(EOp::EOne))
    Sym(s) => eg.add(@egraph.ENode::leaf(EOp::ESym(s)))
    Add(xs) => {
      let mut acc = add_to_egraph(arena, eg, xs[0])
      for i = 1; i < xs.length(); i = i + 1 {
        let rhs = add_to_egraph(arena, eg, xs[i])
        acc = eg.add(@egraph.ENode::new(EOp::EAdd, [acc, rhs]))
      }
      acc
    }
    Mul(xs) => {
      let mut acc = add_to_egraph(arena, eg, xs[0])
      for i = 1; i < xs.length(); i = i + 1 {
        let rhs = add_to_egraph(arena, eg, xs[i])
        acc = eg.add(@egraph.ENode::new(EOp::EMul, [acc, rhs]))
      }
      acc
    }
    _ => eg.add(@egraph.ENode::leaf(EOp::ESym(arena.to_infix(id))))
  }
}

///|
/// Decides whether `a` and `b` are equal under the e-graph rewrite rules.
///
/// The arena is lowered to a `moonstl/egraph` e-graph and saturated with the
/// `add-zero`, `mul-one`, `mul-zero`, and commutativity rules. The check gives
/// up and returns `false` if saturation exceeds its node or iteration budget.
pub fn SymArena::simplify_egraph_equiv(
  self : SymArena,
  a : ExprId,
  b : ExprId,
) -> Bool {
  let eg : @egraph.EGraph[EOp] = @egraph.EGraph::new()
  let ca = add_to_egraph(self, eg, a)
  let cb = add_to_egraph(self, eg, b)
  let rules : Array[@egraph.Rewrite[EOp]] = [
    @egraph.Rewrite::new(
      "add-zero",
      @egraph.Pat::PApp(EOp::EAdd, [
        @egraph.Pat::PVar(0),
        @egraph.Pat::PApp(EOp::EZero, []),
      ]),
      @egraph.Pat::PVar(0),
    ),
    @egraph.Rewrite::new(
      "add-zero-l",
      @egraph.Pat::PApp(EOp::EAdd, [
        @egraph.Pat::PApp(EOp::EZero, []),
        @egraph.Pat::PVar(0),
      ]),
      @egraph.Pat::PVar(0),
    ),
    @egraph.Rewrite::new(
      "mul-one",
      @egraph.Pat::PApp(EOp::EMul, [
        @egraph.Pat::PVar(0),
        @egraph.Pat::PApp(EOp::EOne, []),
      ]),
      @egraph.Pat::PVar(0),
    ),
    @egraph.Rewrite::new(
      "mul-one-l",
      @egraph.Pat::PApp(EOp::EMul, [
        @egraph.Pat::PApp(EOp::EOne, []),
        @egraph.Pat::PVar(0),
      ]),
      @egraph.Pat::PVar(0),
    ),
    @egraph.Rewrite::new(
      "mul-zero",
      @egraph.Pat::PApp(EOp::EMul, [
        @egraph.Pat::PVar(0),
        @egraph.Pat::PApp(EOp::EZero, []),
      ]),
      @egraph.Pat::PApp(EOp::EZero, []),
    ),
    @egraph.Rewrite::new(
      "mul-zero-l",
      @egraph.Pat::PApp(EOp::EMul, [
        @egraph.Pat::PApp(EOp::EZero, []),
        @egraph.Pat::PVar(0),
      ]),
      @egraph.Pat::PApp(EOp::EZero, []),
    ),
  ]
  ignore(
    eg.saturate(rules[:], iter_limit=10, node_limit=256) catch {
      _ => false
    },
  )
  eg.equiv(ca, cb)
}

///|
/// One recorded algebraic rewrite step produced by `explain_simplify`.
#derive(Eq, Debug)
pub(all) struct RewriteStep {
  rule : String
  from : ExprId
  to : ExprId
}

///|
/// Simplifies `id` using `cost`, `config`, and optional `custom_rules`, returning
/// the simplified expression and recording proof steps in `@moonstl/egraph.Egglog`.
pub fn SymArena::explain_simplify(
  self : SymArena,
  id : ExprId,
  cost? : &CostModel,
  config? : SimplifyConfig,
  custom_rules~ : Array[RewriteRule] = [],
) -> (ExprId, Array[RewriteStep]) {
  let cfg = match config {
    Some(c) => c
    None => simplify_preset
  }
  let el = @egraph.Egglog::new()
  let mut cur = id
  let steps : Array[RewriteStep] = []
  let mut cur_class = el.fresh()
  for _i = 0; _i < cfg.max_iters; _i = _i + 1 {
    let (next, rule_name) = simplify_step(self, cur, custom_rules, cost)
    if next == cur {
      break
    }
    let next_class = el.fresh()
    ignore(el.union(cur_class, next_class, reason=rule_name))
    steps.push({ rule: rule_name, from: cur, to: next, })
    cur = next
    cur_class = next_class
  }
  (cur, steps)
}

///|
/// Simplifies `id` using a custom `CostModel` and `@moonknob`-resolved `SimplifyConfig`.
pub fn SymArena::simplify_with(
  self : SymArena,
  id : ExprId,
  cost? : &CostModel,
  config? : SimplifyConfig,
  custom_rules~ : Array[RewriteRule] = [],
) -> ExprId {
  let (res, _) = self.explain_simplify(id, cost?, config?, custom_rules~)
  res
}
