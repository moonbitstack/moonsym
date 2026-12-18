///|
fn close_pipe(
  actual : Double,
  expected : Double,
  tol~ : Double = 1.0e-7,
) -> Bool {
  (actual - expected).abs() <= tol
}

///|
test "pipeline: differentiate, integrate and Taylor agree numerically" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  // g = 3*x^2 + cos(x) + exp(x); d/dx g = 6*x - sin(x) + exp(x).
  let g = a.add(a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x)), a.exp(x))
  let dg = @moonsym.diff(a, g, "x")
  let env0 : Map[String, Double] = Map([("x", 0.6)])
  assert_true(
    close_pipe(a.eval(dg, env0), 6.0 * 0.6 - @math.sin(0.6) + @math.exp(0.6)),
  )
  // Integrating the derivative recovers g at every sampled point.
  let antiderivative = @moonsym.integrate(a, dg, "x").unwrap()
  for xv in [0.4, 1.2, -2.0] {
    let env : Map[String, Double] = Map([("x", xv)])
    assert_true(
      close_pipe(a.eval(antiderivative, env), a.eval(g, env), tol=1.0e-6),
    )
  }
  // f = 3*x^2 + cos(x): Taylor about 0 of order 2 is 1 + (5/2)*x^2.
  let f = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x))
  let t = @moonsym.taylor(a, f, "x", 0.0, 2)
  assert_eq(t, a.add(a.int(1L), a.mul(a.rat(5L, 2L), a.pow(x, 2))))
  assert_true(
    close_pipe(a.eval(t, Map([("x", 0.25)])), 1.0 + 2.5 * 0.0625, tol=1.0e-6),
  )
}

///|
test "pipeline: Jacobian, Hessian, CSE and integer VM line up" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  // F = [x^2*y, sin(x) + y]
  let f0 = a.mul(a.pow(x, 2), y)
  let f1 = a.add(a.sin(x), y)
  let jac = @moonsym.sparse_jacobian(a, [f0, f1], ["x", "y"])
  assert_eq(jac.length(), 4)
  // df0/dy = x^2 and df0/dx = 2*x*y; df1/dx = cos(x) and df1/dy = 1.
  let env : Map[String, Double] = Map([("x", 0.5), ("y", 2.0)])
  let expected = [2.0, 0.25, @math.cos(0.5), 1.0]
  for i, entry in jac {
    assert_true(close_pipe(a.eval(entry.expr, env), expected[i]))
  }
  // Hessian of f0 is upper triangular: [[2y, 2x], [0, 0]].
  let hess = @codegen.sparse_hessian(a, f0, ["x", "y"])
  assert_eq(hess.length(), 2)
  assert_eq(hess[0].row, 0)
  assert_eq(hess[0].col, 0)
  assert_eq(hess[1].row, 0)
  assert_eq(hess[1].col, 1)
  assert_true(close_pipe(a.eval(hess[0].expr, env), 4.0))
  assert_true(close_pipe(a.eval(hess[1].expr, env), 1.0))
  // CSE shares the common subexpression x^2*y between both outputs.
  let shared = a.mul(a.pow(x, 2), y)
  let program = @codegen.cse(a, [shared, a.add(shared, a.sin(x))])
  assert_eq(program.outputs.length(), 2)
  assert_true(program.temps.length() <= 7)
  // Integer codegen and symbolic evaluation agree on x^3 + 2*y - 5.
  let poly = a.sub(a.add(a.pow(x, 3), a.mul(a.int(2L), y)), a.int(5L))
  for pair in [(2, 3), (-1, 4), (0, 0)] {
    let expected_v = pair.0 * pair.0 * pair.0 + 2 * pair.1 - 5
    assert_eq(
      @codegen.eval_i32_vm(a, poly, ["x", "y"], [pair.0, pair.1][:], opt=true),
      expected_v,
    )
  }
}

///|
test "pipeline: matrix determinant, ODE and Groebner basis share one flow" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  // Matrix [[x, y], [y, x]] has determinant x^2 - y^2.
  let m = @linalg.SymMat::new(2, 2, [x, y, y, x])
  let d = @linalg.det(a, m)
  let env : Map[String, Double] = Map([("x", 3.0), ("y", 1.0)])
  assert_true(close_pipe(a.eval(d, env), 8.0))
  // Solve y'' + 4y = 0 with y(0) = 1, y'(0) = 0 -> cos(2t).
  let sol = @ode.solve_second_order_const(1.0, 0.0, 4.0)
  match sol {
    ComplexConjugate(alpha~, beta~) => {
      assert_true(close_pipe(alpha, 0.0))
      assert_true(close_pipe(beta, 2.0))
    }
    _ => assert_true(false)
  }
  assert_true(
    close_pipe(@ode.eval_second_order_ivp(sol, 1.0, 0.0, 0.5), @math.cos(1.0)),
  )
  // Groebner basis of the unit circle and the diagonal x = y.
  let px = @poly.Poly::var_sym("x")
  let py = @poly.Poly::var_sym("y")
  let circle = px.mul(px).add(py.mul(py)).sub(@poly.Poly::const_int(1L))
  let line = px.sub(py)
  let basis = @poly.groebner_buchberger([circle, line], ["x", "y"])
  assert_true(basis.length() >= 2)
  assert_true(circle.reduce(basis, ["x", "y"]).is_zero())
  assert_true(line.reduce(basis, ["x", "y"]).is_zero())
}
