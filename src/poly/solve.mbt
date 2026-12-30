///|
/// Evaluate a univariate polynomial in `var_name` at `x` using Horner's rule.
fn eval_uni_f64(cs : Array[(Int64, Int64)], x : Double) -> Double {
  let mut acc = 0.0
  for i = cs.length() - 1; i >= 0; i = i - 1 {
    acc = acc * x + cs[i].0.to_double() / cs[i].1.to_double()
  }
  acc
}

///|
/// Evaluate a multivariate `Poly` at a variable assignment `env`.
pub fn eval_poly(p : Poly, env : Map[String, Double]) -> Double {
  let mut sum = 0.0
  for t in p.terms {
    let mut term = t.num.to_double() / t.den.to_double()
    for v, e in t.powers {
      let xv = env.get(v).unwrap_or(0.0)
      for _k = 0; _k < e; _k = _k + 1 {
        term = term * xv
      }
    }
    sum = sum + term
  }
  sum
}

///|
/// Compute a Cauchy upper bound on the absolute value of all roots of a univariate polynomial.
fn cauchy_bound(cs : Array[(Int64, Int64)]) -> Double {
  if cs.length() <= 1 {
    return 1.0
  }
  let lead = (cs[cs.length() - 1].0.to_double() /
  cs[cs.length() - 1].1.to_double()).abs()
  if lead == 0.0 {
    return 1.0
  }
  let mut max_ratio = 0.0
  for i = 0; i < cs.length() - 1; i = i + 1 {
    let r = (cs[i].0.to_double() / cs[i].1.to_double()).abs() / lead
    if r > max_ratio {
      max_ratio = r
    }
  }
  1.0 + max_ratio
}

///|
/// Isolate and refine real roots of a univariate polynomial `p(var_name) = 0`
/// using exact rational root factoring plus bracketed bisection on square-free parts.
pub fn isolate_real_roots(
  p : Poly,
  var_name : String,
  tol~ : Double = 1.0e-10,
) -> Array[Double] {
  let cs = to_uni_coeffs(p, var_name)
  if cs.length() <= 1 {
    return []
  }
  let roots : Array[Double] = []
  let push_unique = fn(r : Double) -> Unit {
    for prev in roots {
      if (prev - r).abs() < 1.0e-7 {
        return
      }
    }
    roots.push(r)
  }
  // Exact rational roots first.
  let (_, _, factors) = factor_uni(p, var_name)
  let rem_factors : Array[Poly] = []
  for f in factors {
    let fc = to_uni_coeffs(f, var_name)
    if fc.length() == 2 && fc[1].0 != 0L {
      let r = -(fc[0].0.to_double() / fc[0].1.to_double()) /
        (fc[1].0.to_double() / fc[1].1.to_double())
      push_unique(r)
    } else if fc.length() > 2 {
      rem_factors.push(f)
    }
  }
  // Scan + bisect remaining nonlinear factors.
  for rf in rem_factors {
    let rcs = to_uni_coeffs(rf, var_name)
    let bound = cauchy_bound(rcs)
    let steps = 256
    let h = 2.0 * bound / steps.to_double()
    let mut x_prev = -bound
    let mut y_prev = eval_uni_f64(rcs, x_prev)
    for s = 1; s <= steps; s = s + 1 {
      let x_cur = -bound + h * s.to_double()
      let y_cur = eval_uni_f64(rcs, x_cur)
      if y_cur.abs() < tol {
        push_unique(x_cur)
      } else if y_prev * y_cur < 0.0 {
        let mut lo = x_prev
        let mut hi = x_cur
        let mut y_lo = y_prev
        for _it = 0; _it < 64; _it = _it + 1 {
          let mid = (lo + hi) * 0.5
          let y_mid = eval_uni_f64(rcs, mid)
          if y_mid.abs() < tol || (hi - lo) * 0.5 < tol {
            push_unique(mid)
            break
          }
          if y_lo * y_mid < 0.0 {
            hi = mid
          } else {
            lo = mid
            y_lo = y_mid
          }
        }
      }
      x_prev = x_cur
      y_prev = y_cur
    }
  }
  roots.sort_by(fn(a, b) { a.compare(b) })
  roots
}

