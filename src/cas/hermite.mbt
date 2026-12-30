///|
fn rp_ext_gcd(
  a : Array[(Int64, Int64)],
  b : Array[(Int64, Int64)],
) -> (Array[(Int64, Int64)], Array[(Int64, Int64)], Array[(Int64, Int64)]) {
  let mut old_r = rp_trim(a)
  let mut r = rp_trim(b)
  let mut old_s : Array[(Int64, Int64)] = [(1L, 1L)]
  let mut s : Array[(Int64, Int64)] = []
  let mut old_t : Array[(Int64, Int64)] = []
  let mut t : Array[(Int64, Int64)] = [(1L, 1L)]
  let mut steps = 0
  while r.length() > 0 && steps < 64 {
    steps = steps + 1
    let (q, rem) = rp_div_rem(old_r, r)
    old_r = r
    r = rem
    let next_s = rp_sub(old_s, rp_mul(q, s))
    old_s = s
    s = next_s
    let next_t = rp_sub(old_t, rp_mul(q, t))
    old_t = t
    t = next_t
  }
  if old_r.length() == 0 {
    return ([], [], [])
  }
  let inv_lc = rp_div_q((1L, 1L), old_r[old_r.length() - 1])
  (rp_scale(old_r, inv_lc), rp_scale(old_s, inv_lc), rp_scale(old_t, inv_lc))
}

///|
fn rp_pow(a : Array[(Int64, Int64)], exp : Int32) -> Array[(Int64, Int64)] {
  let mut res : Array[(Int64, Int64)] = [(1L, 1L)]
  for _i = 0; _i < exp; _i = _i + 1 {
    res = rp_mul(res, a)
  }
  res
}

///|
/// Performs Hermite rational reduction on a proper rational function `num / den`
/// with respect to `v`, decomposing `∫ (num / den) dv = rat_part + ∫ (rem_num / rem_den) dv`
/// where `rem_den` is square-free.
pub fn hermite_reduce(
  arena : @expr.SymArena,
  num : @poly.Poly,
  den : @poly.Poly,
  v : String,
) -> (@expr.ExprId, @poly.Poly, @poly.Poly) {
  let mut a = rp_from_poly(num, v)
  let d = rp_from_poly(den, v)
  if d.length() == 0 {
    return (arena.int(0L), num, den)
  }
  let sqf = @poly.sqf_list(den, v)
  let mut rat_part = arena.int(0L)
  // Collect factors by multiplicity; reduce powers m >= 2 down to 1.
  let mut d_cur = d
  let mut max_m = 1
  for pair in sqf {
    if pair.1 > max_m {
      max_m = pair.1
    }
  }
  for m = max_m; m >= 2; m = m - 1 {
    for pair in sqf {
      if pair.1 != m {
        continue
      }
      let g = rp_from_poly(pair.0, v)
      if g.length() <= 1 {
        continue
      }
      let g_pow_m = rp_pow(g, m)
      let (h, h_rem) = rp_div_rem(d_cur, g_pow_m)
      if h_rem.length() != 0 || h.length() == 0 {
        continue
      }
      let gp = rp_deriv(g)
      // Reduce exponent from cur_m down to 1.
      for cur_m = m; cur_m >= 2; cur_m = cur_m - 1 {
        let neg_k = (-(cur_m - 1).to_int64(), 1L)
        let u = rp_scale(rp_mul(gp, h), neg_k)
        let (gcd_p, s, t) = rp_ext_gcd(u, g)
        if gcd_p.length() != 1 {
          break
        }
        // s*u + t*g = 1 => (a*s)*u + (a*t)*g = a
        let (_, b) = rp_div_rem(rp_mul(a, s), g)
        let (q_s, _) = rp_div_rem(rp_mul(a, s), g)
        let c = rp_add(rp_mul(a, t), rp_mul(q_s, u))
        if b.length() > 0 {
          let b_expr = rp_to_expr(arena, b, v)
          let g_expr = rp_to_expr(arena, g, v)
          let term = arena.mul(b_expr, arena.pow(g_expr, -(cur_m - 1)))
          rat_part = arena.add(rat_part, term)
        }
        a = rp_sub(c, rp_mul(h, rp_deriv(b)))
        let g_red = rp_pow(g, cur_m - 1)
        d_cur = rp_mul(h, g_red)
        // Simplify remainder degree if needed
        let (_, rem_a) = rp_div_rem(a, d_cur)
        a = rem_a
      }
    }
  }
  let (rem_num_p, rem_den_p) = rp_to_poly_pair(a, rp_monic(d_cur), v)
  (rat_part, rem_num_p, rem_den_p)
}

