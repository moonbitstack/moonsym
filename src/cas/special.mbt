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

///|
/// Builds the Chebyshev polynomial of the second kind `U_n(x)` via the three-term recurrence.
pub fn chebyshev_u(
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
  let mut u0 = arena.int(1L)
  let mut u1 = arena.mul(arena.int(2L), x)
  for _k = 1; _k < n; _k = _k + 1 {
    let u2 = arena.sub(arena.mul(arena.int(2L), arena.mul(x, u1)), u0)
    u0 = u1
    u1 = u2
  }
  u1
}

///|
/// Computes the symbolic residual `(1 - x^2) P_n''(x) - 2 x P_n'(x) + n(n+1) P_n(x)`
/// of Legendre's differential equation. Evaluates to zero everywhere for every `n >= 0`.
pub fn legendre_ode_residual(
  arena : @expr.SymArena,
  n : Int32,
  v : String,
) -> @expr.ExprId {
  let x = arena.sym(v)
  let p = legendre_p(arena, n, x)
  let dp = diff(arena, p, v)
  let d2p = diff(arena, dp, v)
  let t1 = arena.mul(arena.sub(arena.int(1L), arena.pow(x, 2)), d2p)
  let t2 = arena.mul(arena.mul(arena.int(-2L), x), dp)
  let t3 = arena.mul(arena.int((n * (n + 1)).to_int64()), p)
  arena.simplify(arena.add(t1, arena.add(t2, t3)))
}

///|
/// Power-series evaluation of the Bessel function of the first kind `J_n(x)` for integer `n >= 0`.
pub fn bessel_j_approx(n : Int32, x : Double, terms~ : Int32 = 20) -> Double {
  let nn = if n < 0 { -n } else { n }
  let half_x = x * 0.5
  let mut term = 1.0
  for k = 1; k <= nn; k = k + 1 {
    term = term * half_x / k.to_double()
  }
  let mut sum = term
  let neg_hx2 = -half_x * half_x
  for m = 1; m <= terms; m = m + 1 {
    term = term * neg_hx2 / (m.to_double() * (m + nn).to_double())
    sum = sum + term
    if term.abs() < 1.0e-15 {
      break
    }
  }
  if n < 0 && nn % 2 == 1 {
    -sum
  } else {
    sum
  }
}

///|
/// Lanczos approximation of the Gamma function `Gamma(x)` for `x > 0`.
pub fn gamma_approx(x : Double) -> Double {
  let p : Array[Double] = [
    0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313,
    -176.61502916214059, 12.507343278686905, -0.13857109526572012, 9.9843695780195716e-6,
    1.5056327351493116e-7,
  ]
  let z = x - 1.0
  let mut s = p[0]
  for i = 1; i < p.length(); i = i + 1 {
    s = s + p[i] / (z + i.to_double())
  }
  let t = z + 7.5
  let sqrt_2pi = 2.5066282746310005
  sqrt_2pi * @math.pow(t, z + 0.5) * @math.exp(-t) * s
}

///|
/// Numerical approximation of the digamma function `psi(x) = Gamma'(x) / Gamma(x)`
/// using recurrence shift plus asymptotic series for `x > 0`.
pub fn digamma_approx(x : Double) -> Double {
  let mut xx = x
  let mut res = 0.0
  while xx < 8.0 {
    res = res - 1.0 / xx
    xx = xx + 1.0
  }
  let inv = 1.0 / xx
  let inv2 = inv * inv
  res +
  @math.ln(xx) -
  0.5 * inv -
  inv2 * (1.0 / 12.0 - inv2 * (1.0 / 120.0 - inv2 / 252.0))
}

///|
/// Gaussian mollifier approximation of the Dirac delta distribution `delta_eps(x)`.
pub fn dirac_delta_approx(x : Double, eps~ : Double = 1.0e-3) -> Double {
  let inv_sqrt_pi = 0.5641895835477563
  let u = x / eps
  inv_sqrt_pi / eps * @math.exp(-u * u)
}

///|
/// Composite Simpson numerical inner product `∫_a^b p(v) * q(v) dv` for verifying
/// orthogonal polynomial families.
pub fn ortho_inner(
  arena : @expr.SymArena,
  p : @expr.ExprId,
  q : @expr.ExprId,
  v : String,
  a : Double,
  b : Double,
  steps~ : Int32 = 200,
) -> Double {
  let n = if steps % 2 == 0 { steps } else { steps + 1 }
  let h = (b - a) / n.to_double()
  let eval_fg = fn(x : Double) -> Double {
    let env : Map[String, Double] = Map([(v, x)])
    arena.eval(p, env) * arena.eval(q, env)
  }
  let mut sum = eval_fg(a) + eval_fg(b)
  for k = 1; k < n; k = k + 1 {
    let x = a + h * k.to_double()
    let w = if k % 2 == 0 { 2.0 } else { 4.0 }
    sum = sum + w * eval_fg(x)
  }
  sum * h / 3.0
}