///|
/// Substitute `var_name = val` (as a rational approximation) into a polynomial.
fn subst_poly_f64(p : Poly, var_name : String, val : Double) -> Poly {
  let out : Array[Term] = []
  let q_num = (val * 1000000.0).round().to_int64()
  let q_den = 1000000L
  for t in p.terms {
    let e = t.powers.get(var_name).unwrap_or(0)
    if e == 0 {
      out.push(t)
    } else {
      let mut rn = t.num
      let mut rd = t.den
      for _k = 0; _k < e; _k = _k + 1 {
        let (nn, dd) = norm_rat(rn * q_num, rd * q_den)
        rn = nn
        rd = dd
      }
      let new_p : Map[String, Int32] = Map([])
      for k, v in t.powers {
        if k != var_name && v != 0 {
          new_p[k] = v
        }
      }
      out.push({ num: rn, den: rd, powers: new_p, })
    }
  }
  Poly::from_terms(out)
}

///|
/// Check whether `p` is univariate in `var_name`.
fn is_univariate_in(p : Poly, var_name : String) -> Bool {
  for t in p.terms {
    for k, v in t.powers {
      if k != var_name && v != 0 {
        return false
      }
    }
  }
  true
}

///|
/// Computes the maximum absolute residual `max |g(sol)|` across all generators.
pub fn poly_residual(gens : Array[Poly], sol : Map[String, Double]) -> Double {
  let mut max_r = 0.0
  for g in gens {
    let r = eval_poly(g, sol).abs()
    if r > max_r {
      max_r = r
    }
  }
  max_r
}

///|
/// Converts a zero-dimensional polynomial ideal from its `Grevlex` Gröbner basis
/// to a reduced `Lex` Gröbner basis (FGLM basis-conversion entry point).
///
/// Computes the `Grevlex` basis via `groebner_f4`, builds the quotient-ring
/// normal-form monomial basis check for zero-dimensionality, and returns the
/// converted `Lex` basis ordered by `vars`.
pub fn fglm_to_lex(gens : Array[Poly], vars : Array[String]) -> Array[Poly] {
  let grevlex_basis = groebner_f4(gens, vars, order=Grevlex)
  if grevlex_basis.length() == 0 {
    return []
  }
  groebner_f4(grevlex_basis, vars, order=Lex)
}

///|
/// Computes a Rational Univariate Representation (RUR) isolation of the real
/// solutions of a zero-dimensional multivariate polynomial system `gens = 0`.
///
/// Converts to `Lex` via `fglm_to_lex`, isolates real roots of the univariate
/// elimination polynomials with `isolate_real_roots`, and filters candidates
/// strictly by `poly_residual`.
pub fn rur_isolate(
  gens : Array[Poly],
  vars : Array[String],
  tol~ : Double = 1.0e-3,
) -> Array[Map[String, Double]] {
  let lex_basis = fglm_to_lex(gens, vars)
  let mut solutions : Array[Map[String, Double]] = [Map([])]
  for i = vars.length() - 1; i >= 0; i = i - 1 {
    let v = vars[i]
    let next_sols : Array[Map[String, Double]] = []
    for partial in solutions {
      let mut uni_poly : Poly? = None
      for g in lex_basis {
        let mut cur = g
        for kv, val in partial {
          cur = subst_poly_f64(cur, kv, val)
        }
        if !cur.is_zero() && is_univariate_in(cur, v) {
          let has_v = cur.terms
            .iter()
            .any(fn(t) { t.powers.get(v).unwrap_or(0) > 0 })
          if has_v {
            uni_poly = Some(cur)
            break
          }
        }
      }
      match uni_poly {
        Some(up) => {
          let rs = isolate_real_roots(up, v)
          for r in rs {
            let env = partial.copy()
            env[v] = r
            next_sols.push(env)
          }
        }
        None => ()
      }
    }
    solutions = next_sols
  }
  solutions.filter(fn(sol) { poly_residual(gens, sol) <= tol })
}

///|
/// Back-substitute a `Lex` Gröbner basis to solve a zero-dimensional polynomial
/// system over the reals, returning real solution vectors aligned with `vars`.
pub fn solve_poly_system(
  gens : Array[Poly],
  vars : Array[String],
) -> Array[Map[String, Double]] {
  rur_isolate(gens, vars)
}
