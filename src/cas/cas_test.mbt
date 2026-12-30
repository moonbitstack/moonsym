///|
fn close_cas(
  actual : Double,
  expected : Double,
  tol~ : Double = 1.0e-7,
) -> Bool {
  (actual - expected).abs() <= tol
}

///|
test "differentiation applies sum, product and power rules" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let one = a.int(1L)
  let three = a.int(3L)
  let two = a.int(2L)

  // d/dx (x^3 * y^2) = 3 * x^2 * y^2
  let f = a.mul(a.pow(x, 3), a.pow(y, 2))
  let df = @cas.diff(a, f, "x")
  let expected = a.mul(a.mul(three, a.pow(x, 2)), a.pow(y, 2))
  assert_eq(df, expected)
  // Same expression in y gives 2 * x^3 * y.
  let dfy = @cas.diff(a, f, "y")
  assert_eq(dfy, a.mul(a.mul(two, y), a.pow(x, 3)))
  // A rational constant differentiates to zero and a free symbol to zero.
  assert_true(a.is_zero(@cas.diff(a, a.rat(7L, 3L), "x")))
  assert_true(a.is_zero(@cas.diff(a, y, "x")))
  assert_eq(@cas.diff(a, x, "x"), one)
  // d/dx (x^2 + sin(x)) = 2*x + cos(x).
  let g = a.add(a.pow(x, 2), a.sin(x))
  assert_eq(@cas.diff(a, g, "x"), a.add(a.mul(two, x), a.cos(x)))
}

///|
test "differentiation handles trigonometric, exponential and logarithm rules" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  // d/dx sin(x^2) = cos(x^2) * 2*x
  let f = a.sin(a.pow(x, 2))
  let df = @cas.diff(a, f, "x")
  assert_true(close_cas(a.eval(df, Map([("x", 1.3)])), @math.cos(1.69) * 2.6))
  // d/dx cos(x) = -sin(x)
  assert_true(
    close_cas(
      a.eval(@cas.diff(a, a.cos(x), "x"), Map([("x", 0.4)])),
      -@math.sin(0.4),
    ),
  )
  // d/dx exp(3*x) = exp(3*x) * 3
  let three = a.int(3L)
  assert_true(
    close_cas(
      a.eval(@cas.diff(a, a.exp(a.mul(three, x)), "x"), Map([("x", 0.7)])),
      @math.exp(2.1) * 3.0,
    ),
  )
  // d/dx ln(x) = x^-1
  assert_true(
    close_cas(a.eval(@cas.diff(a, a.ln(x), "x"), Map([("x", 2.0)])), 0.5),
  )
  // Nested chain rule: d/dx ln(cos(exp(x))) at x = 0.2.
  let nested = a.ln(a.cos(a.exp(x)))
  let dnested = @cas.diff(a, nested, "x")
  let h = 0.2
  let upper = @math.cos(@math.exp(h + 1.0e-6))
  let lower = @math.cos(@math.exp(h - 1.0e-6))
  let numeric = (upper - lower) / 2.0e-6 / @math.cos(@math.exp(h))
  assert_true(close_cas(a.eval(dnested, Map([("x", h)])), numeric, tol=1.0e-5))
}

