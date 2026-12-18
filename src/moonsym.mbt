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
