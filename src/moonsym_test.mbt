///|
fn approx_eq(a : Double, b : Double, tol~ : Double = 1.0e-7) -> Bool {
  (a - b).abs() <= tol
}

///|
test "cas diff, integrate, taylor, smt assumption and egraph match sympy" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  // f = x^3 * sin(y) + exp(2*x)
  let f = a.add(a.mul(a.pow(x, 3), a.sin(y)), a.exp(a.mul(a.int(2L), x)))
  let df_dx = @moonsym.diff(a, f, "x")
  let df_dy = @moonsym.diff(a, f, "y")
  let env : Map[String, Double] = Map([("x", 1.0), ("y", 0.5)])
  assert_true(approx_eq(a.eval(df_dx, env), 16.2163888137))
  assert_true(approx_eq(a.eval(df_dy, env), 0.8775825619))

  // integral of 3*x^2 + cos(x) over [0, 1]
  let g = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x))
  let ig = @moonsym.integrate(a, g, "x").unwrap()
  let area = a.eval(ig, Map([("x", 1.0)])) - a.eval(ig, Map([("x", 0.0)]))
  assert_true(approx_eq(area, 1.8414709848))

  // Taylor of exp(x) at 0 order 4 evaluated at 0.5
  let tay = @moonsym.taylor(a, a.exp(x), "x", 0.0, 4)
  assert_true(approx_eq(a.eval(tay, Map([("x", 0.5)])), 1.6484375))

  // E-graph equivalence: x + 0 == x
  let x_plus_0 = a.intern(@expr.ExprNode::Add([x, a.int(0L)]))
  assert_true(a.simplify_egraph_equiv(x_plus_0, x))

  // SMT assumption check
  assert_true(
    @cas.check_assumption_sat(
      "(set-logic QF_LIA)(declare-fun x () Int)(assert (> x 0))(check-sat)",
    ),
  )
}

///|
test "groebner, linalg det, ode, sparse jacobian and moonir wasm codegen" {
  // Groebner basis of [x*y - 1, x - y] -> includes y^2 - 1
  let px = @poly.Poly::var_sym("x")
  let py = @poly.Poly::var_sym("y")
  let p1 = px.mul(py).sub(@poly.Poly::const_int(1L))
  let p2 = px.sub(py)
  let gb = @poly.groebner_buchberger([p1, p2], ["x", "y"])
  let expected = py.mul(py).sub(@poly.Poly::const_int(1L))
  assert_true(gb.contains(expected))

  // Symbolic 2x2 determinant [[x+1, y], [2, x-1]] at (3, 2) == 4
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let m = @linalg.SymMat::new(2, 2, [
    a.add(x, a.int(1L)),
    y,
    a.int(2L),
    a.sub(x, a.int(1L)),
  ])
  let d = @linalg.det(a, m)
  assert_true(approx_eq(a.eval(d, Map([("x", 3.0), ("y", 2.0)])), 4.0))

  // ODE y'' + 2y' + 5y = 0 -> ComplexConjugate(-1, 2)
  let sol = @ode.solve_second_order_const(1.0, 2.0, 5.0)
  let yt = @ode.eval_second_order_ivp(sol, 1.0, 0.0, 0.0)
  assert_true(approx_eq(yt, 1.0))

  // Sparse Jacobian of [x^2, y] w.r.t. [x, y] has 2 non-zero entries
  let jac = @moonsym.sparse_jacobian(a, [a.pow(x, 2), y], ["x", "y"])
  assert_eq(jac.length(), 2)
  assert_eq(jac[0].row, 0)
  assert_eq(jac[0].col, 0)

  // Lower polynomial x^2 + 2*y to Wasm via moonir
  let poly_expr = a.add(a.pow(x, 2), a.mul(a.int(2L), y))
  let wasm = @codegen.lower_i32_to_wasm(a, poly_expr, ["x", "y"])
  assert_true(wasm.length() > 8)
  // Differential parity: symbolic eval == RegisterVm (O0) == RegisterVm (O2)
  for pair in [(3, 4), (-5, 7), (0, 9)] {
    let expected = pair.0 * pair.0 + 2 * pair.1
    assert_eq(
      @codegen.eval_i32_vm(
        a,
        poly_expr,
        ["x", "y"],
        [pair.0, pair.1][:],
        opt=false,
      ),
      expected,
    )
    assert_eq(
      @codegen.eval_i32_vm(
        a,
        poly_expr,
        ["x", "y"],
        [pair.0, pair.1][:],
        opt=true,
      ),
      expected,
    )
  }
  let elf = @codegen.lower_i32_to_elf64(a, poly_expr, ["x", "y"])
  assert_eq(elf[0:4], b"\x7fELF"[:])
  assert_true(elf.length() > 64)
  let _ = @math.sin(0.0)
}
