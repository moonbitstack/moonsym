///|
/// Monomial order used for polynomial division and Gröbner basis computation.
#derive(Eq, Debug)
pub(all) enum MonomialOrder {
  Lex
  Grlex
  Grevlex
}

///|
fn cmp_terms(
  a : Term,
  b : Term,
  vars : Array[String],
  order : MonomialOrder,
) -> Int32 {
  match order {
    Lex => cmp_lex(a, b, vars)
    Grlex => {
      let da = total_deg(a, vars)
      let db = total_deg(b, vars)
      if da != db {
        if da > db {
          1
        } else {
          -1
        }
      } else {
        cmp_lex(a, b, vars)
      }
    }
    Grevlex => {
      let da = total_deg(a, vars)
      let db = total_deg(b, vars)
      if da != db {
        if da > db {
          1
        } else {
          -1
        }
      } else {
        for i = vars.length() - 1; i >= 0; i = i - 1 {
          let v = vars[i]
          let ea = a.powers.get(v).unwrap_or(0)
          let eb = b.powers.get(v).unwrap_or(0)
          if ea != eb {
            return if ea < eb { 1 } else { -1 }
          }
        }
        0
      }
    }
  }
}

///|
fn leading_term_ord(
  p : Poly,
  vars : Array[String],
  order : MonomialOrder,
) -> Term? {
  if p.terms.length() == 0 {
    return None
  }
  let mut best = p.terms[0]
  for i = 1; i < p.terms.length(); i = i + 1 {
    if cmp_terms(p.terms[i], best, vars, order) > 0 {
      best = p.terms[i]
    }
  }
  Some(best)
}

///|
fn make_monic_ord(
  p : Poly,
  vars : Array[String],
  order : MonomialOrder,
) -> Poly {
  match leading_term_ord(p, vars, order) {
    Some(lt) if lt.num != 0L => {
      let out : Array[Term] = []
      for t in p.terms {
        out.push({ num: t.num * lt.den, den: t.den * lt.num, powers: t.powers, })
      }
      Poly::from_terms(out)
    }
    _ => p
  }
}

///|
fn reduce_ord(
  p_in : Poly,
  divisors : Array[Poly],
  vars : Array[String],
  order : MonomialOrder,
) -> Poly {
  let mut p = p_in
  let rem : Array[Term] = []
  let mut steps = 0
  while !p.is_zero() && steps < 128 {
    steps = steps + 1
    let lt_p = match leading_term_ord(p, vars, order) {
      Some(t) => t
      None => break
    }
    let mut reduced = false
    for d in divisors {
      match leading_term_ord(d, vars, order) {
        Some(lt_d) =>
          match divides(lt_d, lt_p) {
            Some(q_pows) => {
              let factor = Poly::from_terms([
                {
                  num: lt_p.num * lt_d.den,
                  den: lt_p.den * lt_d.num,
                  powers: q_pows,
                },
              ])
              p = p.sub(factor.mul(d))
              reduced = true
              break
            }
            None => ()
          }
        None => ()
      }
    }
    if !reduced {
      rem.push(lt_p)
      p = p.sub(Poly::from_terms([lt_p]))
    }
  }
  Poly::from_terms(rem)
}

///|
/// Compute a monic Gröbner basis under the selected monomial order (`Lex`, `Grlex`, or `Grevlex`)
/// with Buchberger's first (coprime leading monomials) criterion pruning.
pub fn groebner(
  gens : Array[Poly],
  vars : Array[String],
  order~ : MonomialOrder = Lex,
  max_basis~ : Int32 = 128,
) -> Array[Poly] {
  let basis : Array[Poly] = []
  for g in gens {
    if !g.is_zero() {
      basis.push(make_monic_ord(g, vars, order))
    }
  }
  let mut i = 0
  while i < basis.length() {
    let mut j = 0
    while j < i {
      match
        (
          leading_term_ord(basis[i], vars, order),
          leading_term_ord(basis[j], vars, order),
        ) {
        (Some(lt_i), Some(lt_j)) => {
          if coprime_lm(lt_i, lt_j, vars) {
            j = j + 1
            continue
          }
          let lcm = lcm_monomials(lt_i, lt_j, vars)
          let pi_pows : Map[String, Int32] = Map([])
          let pj_pows : Map[String, Int32] = Map([])
          for v, m in lcm {
            let di = m - lt_i.powers.get(v).unwrap_or(0)
            let dj = m - lt_j.powers.get(v).unwrap_or(0)
            if di > 0 {
              pi_pows[v] = di
            }
            if dj > 0 {
              pj_pows[v] = dj
            }
          }
          let s_poly = Poly::from_terms([
              { num: lt_i.den, den: lt_i.num, powers: pi_pows, },
            ])
            .mul(basis[i])
            .sub(
              Poly::from_terms([
                { num: lt_j.den, den: lt_j.num, powers: pj_pows, },
              ]).mul(basis[j]),
            )
          let r = make_monic_ord(
            reduce_ord(s_poly, basis, vars, order),
            vars,
            order,
          )
          if !r.is_zero() && !basis.contains(r) && basis.length() < max_basis {
            basis.push(r)
          }
        }
        _ => ()
      }
      j = j + 1
    }
    i = i + 1
  }
  basis
}

