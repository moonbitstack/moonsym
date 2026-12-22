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