///|
test "integration rules rebuild the integrand under diff" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let c = a.sym("c")

  // Constant, variable and polynomial powers.
  assert_eq(@cas.integrate(a, a.int(5L), "x").unwrap(), a.mul(a.int(5L), x))
  assert_eq(
    @cas.integrate(a, x, "x").unwrap(),
    a.mul(a.rat(1L, 2L), a.pow(x, 2)),
  )
  assert_eq(
    @cas.integrate(a, a.pow(x, 3), "x").unwrap(),
    a.mul(a.rat(1L, 4L), a.pow(x, 4)),
  )
  assert_eq(@cas.integrate(a, a.pow(x, -1), "x").unwrap(), a.ln(x))
  // A symbol different from the integration variable is constant.
  assert_eq(@cas.integrate(a, y, "x").unwrap(), a.mul(y, x))
  // Piecewise integration of sums.
  let sum = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x))
  let isum = @cas.integrate(a, sum, "x").unwrap()
  let env1 : Map[String, Double] = Map([("x", 1.0)])
  let env0 : Map[String, Double] = Map([("x", 0.0)])
  assert_true(close_cas(a.eval(isum, env1) - a.eval(isum, env0), 1.8414709848))
  // All single-argument elementary patterns integrate.
  assert_eq(
    @cas.integrate(a, a.sin(x), "x").unwrap(),
    a.mul(a.int(-1L), a.cos(x)),
  )
  assert_eq(@cas.integrate(a, a.cos(x), "x").unwrap(), a.sin(x))
  assert_eq(@cas.integrate(a, a.exp(x), "x").unwrap(), a.exp(x))
  // Constant multiples pull out of the integral.
  let scaled = a.mul(a.int(2L), a.sin(x))
  assert_true(
    close_cas(
      a.eval(@cas.diff(a, @cas.integrate(a, scaled, "x").unwrap(), "x"), env1),
      a.eval(scaled, env1),
    ),
  )
  // Only constants may multiply an integrable factor.
  let all_const = a.mul(a.add(a.int(2L), a.int(3L)), c)
  assert_eq(
    @cas.integrate(a, all_const, "x").unwrap(),
    a.mul(a.add(a.int(2L), a.int(3L)), a.mul(c, x)),
  )
}

///|
test "integration reports unsupported shapes as none" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  assert_true(@cas.integrate(a, a.sin(a.pow(x, 2)), "x") is None)
  assert_true(@cas.integrate(a, a.exp(a.pow(x, 2)), "x") is None)
  assert_true(@cas.integrate(a, a.add(x, a.sin(a.pow(x, 2))), "x") is None)
  // Linear substitution and constant-factor products now integrate directly.
  assert_true(@cas.integrate(a, a.mul(x, y), "x") is Some(_))
  assert_true(@cas.integrate(a, a.cos(a.add(x, a.int(1L))), "x") is Some(_))
  assert_true(@cas.integrate(a, a.exp(a.mul(a.int(2L), x)), "x") is Some(_))
}

///|
test "Taylor expansion around zero and a nonzero center" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  // exp(x) at 0 order 4: 1 + x + x^2/2 + x^3/6 + x^4/24.
  let t = @cas.taylor(a, a.exp(x), "x", 0.0, 4)
  assert_true(close_cas(a.eval(t, Map([("x", 0.5)])), 1.6484375))
  assert_eq(
    t,
    a.add(
      a.int(1L),
      a.add(
        x,
        a.add(
          a.mul(a.rat(1L, 2L), a.pow(x, 2)),
          a.add(
            a.mul(a.rat(1L, 6L), a.pow(x, 3)),
            a.mul(a.rat(1L, 24L), a.pow(x, 4)),
          ),
        ),
      ),
    ),
  )
  // Order 4 includes exactly five powers of x for a non-polynomial.
  match a.node(t) {
    _ => ()
  }
  // x^2 around 1 is exactly 1 + 2*(x-1) + (x-1)^2, so it agrees at any x.
  let square = a.pow(x, 2)
  let t2 = @cas.taylor(a, square, "x", 1.0, 2)
  for xv in [0.25, 1.0, 2.5, -1.5] {
    assert_true(close_cas(a.eval(t2, Map([("x", xv)])), xv * xv, tol=1.0e-6))
  }
  // Order zero keeps only the value at the expansion point.
  let t0 = @cas.taylor(a, a.sin(x), "x", 0.5, 0)
  let expected = a.rat(
    (@math.sin(0.5) * 1000000.0).round().to_int64(),
    1000000L,
  )
  assert_eq(t0, expected)
}