///|
/// Compute a reduced Gröbner basis via Faugère's F4 symbolic preprocessing,
/// sparse Macaulay matrix Gaussian elimination, and inter-reduction.
pub fn groebner_f4(
  gens : Array[Poly],
  vars : Array[String],
  order~ : MonomialOrder = Grevlex,
  max_basis~ : Int32 = 128,
) -> Array[Poly] {
  let basis : Array[Poly] = []
  for g in gens {
    if !g.is_zero() {
      basis.push(make_monic_ord(g, vars, order))
    }
  }
  let pairs : Array[(Poly, Poly)] = []
  for i = 0; i < basis.length(); i = i + 1 {
    for j = 0; j < i; j = j + 1 {
      pairs.push((basis[i], basis[j]))
    }
  }
  let mut steps = 0
  while pairs.length() > 0 && basis.length() < max_basis && steps < 32 {
    steps = steps + 1
    let batch : Array[(Poly, Poly)] = []
    let take = if pairs.length() < 8 { pairs.length() } else { 8 }
    for _k = 0; _k < take; _k = _k + 1 {
      if pairs.pop() is Some(p) {
        batch.push(p)
      }
    }
    let added = f4_macaulay_step(batch, basis, vars, order)
    for np in added {
      if basis.length() >= max_basis {
        break
      }
      let prev_len = basis.length()
      basis.push(np)
      for j = 0; j < prev_len; j = j + 1 {
        match
          (
            leading_term_ord(np, vars, order),
            leading_term_ord(basis[j], vars, order),
          ) {
          (Some(lt_a), Some(lt_b)) if !coprime_lm(lt_a, lt_b, vars) =>
            pairs.push((np, basis[j]))
          _ => ()
        }
      }
    }
  }
  let reduced : Array[Poly] = []
  for i = 0; i < basis.length(); i = i + 1 {
    let others : Array[Poly] = []
    for j = 0; j < basis.length(); j = j + 1 {
      if i != j {
        others.push(basis[j])
      }
    }
    let r = make_monic_ord(
      reduce_ord(basis[i], others, vars, order),
      vars,
      order,
    )
    if !r.is_zero() && !reduced.contains(r) {
      reduced.push(r)
    }
  }
  reduced
}

///|
/// Compute the polynomial resultant of univariate polynomials `p` and `q` in `var_name`
/// via the Sylvester determinant.
pub fn resultant(p : Poly, q : Poly, var_name : String) -> Int64 {
  let pc = to_uni_coeffs(p, var_name)
  let qc = to_uni_coeffs(q, var_name)
  let m = pc.length() - 1
  let n = qc.length() - 1
  if m <= 0 || n <= 0 {
    return 0L
  }
  let dim = m + n
  let mat : Array[Array[(Int64, Int64)]] = []
  for r = 0; r < n; r = r + 1 {
    let row : Array[(Int64, Int64)] = Array::make(dim, (0L, 1L))
    for k = 0; k <= m; k = k + 1 {
      row[r + k] = pc[m - k]
    }
    mat.push(row)
  }
  for r = 0; r < m; r = r + 1 {
    let row : Array[(Int64, Int64)] = Array::make(dim, (0L, 1L))
    for k = 0; k <= n; k = k + 1 {
      row[r + k] = qc[n - k]
    }
    mat.push(row)
  }
  // Exact rational Gaussian elimination for determinant.
  let mut sign = 1L
  let mut det_n = 1L
  let mut det_d = 1L
  for col = 0; col < dim; col = col + 1 {
    let mut piv = -1
    for r = col; r < dim; r = r + 1 {
      if mat[r][col].0 != 0L {
        piv = r
        break
      }
    }
    if piv < 0 {
      return 0L
    }
    if piv != col {
      let tmp = mat[col]
      mat[col] = mat[piv]
      mat[piv] = tmp
      sign = -sign
    }
    let (pn, pd) = mat[col][col]
    let (dn, dd) = norm_rat(det_n * pn, det_d * pd)
    det_n = dn
    det_d = dd
    for r = col + 1; r < dim; r = r + 1 {
      if mat[r][col].0 != 0L {
        let (fn_, fd_) = norm_rat(mat[r][col].0 * pd, mat[r][col].1 * pn)
        for c = col; c < dim; c = c + 1 {
          let (mn, md) = norm_rat(fn_ * mat[col][c].0, fd_ * mat[col][c].1)
          let (rn, rd) = norm_rat(
            mat[r][c].0 * md - mn * mat[r][c].1,
            mat[r][c].1 * md,
          )
          mat[r][c] = (rn, rd)
        }
      }
    }
  }
  sign * det_n / det_d
}
