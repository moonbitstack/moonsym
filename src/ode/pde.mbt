///|
/// Symbolic gradient vector `[df/dx_0, df/dx_1, ..., df/dx_{n-1}]`.
pub fn grad(
  arena : @expr.SymArena,
  f : @expr.ExprId,
  coords : Array[String],
) -> Array[@expr.ExprId] {
  coords.map(fn(x) { @cas.diff(arena, f, x) })
}

///|
/// Symbolic divergence `sum_i d(vec[i]) / dx_i`.
pub fn div(
  arena : @expr.SymArena,
  vec : Array[@expr.ExprId],
  coords : Array[String],
) -> @expr.ExprId {
  let n = if vec.length() < coords.length() {
    vec.length()
  } else {
    coords.length()
  }
  let mut acc = arena.int(0L)
  for i = 0; i < n; i = i + 1 {
    acc = arena.add(acc, @cas.diff(arena, vec[i], coords[i]))
  }
  acc
}

///|
/// Symbolic 3D curl `(dFz/dy - dFy/dz, dFx/dz - dFz/dx, dFy/dx - dFx/dy)`.
pub fn curl(
  arena : @expr.SymArena,
  vec3 : Array[@expr.ExprId],
  coords3 : Array[String],
) -> Array[@expr.ExprId] {
  let x = coords3[0]
  let y = coords3[1]
  let z = coords3[2]
  let fx = vec3[0]
  let fy = vec3[1]
  let fz = vec3[2]
  [
    arena.sub(@cas.diff(arena, fz, y), @cas.diff(arena, fy, z)),
    arena.sub(@cas.diff(arena, fx, z), @cas.diff(arena, fz, x)),
    arena.sub(@cas.diff(arena, fy, x), @cas.diff(arena, fx, y)),
  ]
}

///|
/// Symbolic Laplacian `sum_i d^2 f / dx_i^2`.
pub fn laplacian(
  arena : @expr.SymArena,
  f : @expr.ExprId,
  coords : Array[String],
) -> @expr.ExprId {
  let mut acc = arena.int(0L)
  for x in coords {
    let df = @cas.diff(arena, f, x)
    acc = arena.add(acc, @cas.diff(arena, df, x))
  }
  acc
}

///|
/// Symbolic biharmonic operator `∇^4 f = laplacian(laplacian(f))`.
pub fn biharmonic(
  arena : @expr.SymArena,
  f : @expr.ExprId,
  coords : Array[String],
) -> @expr.ExprId {
  laplacian(arena, laplacian(arena, f, coords), coords)
}

///|
/// Symbolic 1D conservation-law PDE residual `du/dt + d(flux)/dx` (e.g., Burgers when `flux = u^2/2`).
pub fn conservation_residual(
  arena : @expr.SymArena,
  u : @expr.ExprId,
  flux : @expr.ExprId,
  t_var : String,
  x_var : String,
) -> @expr.ExprId {
  arena.add(@cas.diff(arena, u, t_var), @cas.diff(arena, flux, x_var))
}