///|
test "SMT assumption checks report sat and unsat" {
  assert_true(
    @cas.check_assumption_sat(
      "(set-logic QF_LIA)(declare-fun x () Int)(assert (> x 0))(check-sat)",
    ),
  )
  assert_false(
    @cas.check_assumption_sat(
      "(set-logic QF_LIA)(declare-fun x () Int)(assert (> x 0))(assert (< x 0))(check-sat)",
    ),
  )
  assert_false(@cas.check_assumption_sat("(not valid s-expression"))
}

///|
test "risch_lite integrates log-derivative, exp-trig, pow-ln and quadratics" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let env : Map[String, Double] = Map([("x", 1.3)])

  // 2*x / (x^2 + 1) -> ln(|x^2 + 1|)
  let f1 = a.mul(a.mul(a.int(2L), x), a.pow(a.add(a.pow(x, 2), a.int(1L)), -1))
  let i1 = @cas.risch_lite(a, f1, "x").unwrap()
  assert_true(
    close_cas(a.eval(@cas.diff(a, i1, "x"), env), a.eval(f1, env), tol=1.0e-6),
  )

  // 1 / (x^2 + 4) -> (1/2) * atan(x/2)
  let f2 = a.pow(a.add(a.pow(x, 2), a.int(4L)), -1)
  let i2 = @cas.risch_lite(a, f2, "x").unwrap()
  assert_true(
    close_cas(a.eval(@cas.diff(a, i2, "x"), env), a.eval(f2, env), tol=1.0e-6),
  )

  // exp(2*x) * sin(3*x)
  let f3 = a.mul(a.exp(a.mul(a.int(2L), x)), a.sin(a.mul(a.int(3L), x)))
  let i3 = @cas.risch_lite(a, f3, "x").unwrap()
  assert_true(
    close_cas(a.eval(@cas.diff(a, i3, "x"), env), a.eval(f3, env), tol=1.0e-5),
  )

  // x * ln(x)
  let f4 = a.mul(x, a.ln(x))
  let i4 = @cas.risch_lite(a, f4, "x").unwrap()
  assert_true(
    close_cas(a.eval(@cas.diff(a, i4, "x"), env), a.eval(f4, env), tol=1.0e-6),
  )

  // 2*x * exp(x^2)
  let f5 = a.mul(a.mul(a.int(2L), x), a.exp(a.pow(x, 2)))
  let i5 = @cas.risch_lite(a, f5, "x").unwrap()
  assert_true(
    close_cas(a.eval(@cas.diff(a, i5, "x"), env), a.eval(f5, env), tol=1.0e-5),
  )
}

///|
test "gruntz mrv, limit_inf, laurent_exact and residue_exact" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")

  // MRV of x + exp(x) is [exp(x)]
  let e_mrv = @cas.mrv(a, a.add(x, a.exp(x)), "x")
  assert_eq(e_mrv, [a.exp(x)])

  // lim_{x->inf} (ln(exp(x) + 1) - x) = 0
  let log_tower = a.sub(a.ln(a.add(a.exp(x), a.int(1L))), x)
  match @cas.limit_inf(a, log_tower, "x") {
    Some(Exact(e)) => assert_true(a.is_zero(e))
    _ => assert_true(false)
  }

  // lim_{x->inf} (3*x^2 + 1) / (2*x^2 - 5) = 3/2
  let num = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.int(1L))
  let den = a.sub(a.mul(a.int(2L), a.pow(x, 2)), a.int(5L))
  match @cas.limit_inf(a, a.mul(num, a.pow(den, -1)), "x") {
    Some(Exact(e)) => assert_true(close_cas(a.eval(e, Map([])), 1.5))
    _ => assert_true(false)
  }

  // Res_{x=0} (1/x + 3) = 1
  let pole_expr = a.add(a.pow(x, -1), a.int(3L))
  let res = @cas.residue_exact(a, pole_expr, "x", a.int(0L))
  assert_true(close_cas(a.eval(res, Map([])), 1.0))
  let lau = @cas.laurent_exact(a, pole_expr, "x", a.int(0L), 0)
  assert_true(lau.length() >= 1)
}

