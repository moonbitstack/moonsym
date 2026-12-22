///|
/// Convert a univariate `Poly` in `var_name` into ascending coefficient pairs `(num, den)`.
fn to_uni_coeffs(p : Poly, var_name : String) -> Array[(Int64, Int64)] {
  let mut deg = 0
  for t in p.terms {
    let e = t.powers.get(var_name).unwrap_or(0)
    if e > deg {
      deg = e
    }
  }
  let cs : Array[(Int64, Int64)] = Array::make(deg + 1, (0L, 1L))
  for t in p.terms {
    let e = t.powers.get(var_name).unwrap_or(0)
    let (pn, pd) = cs[e]
    cs[e] = norm_rat(pn * t.den + t.num * pd, pd * t.den)
  }
  while cs.length() > 0 && cs[cs.length() - 1].0 == 0L {
    let _ = cs.pop()
  }
  cs
}

///|
fn from_uni_coeffs(cs : Array[(Int64, Int64)], var_name : String) -> Poly {
  let terms : Array[Term] = []
  for i = 0; i < cs.length(); i = i + 1 {
    if cs[i].0 != 0L {
      let powers : Map[String, Int32] = Map([])
      if i > 0 {
        powers[var_name] = i
      }
      terms.push({ num: cs[i].0, den: cs[i].1, powers, })
    }
  }
  Poly::from_terms(terms)
}

///|
fn uni_div_rem(
  a_in : Array[(Int64, Int64)],
  b_in : Array[(Int64, Int64)],
) -> (Array[(Int64, Int64)], Array[(Int64, Int64)]) {
  let r = a_in.copy()
  let b = b_in.copy()
  while r.length() > 0 && r[r.length() - 1].0 == 0L {
    let _ = r.pop()
  }
  while b.length() > 0 && b[b.length() - 1].0 == 0L {
    let _ = b.pop()
  }
  if b.length() == 0 || r.length() < b.length() {
    return ([], r)
  }
  let q_len = r.length() - b.length() + 1
  let q : Array[(Int64, Int64)] = Array::make(q_len, (0L, 1L))
  let lead_b = b[b.length() - 1]
  for shift = q_len - 1; shift >= 0; shift = shift - 1 {
    let idx = shift + b.length() - 1
    if idx < r.length() && r[idx].0 != 0L {
      let fac = norm_rat(r[idx].0 * lead_b.1, r[idx].1 * lead_b.0)
      q[shift] = fac
      for k = 0; k < b.length(); k = k + 1 {
        let sub = norm_rat(fac.0 * b[k].0, fac.1 * b[k].1)
        let cur = r[shift + k]
        r[shift + k] = norm_rat(cur.0 * sub.1 - sub.0 * cur.1, cur.1 * sub.1)
      }
    }
  }
  while r.length() > 0 && r[r.length() - 1].0 == 0L {
    let _ = r.pop()
  }
  while q.length() > 0 && q[q.length() - 1].0 == 0L {
    let _ = q.pop()
  }
  (q, r)
}

///|
fn uni_monic(cs : Array[(Int64, Int64)]) -> Array[(Int64, Int64)] {
  if cs.length() == 0 {
    return []
  }
  let lead = cs[cs.length() - 1]
  if lead.0 == 0L {
    return []
  }
  cs.map(c => norm_rat(c.0 * lead.1, c.1 * lead.0))
}

///|
/// Compute the monic greatest common divisor of two univariate polynomials in `var_name`.
pub fn poly_gcd(a : Poly, b : Poly, var_name : String) -> Poly {
  let mut u = to_uni_coeffs(a, var_name)
  let mut v = to_uni_coeffs(b, var_name)
  let mut steps = 0
  while v.length() > 0 && steps < 64 {
    steps = steps + 1
    let (_, r) = uni_div_rem(u, v)
    u = v
    v = r
  }
  from_uni_coeffs(uni_monic(u), var_name)
}

