///|
/// A single monomial with an exact rational coefficient.
/// 
/// `powers` maps variable names to positive exponents; absent variables have
/// exponent zero.
#derive(Eq, Debug)
pub struct Term {
  num : Int64
  den : Int64
  powers : Map[String, Int32]
}

///|
/// A multivariate polynomial stored as a normalized list of terms.
/// 
/// Terms are merged by monomial and sorted by descending monomial key.
#derive(Eq, Debug)
pub struct Poly {
  terms : Array[Term]
}

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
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
fn norm_rat(n : Int64, d : Int64) -> (Int64, Int64) {
  let sign = if d < 0L { -1L } else { 1L }
  let g = gcd_i64(n, d)
  (n * sign / g, d * sign / g)
}

///|
fn term_key(powers : Map[String, Int32]) -> String {
  let items : Array[(String, Int32)] = []
  for k, v in powers {
    if v != 0 {
      items.push((k, v))
    }
  }
  items.sort_by(fn(a, b) { a.0.compare(b.0) })
  let buf = StringBuilder()
  for item in items {
    buf.write_string(item.0)
    buf.write_char('^')
    buf.write_string(item.1.to_string())
    buf.write_char('*')
  }
  buf.to_string()
}

///|
/// Returns the zero polynomial.
pub fn Poly::zero() -> Poly {
  { terms: [], }
}

///|
/// Normalizes `raw` into a polynomial.
/// 
/// Zero terms are dropped, like monomials are combined with rational
/// arithmetic, and the result is sorted deterministically.
pub fn Poly::from_terms(raw : Array[Term]) -> Poly {
  let merged : Map[String, Term] = Map([])
  for t in raw {
    if t.num == 0L {
      continue
    }
    let clean_p : Map[String, Int32] = Map([])
    for k, v in t.powers {
      if v != 0 {
        clean_p[k] = v
      }
    }
    let k = term_key(clean_p)
    match merged.get(k) {
      Some(prev) => {
        let (nn, dd) = norm_rat(
          prev.num * t.den + t.num * prev.den,
          prev.den * t.den,
        )
        merged[k] = { num: nn, den: dd, powers: clean_p, }
      }
      None => {
        let (nn, dd) = norm_rat(t.num, t.den)
        merged[k] = { num: nn, den: dd, powers: clean_p, }
      }
    }
  }
  let out : Array[Term] = []
  for _, t in merged {
    if t.num != 0L {
      out.push(t)
    }
  }
  out.sort_by(fn(a, b) { term_key(b.powers).compare(term_key(a.powers)) })
  { terms: out, }
}

///|
/// Returns the constant polynomial `n`.
pub fn Poly::const_int(n : Int64) -> Poly {
  if n == 0L {
    Poly::zero()
  } else {
    Poly::from_terms([{ num: n, den: 1L, powers: Map([]), }])
  }
}

///|
/// Returns the single-variable polynomial `name`.
pub fn Poly::var_sym(name : String) -> Poly {
  Poly::from_terms([{ num: 1L, den: 1L, powers: Map([(name, 1)]), }])
}

///|
/// Adds two polynomials.
pub fn Poly::add(self : Poly, other : Poly) -> Poly {
  let all : Array[Term] = []
  for t in self.terms {
    all.push(t)
  }
  for t in other.terms {
    all.push(t)
  }
  Poly::from_terms(all)
}

///|
/// Subtracts `other` from `self`.
pub fn Poly::sub(self : Poly, other : Poly) -> Poly {
  let all : Array[Term] = []
  for t in self.terms {
    all.push(t)
  }
  for t in other.terms {
    all.push({ num: -t.num, den: t.den, powers: t.powers, })
  }
  Poly::from_terms(all)
}

///|
/// Multiplies two polynomials, adding exponents of like variables.
pub fn Poly::mul(self : Poly, other : Poly) -> Poly {
  let out : Array[Term] = []
  for a in self.terms {
    for b in other.terms {
      let p : Map[String, Int32] = Map([])
      for k, v in a.powers {
        p[k] = v
      }
      for k, v in b.powers {
        p[k] = p.get(k).unwrap_or(0) + v
      }
      out.push({ num: a.num * b.num, den: a.den * b.den, powers: p, })
    }
  }
  Poly::from_terms(out)
}

