///|
/// Hermite rational reduction and Rothstein-Trager logarithmic integration.
///
/// Works over exact rational univariate polynomials in `v` represented as
/// ascending coefficient pairs `(num, den)`.
fn rp_gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
fn rp_norm(n : Int64, d : Int64) -> (Int64, Int64) {
  if d == 0L || n == 0L {
    return (0L, 1L)
  }
  let s = if d < 0L { -1L } else { 1L }
  let g = rp_gcd_i64(n, d)
  (n * s / g, d * s / g)
}

///|
fn rp_add_q(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
  rp_norm(a.0 * b.1 + b.0 * a.1, a.1 * b.1)
}

///|
fn rp_sub_q(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
  rp_norm(a.0 * b.1 - b.0 * a.1, a.1 * b.1)
}

///|
fn rp_mul_q(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
  rp_norm(a.0 * b.0, a.1 * b.1)
}

///|
fn rp_div_q(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
  rp_norm(a.0 * b.1, a.1 * b.0)
}

///|
fn rp_trim(p : Array[(Int64, Int64)]) -> Array[(Int64, Int64)] {
  let out = p.copy()
  while out.length() > 0 && out[out.length() - 1].0 == 0L {
    let _ = out.pop()
  }
  out
}

///|
fn rp_from_poly(p : @poly.Poly, v : String) -> Array[(Int64, Int64)] {
  let mut deg = 0
  for t in p.terms {
    let e = t.powers.get(v).unwrap_or(0)
    if e > deg {
      deg = e
    }
  }
  let cs : Array[(Int64, Int64)] = Array::make(deg + 1, (0L, 1L))
  for t in p.terms {
    let e = t.powers.get(v).unwrap_or(0)
    cs[e] = rp_add_q(cs[e], (t.num, t.den))
  }
  rp_trim(cs)
}

///|
fn rp_lcm_i64(a : Int64, b : Int64) -> Int64 {
  if a == 0L || b == 0L {
    return 1L
  }
  let xa = if a < 0L { -a } else { a }
  let xb = if b < 0L { -b } else { b }
  xa / rp_gcd_i64(xa, xb) * xb
}

///|
fn rp_to_poly_scaled(
  cs : Array[(Int64, Int64)],
  scale : Int64,
  v : String,
) -> @poly.Poly {
  let x = @poly.Poly::var_sym(v)
  let mut acc = @poly.Poly::zero()
  let mut xp = @poly.Poly::const_int(1L)
  for i = 0; i < cs.length(); i = i + 1 {
    if cs[i].0 != 0L {
      let c = cs[i].0 * (scale / cs[i].1)
      acc = acc.add(@poly.Poly::const_int(c).mul(xp))
    }
    xp = xp.mul(x)
  }
  acc
}

///|
fn rp_den_lcm(cs : Array[(Int64, Int64)]) -> Int64 {
  let mut l = 1L
  for c in cs {
    if c.0 != 0L {
      l = rp_lcm_i64(l, c.1)
    }
  }
  l
}

///|
fn rp_to_poly_pair(
  num : Array[(Int64, Int64)],
  den : Array[(Int64, Int64)],
  v : String,
) -> (@poly.Poly, @poly.Poly) {
  let l = rp_lcm_i64(rp_den_lcm(num), rp_den_lcm(den))
  (rp_to_poly_scaled(num, l, v), rp_to_poly_scaled(den, l, v))
}

///|
fn rp_to_expr(
  arena : @expr.SymArena,
  cs : Array[(Int64, Int64)],
  v : String,
) -> @expr.ExprId {
  let mut acc = arena.int(0L)
  let x = arena.sym(v)
  for i = 0; i < cs.length(); i = i + 1 {
    if cs[i].0 == 0L {
      continue
    }
    let c = arena.rat(cs[i].0, cs[i].1)
    let term = if i == 0 {
      c
    } else if i == 1 {
      arena.mul(c, x)
    } else {
      arena.mul(c, arena.pow(x, i))
    }
    acc = arena.add(acc, term)
  }
  acc
}