///|
fn uni_deriv(cs : Array[(Int64, Int64)]) -> Array[(Int64, Int64)] {
  if cs.length() <= 1 {
    return []
  }
  let out : Array[(Int64, Int64)] = []
  for i = 1; i < cs.length(); i = i + 1 {
    out.push(norm_rat(cs[i].0 * i.to_int64(), cs[i].1))
  }
  out
}

///|
/// Compute square-free decomposition `[(factor_i, multiplicity_i)]` of a univariate polynomial.
pub fn sqf_list(p : Poly, var_name : String) -> Array[(Poly, Int32)] {
  let cs = to_uni_coeffs(p, var_name)
  if cs.length() <= 1 {
    return []
  }
  let out : Array[(Poly, Int32)] = []
  let mut f = uni_monic(cs)
  let mut k = 1
  while f.length() > 1 && k <= 16 {
    let df = uni_deriv(f)
    if df.length() == 0 {
      break
    }
    let g = to_uni_coeffs(
      poly_gcd(
        from_uni_coeffs(f, var_name),
        from_uni_coeffs(df, var_name),
        var_name,
      ),
      var_name,
    )
    let (w, _) = uni_div_rem(f, g)
    let wm = uni_monic(w)
    if wm.length() > 1 {
      let mut prev_deg = g.length()
      let mut mult = 1
      let mut rem_g = g
      while prev_deg > 1 {
        let dg = uni_deriv(rem_g)
        let gg = to_uni_coeffs(
          poly_gcd(
            from_uni_coeffs(rem_g, var_name),
            from_uni_coeffs(dg, var_name),
            var_name,
          ),
          var_name,
        )
        let (sub_f, sub_r) = uni_div_rem(rem_g, wm)
        if sub_r.length() == 0 && sub_f.length() >= 1 {
          rem_g = sub_f
          mult = mult + 1
          prev_deg = rem_g.length()
        } else {
          let _ = gg
          break
        }
      }
      out.push((from_uni_coeffs(wm, var_name), mult))
      f = uni_monic(rem_g)
    } else {
      break
    }
    k = k + 1
  }
  out
}

///|
fn divisors_i64(n_in : Int64) -> Array[Int64] {
  let n = if n_in < 0L { -n_in } else { n_in }
  if n == 0L {
    return [1L]
  }
  let out : Array[Int64] = []
  let mut d = 1L
  while d * d <= n && d <= 256L {
    if n % d == 0L {
      out.push(d)
      if d != n / d {
        out.push(n / d)
      }
    }
    d = d + 1L
  }
  out
}

///|
/// Factor a univariate polynomial over the rationals using square-free decomposition
/// and the rational root theorem (extracting linear factors `(q*x - p)`).
pub fn factor_uni(p : Poly, var_name : String) -> (Int64, Int64, Array[Poly]) {
  let cs = to_uni_coeffs(p, var_name)
  if cs.length() == 0 {
    return (0L, 1L, [])
  }
  let lead = cs[cs.length() - 1]
  let mut cur = uni_monic(cs)
  let factors : Array[Poly] = []
  // Pull out powers of x.
  while cur.length() > 1 && cur[0].0 == 0L {
    factors.push(Poly::var_sym(var_name))
    let next : Array[(Int64, Int64)] = []
    for i = 1; i < cur.length(); i = i + 1 {
      next.push(cur[i])
    }
    cur = next
  }
  // Clear denominators to search integer rational roots.
  let mut found = true
  while found && cur.length() > 1 {
    found = false
    let mut lcm_d = 1L
    for c in cur {
      lcm_d = lcm_d / gcd_i64(lcm_d, c.1) * c.1
    }
    let ints = cur.map(c => c.0 * (lcm_d / c.1))
    let c0 = ints[0]
    let cn = ints[ints.length() - 1]
    let p_divs = divisors_i64(c0)
    let q_divs = divisors_i64(cn)
    for pd in p_divs {
      if found {
        break
      }
      for qd in q_divs {
        if found {
          break
        }
        for sign in [1L, -1L] {
          let r_num = pd * sign
          let r_den = qd
          let lin = [norm_rat(-r_num, r_den), (1L, 1L)]
          let (q, rem) = uni_div_rem(cur, lin)
          if rem.length() == 0 {
            factors.push(from_uni_coeffs(lin, var_name))
            cur = uni_monic(q)
            found = true
            break
          }
        }
      }
    }
  }
  if cur.length() > 1 {
    factors.push(from_uni_coeffs(cur, var_name))
  }
  (lead.0, lead.1, factors)
}

