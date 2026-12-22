///|
/// Creates an expression arena.
pub fn arena() -> @expr.SymArena {
  @expr.SymArena::new()
}

///|
/// Differentiates an expression with respect to `v`; see `@cas.diff`.
pub fn diff(a : @expr.SymArena, id : @expr.ExprId, v : String) -> @expr.ExprId {
  @cas.diff(a, id, v)
}

///|
/// Returns an antiderivative with respect to `v`, or `None`; see `@cas.integrate`.
pub fn integrate(
  a : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  @cas.integrate(a, id, v)
}

///|
/// Expands an expression into a Taylor polynomial around `x0`; see `@cas.taylor`.
pub fn taylor(
  a : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  order : Int32,
) -> @expr.ExprId {
  @cas.taylor(a, id, v, x0, order)
}

///|
/// Computes the sparse Jacobian of `funcs` over `vars`; see `@codegen.sparse_jacobian`.
pub fn sparse_jacobian(
  a : @expr.SymArena,
  funcs : Array[@expr.ExprId],
  vars : Array[String],
) -> Array[@codegen.SparseEntry] {
  @codegen.sparse_jacobian(a, funcs, vars)
}

///|
/// Parse an infix math expression into `a`; see `@expr.SymArena::parse`.
pub fn parse(
  a : @expr.SymArena,
  input : StringView,
) -> @expr.ExprId raise @expr.SymError {
  a.parse(input)
}

///|
/// Simplify `id` using algebraic identities and optional custom rules; see `@expr.SymArena::simplify`.
pub fn simplify(
  a : @expr.SymArena,
  id : @expr.ExprId,
  custom_rules~ : Array[@expr.RewriteRule] = [],
) -> @expr.ExprId {
  a.simplify(id, custom_rules~)
}

///|
/// Evaluate the symbolic limit `lim_{v -> x0} id`; see `@cas.limit`.
pub fn limit(
  a : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
  x0 : Double,
  dir~ : @cas.LimitDir = Both,
) -> @cas.LimitValue {
  @cas.limit(a, id, v, x0, dir~)
}

///|
/// Compute the symbolic Laplacian `sum_i d^2 f / dx_i^2`; see `@ode.laplacian`.
pub fn laplacian(
  a : @expr.SymArena,
  f : @expr.ExprId,
  coords : Array[String],
) -> @expr.ExprId {
  @ode.laplacian(a, f, coords)
}

///|
/// Compile expressions into an allocation-free double-precision `FloatTape`; see `@codegen.compile_float_tape`.
pub fn float_tape(
  a : @expr.SymArena,
  roots : Array[@expr.ExprId],
  params : Array[String],
) -> @codegen.FloatTape {
  @codegen.compile_float_tape(a, roots, params)
}