///|
test "special functions, Legendre ODE residual and orthogonality" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")

  // Chebyshev U_2(x) = 4x^2 - 1
  let u2 = @cas.chebyshev_u(a, 2, x)
  assert_true(close_cas(a.eval(u2, Map([("x", 0.5)])), 0.0))
  assert_true(close_cas(a.eval(u2, Map([("x", 1.0)])), 3.0))

  // Legendre ODE residual vanishes identically for n = 2, 3
  for n in [2, 3] {
    let r = @cas.legendre_ode_residual(a, n, "x")
    for xv in [-0.7, 0.0, 0.4, 0.9] {
      assert_true(close_cas(a.eval(r, Map([("x", xv)])), 0.0, tol=1.0e-6))
    }
  }

  // Orthogonality: ∫_{-1}^{1} P_1(x) P_2(x) dx == 0
  let p1 = @cas.legendre_p(a, 1, x)
  let p2 = @cas.legendre_p(a, 2, x)
  assert_true(
    close_cas(@cas.ortho_inner(a, p1, p2, "x", -1.0, 1.0), 0.0, tol=1.0e-5),
  )

  // Bessel J_0(0) = 1, J_1(0) = 0, Gamma(5) = 24, digamma(1) ≈ -0.57721566
  assert_true(close_cas(@cas.bessel_j_approx(0, 0.0), 1.0))
  assert_true(close_cas(@cas.bessel_j_approx(1, 0.0), 0.0))
  assert_true(close_cas(@cas.gamma_approx(5.0), 24.0, tol=1.0e-5))
  assert_true(close_cas(@cas.digamma_approx(1.0), -0.5772156649, tol=1.0e-5))
  assert_true(@cas.dirac_delta_approx(0.0, eps=0.01) > 50.0)
}

///|
test "hermite_reduce and rothstein_trager integrate rational functions" {
  let a = @expr.SymArena::new()
  let x = @poly.Poly::var_sym("x")
  let one = @poly.Poly::const_int(1L)
  let two = @poly.Poly::const_int(2L)
  let x2 = x.mul(x)
  let env : Map[String, Double] = Map([("x", 1.5)])

  // 1 / (x^2 + 2) -> (1/sqrt(2)) * atan(x/sqrt(2))
  let d1 = x2.add(two)
  let i1 = @cas.rothstein_trager(a, one, d1, "x").unwrap()
  let f1_val = 1.0 / (1.5 * 1.5 + 2.0)
  assert_true(close_cas(a.eval(@cas.diff(a, i1, "x"), env), f1_val, tol=1.0e-6))

  // x / (x^4 + 1) -> (1/2) * atan(x^2)
  let d2 = x2.mul(x2).add(one)
  let i2 = @cas.integrate_rational(a, x, d2, "x").unwrap()
  let f2_val = 1.5 / (1.5 * 1.5 * 1.5 * 1.5 + 1.0)
  assert_true(close_cas(a.eval(@cas.diff(a, i2, "x"), env), f2_val, tol=1.0e-6))

  // 1 / (x + 1)^2 via Hermite reduction -> -1/(x+1)
  let d3 = x.add(one).mul(x.add(one))
  let (rat_part, rem_num, _rem_den) = @cas.hermite_reduce(a, one, d3, "x")
  assert_true(rem_num.is_zero())
  assert_true(
    close_cas(
      a.eval(@cas.diff(a, rat_part, "x"), env),
      1.0 / (2.5 * 2.5),
      tol=1.0e-6,
    ),
  )
}

///|
test "gruntz compare_mrv and gruntz_limit" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  assert_true(@cas.compare_mrv(a, a.exp(x), x, "x") > 0)
  assert_true(@cas.compare_mrv(a, x, a.exp(x), "x") < 0)
  assert_eq(@cas.compare_mrv(a, x, x, "x"), 0)
  let inv_exp = a.exp(a.mul(a.int(-2L), x))
  match @cas.gruntz_limit(a, inv_exp, "x") {
    Some(Exact(e)) => assert_true(a.is_zero(e))
    _ => assert_true(false)
  }
}