///|
/// Factor a polynomial `p` over the rationals in its primary variable (or return `[p]` if multivariate).
pub fn factor(p : Poly, var_name : String) -> Array[Poly] {
  let (ln, ld, fs) = factor_uni(p, var_name)
  if fs.length() == 0 {
    return []
  }
  if ln == ld {
    fs
  } else {
    let out = fs.copy()
    let c = Poly::from_terms([{ num: ln, den: ld, powers: Map([]), }])
    out[0] = c.mul(out[0])
    out
  }
}

///|
/// Exact rational function `num / den`.
#derive(Eq, Debug)
pub struct RationalFunc {
  num : Poly
  den : Poly
}

///|
/// Combine two rational functions `a/b + c/d` over a common denominator.
pub fn together(f : RationalFunc, g : RationalFunc) -> RationalFunc {
  { num: f.num.mul(g.den).add(g.num.mul(f.den)), den: f.den.mul(g.den), }
}

///|
/// A single partial fraction term `coeff / (var_name - root)^power`.
#derive(Eq, Debug)
pub(all) struct PartialFractionTerm {
  num : Int64
  den : Int64
  root_num : Int64
  root_den : Int64
  power : Int32
}

///|
/// Compute partial fraction decomposition of a proper rational function `num / den`
/// over distinct linear rational roots of `den` in `var_name`.
pub fn apart(
  num : Poly,
  den : Poly,
  var_name : String,
) -> (Poly, Array[PartialFractionTerm]) {
  let nc = to_uni_coeffs(num, var_name)
  let dc = to_uni_coeffs(den, var_name)
  let (poly_part_c, rem_c) = uni_div_rem(nc, dc)
  let poly_part = from_uni_coeffs(poly_part_c, var_name)
  let (ln, ld, factors) = factor_uni(den, var_name)
  if factors.length() == 0 {
    return (poly_part, [])
  }
  let terms : Array[PartialFractionTerm] = []
  let inv_lead = norm_rat(ld, ln)
  // Heaviside cover-up rule for simple linear factors (x - r).
  for i = 0; i < factors.length(); i = i + 1 {
    let fc = to_uni_coeffs(factors[i], var_name)
    if fc.length() == 2 && fc[1].0 == fc[1].1 {
      let r_num = -fc[0].0
      let r_den = fc[0].1
      let eval_poly = fn(cs : Array[(Int64, Int64)]) -> (Int64, Int64) {
        let mut acc = (0L, 1L)
        for k = cs.length() - 1; k >= 0; k = k - 1 {
          let mul = norm_rat(acc.0 * r_num, acc.1 * r_den)
          acc = norm_rat(mul.0 * cs[k].1 + cs[k].0 * mul.1, mul.1 * cs[k].1)
        }
        acc
      }
      let num_val = eval_poly(rem_c)
      let mut denom_val = (1L, 1L)
      for j = 0; j < factors.length(); j = j + 1 {
        if i != j {
          let v = eval_poly(to_uni_coeffs(factors[j], var_name))
          denom_val = norm_rat(denom_val.0 * v.0, denom_val.1 * v.1)
        }
      }
      if denom_val.0 != 0L {
        let coeff = norm_rat(
          num_val.0 * denom_val.1 * inv_lead.0,
          num_val.1 * denom_val.0 * inv_lead.1,
        )
        terms.push({
          num: coeff.0,
          den: coeff.1,
          root_num: r_num,
          root_den: r_den,
          power: 1,
        })
      }
    }
  }
  (poly_part, terms)
}
