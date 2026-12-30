///|
fn close_ode(
  actual : Double,
  expected : Double,
  tol~ : Double = 1.0e-9,
) -> Bool {
  (actual - expected).abs() <= tol
}

///|
test "second order solutions classify the discriminant" {
  let distinct = @ode.solve_second_order_const(1.0, -3.0, 2.0)
  match distinct {
    RealDistinct(r1~, r2~) => {
      assert_true(close_ode(r1, 2.0))
      assert_true(close_ode(r2, 1.0))
    }
    _ => assert_true(false)
  }
  let repeated = @ode.solve_second_order_const(1.0, -2.0, 1.0)
  match repeated {
    RealRepeated(r~) => assert_true(close_ode(r, 1.0))
    _ => assert_true(false)
  }
  let complex = @ode.solve_second_order_const(1.0, 2.0, 5.0)
  match complex {
    ComplexConjugate(alpha~, beta~) => {
      assert_true(close_ode(alpha, -1.0))
      assert_true(close_ode(beta, 2.0))
    }
    _ => assert_true(false)
  }
  // Scaling the equation does not change the classification.
  let scaled = @ode.solve_second_order_const(2.0, 4.0, 10.0)
  assert_eq(complex, scaled)
}

///|
test "initial value problems for each root case" {
  // Distinct real roots 2 and 1: y = -exp(2t) + 2 exp(t) with y(0)=1, y'(0)=0.
  let distinct = @ode.solve_second_order_const(1.0, -3.0, 2.0)
  let t = 0.5
  let expected_d = -@math.exp(2.0 * t) + 2.0 * @math.exp(t)
  assert_true(
    close_ode(@ode.eval_second_order_ivp(distinct, 1.0, 0.0, t), expected_d),
  )
  assert_true(
    close_ode(@ode.eval_second_order_ivp(distinct, 1.0, 0.0, 0.0), 1.0),
  )
  // Repeated root 1: y = (c1 + (dy0 - r*c1) t) exp(r t).
  let repeated = @ode.solve_second_order_const(1.0, -2.0, 1.0)
  assert_true(
    close_ode(
      @ode.eval_second_order_ivp(repeated, 2.0, 5.0, 0.4),
      (2.0 + (5.0 - 2.0) * 0.4) * @math.exp(0.4),
    ),
  )
  // Complex roots -1 +/- 2i: y = exp(-t) (cos(2t) + c2 sin(2t)).
  let complex = @ode.solve_second_order_const(1.0, 2.0, 5.0)
  let expected_c = @math.exp(-t) *
    (@math.cos(2.0 * t) + 1.0 * @math.sin(2.0 * t))
  assert_true(
    close_ode(@ode.eval_second_order_ivp(complex, 1.0, 1.0, t), expected_c),
  )
  assert_true(
    close_ode(@ode.eval_second_order_ivp(complex, 1.0, 1.0, 0.0), 1.0),
  )
}

///|
test "first order linear solutions and expression formatting" {
  let sol = @ode.solve_first_order_linear(2.0, 6.0)
  match sol {
    FirstOrder(p~, q~, expr~) => {
      assert_true(close_ode(p, 2.0))
      assert_true(close_ode(q, 6.0))
      assert_eq(expr, "C*exp(-2*t) + 3")
    }
    _ => assert_true(false)
  }
  assert_true(
    close_ode(
      @ode.eval_second_order_ivp(sol, 5.0, 99.0, 1.0),
      2.0 * @math.exp(-2.0) + 3.0,
    ),
  )
  // Zero forcing gives the pure exponential decay.
  let zero = @ode.solve_first_order_linear(1.0, 0.0)
  assert_true(
    close_ode(
      @ode.eval_second_order_ivp(zero, 4.0, 0.0, 2.0),
      4.0 * @math.exp(-2.0),
    ),
  )
  // format_expr delegates to the arena's fully parenthesized printer.
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let f = a.add(a.pow(x, 2), a.int(1L))
  assert_eq(@ode.format_expr(a, f), "((x^2) + 1)")
}

///|
test "pure symbolic dsolve first-order, second-order and Euler-Cauchy" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let t = a.sym("t")

  // Strictly symbolic exactness check: (2*x*y) dx + (x^2) dy = 0
  assert_true(
    @ode.is_exact_sym(a, a.mul(a.mul(a.int(2L), x), y), a.pow(x, 2), "x", "y"),
  )
  assert_false(@ode.is_exact_sym(a, y, a.mul(a.int(2L), x), "x", "y"))

  // y' + 2*y = 6 -> verify symbolically
  let p = a.int(2L)
  let q = a.int(6L)
  let sol1 = @ode.dsolve_first_order(a, p, q, "x").unwrap()
  assert_true(@ode.verify_first_order_linear(a, sol1, p, q, "x"))

  // y'' - 3*y' + 2*y = 0 -> C1*exp(2*t) + C2*exp(t)
  let sol2 = @ode.dsolve_second_order_sym(a, 1.0, -3.0, 2.0, "t").unwrap()
  let d1 = @cas.diff(a, sol2, "t")
  let d2 = @cas.diff(a, d1, "t")
  let res2 = a.add(a.sub(d2, a.mul(a.int(3L), d1)), a.mul(a.int(2L), sol2))
  assert_true(
    close_ode(
      a.eval(res2, Map([("t", 0.7), ("C1", 1.5), ("C2", -0.8)])),
      0.0,
      tol=1.0e-7,
    ),
  )

  // Euler-Cauchy: x^2*y'' - 3*x*y' + 3*y = 0 -> C1*x^3 + C2*x
  let sol_ec = @ode.dsolve_euler_cauchy(a, 1.0, -3.0, 3.0, "x").unwrap()
  let dec1 = @cas.diff(a, sol_ec, "x")
  let dec2 = @cas.diff(a, dec1, "x")
  let res_ec = a.add(
    a.sub(a.mul(a.pow(x, 2), dec2), a.mul(a.mul(a.int(3L), x), dec1)),
    a.mul(a.int(3L), sol_ec),
  )
  assert_true(
    close_ode(
      a.eval(res_ec, Map([("x", 1.4), ("C1", 0.9), ("C2", -1.2)])),
      0.0,
      tol=1.0e-6,
    ),
  )
  // Silence unused binding notice on t
  assert_true(!a.is_zero(t))
}

///|
test "dsolve_separable, dsolve_homogeneous and dsolve_bernoulli_sym" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let u = a.sym("u")

  // Separable: y dy = x dx -> y^2/2 - x^2/2 - C = 0
  let sep = @ode.dsolve_separable(a, y, x, "y", "x").unwrap()
  assert_true(
    close_ode(a.eval(sep, Map([("x", 2.0), ("y", 2.0), ("C", 0.0)])), 0.0),
  )

  // Homogeneous: y' = 2*u => ∫ du/u - ln|x| - C = 0 => ln|y/x| - ln|x| - C = 0
  let hom = @ode.dsolve_homogeneous(a, a.mul(a.int(2L), u), "y", "x").unwrap()
  assert_true(
    close_ode(
      a.eval(hom, Map([("x", 2.0), ("y", 4.0), ("C", 0.0)])),
      0.0,
      tol=1.0e-7,
    ),
  )

  // Bernoulli: y' + y = y^2 (n=2) -> v = 1/y satisfies v' - v = -1
  let bern = @ode.dsolve_bernoulli_sym(a, a.int(1L), a.int(1L), 2, "x").unwrap()
  assert_true(
    @ode.verify_first_order_linear(a, bern, a.int(-1L), a.int(-1L), "x"),
  )
}
