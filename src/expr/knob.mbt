///|
/// Open cost model trait allowing callers to customize expression extraction weights.
pub(open) trait CostModel {
  fn node_cost(Self, SymArena, ExprId) -> Int32
}

///|
/// Default AST structural cost model used during simplification.
#derive(Default, Eq, Debug)
pub(all) struct DefaultCostModel {}

///|
/// Computes the default structural cost of `id` in `arena`.
pub impl CostModel for DefaultCostModel with fn node_cost(_self, arena, id) {
  expr_cost(arena, id)
}

///|
/// Configuration controlling symbolic simplification and e-graph saturation budgets.
#derive(Eq, Debug)
pub(all) struct SimplifyConfig {
  max_iters : Int32
  node_limit : Int32
  use_egraph : Bool
  explanations : Bool
}

///|
/// Default simplification configuration preset.
pub let simplify_preset : SimplifyConfig = {
  max_iters: 8,
  node_limit: 512,
  use_egraph: true,
  explanations: false,
}

///|
/// Merges two `SimplifyConfig` records according to `m`.
pub impl @moonknob.Mergeable for SimplifyConfig with fn merge_into(
  self,
  other,
  m,
  prefix,
) {
  {
    max_iters: m.pick(
      @moonknob.Merge::scoped_name(prefix, "max_iters"),
      self.max_iters,
      Some(other.max_iters),
    ),
    node_limit: m.pick(
      @moonknob.Merge::scoped_name(prefix, "node_limit"),
      self.node_limit,
      Some(other.node_limit),
    ),
    use_egraph: m.pick(
      @moonknob.Merge::scoped_name(prefix, "use_egraph"),
      self.use_egraph,
      Some(other.use_egraph),
    ),
    explanations: m.pick(
      @moonknob.Merge::scoped_name(prefix, "explanations"),
      self.explanations,
      Some(other.explanations),
    ),
  }
}

///|
/// Resolves a `SimplifyConfig` by layering `Preset < config < flat` optional overrides.
pub fn SimplifyConfig::resolve(
  config? : SimplifyConfig,
  max_iters? : Int32,
  node_limit? : Int32,
  use_egraph? : Bool,
  explanations? : Bool,
  wins~ : @moonknob.Wins = Extra,
) -> SimplifyConfig {
  let m = @moonknob.Merge::new(wins)
  let base = match config {
    Some(cfg) => m.combine(simplify_preset, cfg)
    None => simplify_preset
  }
  {
    max_iters: m.pick("max_iters", base.max_iters, max_iters),
    node_limit: m.pick("node_limit", base.node_limit, node_limit),
    use_egraph: m.pick("use_egraph", base.use_egraph, use_egraph),
    explanations: m.pick("explanations", base.explanations, explanations),
  }
}

///|
/// Classifies `SymError` for `@moonward` retry and backpressure policies.
pub impl @moonward.ErrorClassified for SymError with fn error_class(_self) {
  @moonward.ErrorClass::Refused
}
