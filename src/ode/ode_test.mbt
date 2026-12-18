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
