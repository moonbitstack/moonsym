///|
pub fn arena() -> @expr.SymArena {
  @expr.SymArena::new()
}

///|
pub fn diff(a : @expr.SymArena, id : @expr.ExprId, v : String) -> @expr.ExprId {
  @cas.diff(a, id, v)
}

///|
pub fn integrate(
  a : @expr.SymArena,
  id : @expr.ExprId,
  v : String,
) -> @expr.ExprId? {
  @cas.integrate(a, id, v)
}

///|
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
pub fn sparse_jacobian(
  a : @expr.SymArena,
  funcs : Array[@expr.ExprId],
  vars : Array[String],
) -> Array[@codegen.SparseEntry] {
  @codegen.sparse_jacobian(a, funcs, vars)
}