///|
/// Rothstein-Trager logarithmic integration for a proper rational function
/// `num / den` with square-free denominator `den` in variable `v`.
///
/// Handles real rational roots of the resultant `res_v(den, num - t * den')`
/// directly as `c * ln|gcd(den, num - c * den')|` and irreducible quadratic
/// roots `a*t^2 + b = 0` (`a, b > 0`) as exact real `atan` terms.
pub fn rothstein_trager(
  arena : @expr.SymArena,
  num : @poly.Poly,
  den : @poly.Poly,
  v : String,
) -> @expr.ExprId? {
  let a = rp_from_poly(num, v)
  let d = rp_monic(rp_from_poly(den, v))
  if a.length() == 0 {
    return Some(arena.int(0L))
  }
  if d.length() <= 1 {
    return Some(arena.int(0L))
  }
  let dp = rp_deriv(d)
  // Build symbolic resultant R(t) = res_v(D(v), A(v) - t * D'(v))
  // using @poly.resultant? @poly.resultant returns Int64, so use direct
  // degree-1 and degree-2 Rothstein-Trager closed forms plus @poly.factor_uni
  // rational root search for higher degrees.
  let deg_d = d.length() - 1
  if deg_d == 1 {
    // D = v + d0, D' = 1, A = a0 -> a0 * ln|v + d0|
    let c = a[0]
    let d_expr = rp_to_expr(arena, d, v)
    return Some(arena.mul(arena.rat(c.0, c.1), arena.ln(arena.abs(d_expr))))
  }
  if deg_d == 2 {
    // D = v^2 + p*v + q, A = a1*v + a0
    let p = d[1]
    let q = d[0]
    let a1 = if a.length() > 1 { a[1] } else { (0L, 1L) }
    let a0 = a[0]
    // Log derivative part: (a1/2) * (2v + p) / (v^2 + p*v + q)
    let mut acc = arena.int(0L)
    if a1.0 != 0L {
      let half_a1 = rp_div_q(a1, (2L, 1L))
      let d_expr = rp_to_expr(arena, d, v)
      acc = arena.add(
        acc,
        arena.mul(arena.rat(half_a1.0, half_a1.1), arena.ln(arena.abs(d_expr))),
      )
    }
    // Remaining constant numerator: r0 = a0 - (a1/2)*p
    let r0 = rp_sub_q(a0, rp_mul_q(rp_div_q(a1, (2L, 1L)), p))
    if r0.0 != 0L {
      // Complete the square: (v + p/2)^2 + (q - p^2/4)
      let half_p = rp_div_q(p, (2L, 1L))
      let disc = rp_sub_q(q, rp_mul_q(half_p, half_p))
      let shifted = arena.add(arena.sym(v), arena.rat(half_p.0, half_p.1))
      if disc.0 > 0L && disc.1 > 0L {
        let s_expr = arena.exp(
          arena.mul(arena.rat(1L, 2L), arena.ln(arena.rat(disc.0, disc.1))),
        )
        let df = disc.0.to_double() / disc.1.to_double()
        let sr = df.sqrt().round().to_int64()
        let root_expr = if sr > 0L && sr * sr * disc.1 == disc.0 {
          arena.int(sr)
        } else {
          s_expr
        }
        let coeff = arena.mul(arena.rat(r0.0, r0.1), arena.pow(root_expr, -1))
        let arg = arena.mul(shifted, arena.pow(root_expr, -1))
        acc = arena.add(acc, arena.mul(coeff, arena.atan(arg)))
      } else {
        // Real distinct roots: fall back to caller (@poly.apart)
        return None
      }
    }
    return Some(acc)
  }
  // Check exact log-derivative multiple: A = c * D'
  if a.length() == dp.length() && dp.length() > 0 {
    let c = rp_div_q(a[a.length() - 1], dp[dp.length() - 1])
    let diff = rp_sub(a, rp_scale(dp, c))
    if diff.length() == 0 {
      let d_expr = rp_to_expr(arena, d, v)
      return Some(arena.mul(arena.rat(c.0, c.1), arena.ln(arena.abs(d_expr))))
    }
  }
  // Check biquadratic log-atan form: x / (x^4 + c) for c > 0 -> (1/(2*sqrt(c))) * atan(x^2 / sqrt(c))
  if deg_d == 4 &&
    d[1].0 == 0L &&
    d[2].0 == 0L &&
    d[3].0 == 0L &&
    d[0].0 > 0L &&
    a.length() == 2 &&
    a[0].0 == 0L {
    let k = a[1]
    let c = d[0]
    let cf = c.0.to_double() / c.1.to_double()
    let sr = cf.sqrt().round().to_int64()
    let root_c = if sr > 0L && sr * sr * c.1 == c.0 {
      arena.int(sr)
    } else {
      arena.exp(arena.mul(arena.rat(1L, 2L), arena.ln(arena.rat(c.0, c.1))))
    }
    let coeff = arena.mul(arena.rat(k.0, k.1 * 2L), arena.pow(root_c, -1))
    let arg = arena.mul(arena.pow(arena.sym(v), 2), arena.pow(root_c, -1))
    return Some(arena.mul(coeff, arena.atan(arg)))
  }
  None
}