///|
fn rp_add(
  a : Array[(Int64, Int64)],
  b : Array[(Int64, Int64)],
) -> Array[(Int64, Int64)] {
  let n = if a.length() > b.length() { a.length() } else { b.length() }
  let out : Array[(Int64, Int64)] = []
  for i = 0; i < n; i = i + 1 {
    let ca = if i < a.length() { a[i] } else { (0L, 1L) }
    let cb = if i < b.length() { b[i] } else { (0L, 1L) }
    out.push(rp_add_q(ca, cb))
  }
  rp_trim(out)
}

///|
fn rp_sub(
  a : Array[(Int64, Int64)],
  b : Array[(Int64, Int64)],
) -> Array[(Int64, Int64)] {
  let n = if a.length() > b.length() { a.length() } else { b.length() }
  let out : Array[(Int64, Int64)] = []
  for i = 0; i < n; i = i + 1 {
    let ca = if i < a.length() { a[i] } else { (0L, 1L) }
    let cb = if i < b.length() { b[i] } else { (0L, 1L) }
    out.push(rp_sub_q(ca, cb))
  }
  rp_trim(out)
}

///|
fn rp_mul(
  a : Array[(Int64, Int64)],
  b : Array[(Int64, Int64)],
) -> Array[(Int64, Int64)] {
  if a.length() == 0 || b.length() == 0 {
    return []
  }
  let out : Array[(Int64, Int64)] = Array::make(
    a.length() + b.length() - 1,
    (0L, 1L),
  )
  for i = 0; i < a.length(); i = i + 1 {
    for j = 0; j < b.length(); j = j + 1 {
      out[i + j] = rp_add_q(out[i + j], rp_mul_q(a[i], b[j]))
    }
  }
  rp_trim(out)
}

///|
fn rp_scale(
  a : Array[(Int64, Int64)],
  s : (Int64, Int64),
) -> Array[(Int64, Int64)] {
  if s.0 == 0L {
    return []
  }
  rp_trim(a.map(fn(c) { rp_mul_q(c, s) }))
}

///|
fn rp_deriv(a : Array[(Int64, Int64)]) -> Array[(Int64, Int64)] {
  if a.length() <= 1 {
    return []
  }
  let out : Array[(Int64, Int64)] = []
  for i = 1; i < a.length(); i = i + 1 {
    out.push(rp_mul_q(a[i], (i.to_int64(), 1L)))
  }
  rp_trim(out)
}

///|
fn rp_div_rem(
  a_in : Array[(Int64, Int64)],
  b_in : Array[(Int64, Int64)],
) -> (Array[(Int64, Int64)], Array[(Int64, Int64)]) {
  let r = rp_trim(a_in)
  let b = rp_trim(b_in)
  if b.length() == 0 || r.length() < b.length() {
    return ([], r)
  }
  let q_len = r.length() - b.length() + 1
  let q : Array[(Int64, Int64)] = Array::make(q_len, (0L, 1L))
  let lb = b[b.length() - 1]
  for shift = q_len - 1; shift >= 0; shift = shift - 1 {
    let idx = shift + b.length() - 1
    if idx < r.length() && r[idx].0 != 0L {
      let fac = rp_div_q(r[idx], lb)
      q[shift] = fac
      for k = 0; k < b.length(); k = k + 1 {
        r[shift + k] = rp_sub_q(r[shift + k], rp_mul_q(fac, b[k]))
      }
    }
  }
  (rp_trim(q), rp_trim(r))
}

///|
fn rp_monic(a : Array[(Int64, Int64)]) -> Array[(Int64, Int64)] {
  let t = rp_trim(a)
  if t.length() == 0 {
    return []
  }
  let lb = t[t.length() - 1]
  t.map(fn(c) { rp_div_q(c, lb) })
}