///|
/// Returns `true` when the polynomial has no terms.
pub fn Poly::is_zero(self : Poly) -> Bool {
  self.terms.length() == 0
}

///|
fn total_deg(t : Term, vars : Array[String]) -> Int32 {
  let mut s = 0
  for v in vars {
    s = s + t.powers.get(v).unwrap_or(0)
  }
  s
}

///|
fn cmp_lex(a : Term, b : Term, vars : Array[String]) -> Int32 {
  for v in vars {
    let ea = a.powers.get(v).unwrap_or(0)
    let eb = b.powers.get(v).unwrap_or(0)
    if ea != eb {
      return if ea > eb { 1 } else { -1 }
    }
  }
  0
}

///|
fn leading_term(p : Poly, vars : Array[String]) -> Term? {
  if p.terms.length() == 0 {
    return None
  }
  let mut best = p.terms[0]
  for i = 1; i < p.terms.length(); i = i + 1 {
    if cmp_lex(p.terms[i], best, vars) > 0 {
      best = p.terms[i]
    }
  }
  Some(best)
}

///|
fn divides(a : Term, b : Term) -> Map[String, Int32]? {
  let q : Map[String, Int32] = Map([])
  for k, va in a.powers {
    let vb = b.powers.get(k).unwrap_or(0)
    if vb < va {
      return None
    }
  }
  for k, vb in b.powers {
    let va = a.powers.get(k).unwrap_or(0)
    if vb - va > 0 {
      q[k] = vb - va
    }
  }
  Some(q)
}

///|
/// Computes the remainder of `self` upon multivariate division by `divisors`
/// using lexicographic order over `vars`.
/// 
/// The leading term of the remainder is removed step by step until no divisor
/// leading term divides it.
pub fn Poly::reduce(
  self : Poly,
  divisors : Array[Poly],
  vars : Array[String],
) -> Poly {
  let mut p = self
  let rem : Array[Term] = []
  while !p.is_zero() {
    let lt_p = match leading_term(p, vars) {
      Some(t) => t
      None => break
    }
    let mut reduced = false
    for d in divisors {
      match leading_term(d, vars) {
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
fn make_monic(p : Poly, vars : Array[String]) -> Poly {
  match leading_term(p, vars) {
    Some(lt) =>
      if lt.num == 0L {
        p
      } else {
        let out : Array[Term] = []
        for t in p.terms {
          out.push({
            num: t.num * lt.den,
            den: t.den * lt.num,
            powers: t.powers,
          })
        }
        Poly::from_terms(out)
      }
    None => p
  }
}

///|
/// Computes a monic Gröbner basis of `gens` with Buchberger's algorithm.
/// 
/// Uses lexicographic order over `vars`; the basis is capped at 16 elements
/// to keep interactive calls bounded.
pub fn groebner_buchberger(
  gens : Array[Poly],
  vars : Array[String],
) -> Array[Poly] {
  let basis : Array[Poly] = []
  for g in gens {
    if !g.is_zero() {
      basis.push(make_monic(g, vars))
    }
  }
  let mut i = 0
  while i < basis.length() {
    let mut j = 0
    while j < i {
      match (leading_term(basis[i], vars), leading_term(basis[j], vars)) {
        (Some(lt_i), Some(lt_j)) => {
          let lcm : Map[String, Int32] = Map([])
          for v in vars {
            let ei = lt_i.powers.get(v).unwrap_or(0)
            let ej = lt_j.powers.get(v).unwrap_or(0)
            let m = if ei >= ej { ei } else { ej }
            if m > 0 {
              lcm[v] = m
            }
          }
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
          let r = make_monic(s_poly.reduce(basis, vars), vars)
          if !r.is_zero() && !basis.contains(r) && basis.length() < 16 {
            basis.push(r)
          }
        }
        _ => ()
      }
      j = j + 1
    }
    i = i + 1
  }
  let _ = total_deg
  basis
}
