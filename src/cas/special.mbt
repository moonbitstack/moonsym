///|
/// Builds the Legendre polynomial `P_n(x)` symbolically via the three-term recurrence.
pub fn legendre_p(
  arena : @expr.SymArena,
  n : Int32,
  x : @expr.ExprId,
) -> @expr.ExprId {
  if n <= 0 {
    return arena.int(1L)
  }
  if n == 1 {
    return x
  }
  let mut p0 = arena.int(1L)
  let mut p1 = x
  for k = 1; k < n; k = k + 1 {
    let kf = (k + 1).to_int64()
    let t1 = arena.mul(arena.rat((2 * k + 1).to_int64(), kf), arena.mul(x, p1))
    let t2 = arena.mul(arena.rat(k.to_int64(), kf), p0)
    let p2 = arena.sub(t1, t2)
    p0 = p1
    p1 = p2
  }
  p1
}

///|
/// Builds the Chebyshev polynomial of the first kind `T_n(x)` via the three-term recurrence.
pub fn chebyshev_t(
  arena : @expr.SymArena,
  n : Int32,
  x : @expr.ExprId,
) -> @expr.ExprId {
  if n <= 0 {
    return arena.int(1L)
  }
  if n == 1 {
    return x
  }
  let mut t0 = arena.int(1L)
  let mut t1 = x
  for _k = 1; _k < n; _k = _k + 1 {
    let t2 = arena.sub(arena.mul(arena.int(2L), arena.mul(x, t1)), t0)
    t0 = t1
    t1 = t2
  }
  t1
}

///|
/// Builds the physicists' Hermite polynomial `H_n(x)` via the three-term recurrence.
pub fn hermite_h(
  arena : @expr.SymArena,
  n : Int32,
  x : @expr.ExprId,
) -> @expr.ExprId {
  if n <= 0 {
    return arena.int(1L)
  }
  if n == 1 {
    return arena.mul(arena.int(2L), x)
  }
  let mut h0 = arena.int(1L)
  let mut h1 = arena.mul(arena.int(2L), x)
  for k = 1; k < n; k = k + 1 {
    let t1 = arena.mul(arena.int(2L), arena.mul(x, h1))
    let t2 = arena.mul(arena.int((2 * k).to_int64()), h0)
    let h2 = arena.sub(t1, t2)
    h0 = h1
    h1 = h2
  }
  h1
}

///|
/// Builds the Laguerre polynomial `L_n(x)` via the three-term recurrence.
pub fn laguerre_l(
  arena : @expr.SymArena,
  n : Int32,
  x : @expr.ExprId,
) -> @expr.ExprId {
  if n <= 0 {
    return arena.int(1L)
  }
  if n == 1 {
    return arena.sub(arena.int(1L), x)
  }
  let mut l0 = arena.int(1L)
  let mut l1 = arena.sub(arena.int(1L), x)
  for k = 1; k < n; k = k + 1 {
    let denom = (k + 1).to_int64()
    let c1 = arena.sub(arena.int((2 * k + 1).to_int64()), x)
    let t1 = arena.mul(arena.rat(1L, denom), arena.mul(c1, l1))
    let t2 = arena.mul(arena.rat(k.to_int64(), denom), l0)
    let l2 = arena.sub(t1, t2)
    l0 = l1
    l1 = l2
  }
  l1
}

///|
/// Builds the Heaviside step function `H(x)` as a symbolic `Piecewise` node.
pub fn heaviside(arena : @expr.SymArena, x : @expr.ExprId) -> @expr.ExprId {
  arena.piecewise([(arena.int(1L), x), (arena.int(0L), arena.int(1L))])
}

///|
/// Computes the exact integer gamma function value `Gamma(n) = (n - 1)!` for `n >= 1`.
pub fn gamma_int(n : Int32) -> Int64 {
  if n <= 1 {
    return 1L
  }
  let mut acc = 1L
  for k = 2; k < n; k = k + 1 {
    acc = acc * k.to_int64()
  }
  acc
}

///|
/// High-accuracy numerical approximation of the Gauss error function `erf(x)`
/// (Abramowitz & Stegun 7.1.26, max error < 1.5e-7).
pub fn erf_approx(x : Double) -> Double {
  let sign = if x < 0.0 { -1.0 } else { 1.0 }
  let ax = x.abs()
  let t = 1.0 / (1.0 + 0.3275911 * ax)
  let poly = (
      ((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736
    ) *
    t +
    0.254829592
  let y = 1.0 - poly * t * @math.exp(-ax * ax)
  sign * y
}

///|
/// High-accuracy numerical approximation of the complementary error function `erfc(x) = 1 - erf(x)`.
pub fn erfc_approx(x : Double) -> Double {
  1.0 - erf_approx(x)
}
