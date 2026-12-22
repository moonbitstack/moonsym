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

///|
test "parse, simplify, latex, smt2, and new elementary nodes" {
  let a = @moonsym.arena()
  let e = @moonsym.parse(a, "sin(x)^2 + cos(x)^2")
  let s = @moonsym.simplify(a, e)
  assert_true(a.is_one(s))
  let h = @moonsym.parse(a, "sinh(x) + cosh(x) + tanh(0) + abs(-3)")
  let val = a.eval(h, Map([("x", 0.5)]))
  assert_true(approx_eq(val, @math.exp(0.5) + 3.0))
  assert_true(a.to_latex(a.sin(a.sym("x"))).contains("\\sin"))
  assert_true(a.to_smt2(a.add(a.sym("x"), a.int(2L))).contains("(+"))
  let e2 = @moonsym.simplify(a, a.exp(a.ln(a.sym("z"))))
  assert_true(a.node(e2) is Sym("z"))
}

///|
test "poly gcd, factor, apart, groebner_f4, and resultant" {
  let x = @poly.Poly::var_sym("x")
  let one = @poly.Poly::const_int(1L)
  let p = x.mul(x).sub(one) // x^2 - 1 = (x - 1)(x + 1)
  let fs = @poly.factor(p, "x")
  assert_eq(fs.length(), 2)
  let g = @poly.poly_gcd(p, x.sub(one), "x")
  assert_eq(g, x.sub(one))
  let (_, pfs) = @poly.apart(one, p, "x")
  assert_eq(pfs.length(), 2)
  // Resultant of x^2 - 1 and x - 1 is 0 (shared root x=1)
  assert_eq(@poly.resultant(p, x.sub(one), "x"), 0L)
  let y = @poly.Poly::var_sym("y")
  let gb = @poly.groebner_f4(
    [x.mul(y).sub(one), x.sub(y)],
    ["x", "y"],
    order=Lex,
  )
  assert_true(gb.length() >= 2)
}

///|
test "integrate_rational, definite_integrate, limit, laurent, and residue" {
  let a = @moonsym.arena()
  let x = @poly.Poly::var_sym("x")
  let one = @poly.Poly::const_int(1L)
  let denom = x.mul(x).sub(one)
  let ir = @cas.integrate_rational(a, one, denom, "x")
  assert_true(ir is Some(_))
  // definite integral of sin(x) from 0 to pi/2 is 1
  let xs = a.sym("x")
  guard @cas.definite_integrate(a, a.sin(xs), "x", 0.0, 1.5707963267948966)
    is Some(area) else {
    assert_true(false)
    return
  }
  assert_true(approx_eq(area, 1.0, tol=1.0e-5))
  // lim_{x->0} (exp(x) - 1)/x = 1
  let f = a.mul(a.sub(a.exp(xs), a.int(1L)), a.pow(xs, -1))
  match @moonsym.limit(a, f, "x", 0.0) {
    Finite(v) => assert_true(approx_eq(v, 1.0, tol=1.0e-3))
    _ => assert_true(false)
  }
  // Residue of 1/(x - 2) at x = 2 is 1
  let pole_f = a.pow(a.sub(xs, a.int(2L)), -1)
  assert_true(
    approx_eq(@cas.residue(a, pole_f, "x", 2.0, pole_order=1), 1.0, tol=1.0e-3),
  )
}

///|
test "ode extensions and pde operators" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  // Exact equation: (2*x*y) dx + (x^2) dy = 0
  let m = a.mul(a.int(2L), a.mul(x, y))
  let n = a.pow(x, 2)
  assert_true(@ode.is_exact(a, m, n, "x", "y"))
  assert_true(@ode.solve_exact(a, m, n, "x", "y") is Some(_))
  let sep = @ode.solve_separable(a, y, x, "y", "x")
  assert_true(sep is Some(_))
  let bern = @ode.solve_bernoulli(1.0, 2.0, 2)
  assert_true(bern is FirstOrder(..))
  let nth = @ode.solve_nth_order_const([1.0, -6.0, 11.0, -6.0])
  assert_eq(nth.real_roots.length(), 3)
  let (lx, ly) = @ode.solve_laplace_system(0.0, 1.0, -1.0, 0.0, 1.0, 0.0, 0.0)
  assert_true(approx_eq(lx, 1.0) && approx_eq(ly, 0.0))
  // Laplacian of harmonic function x^2 - y^2 is 0
  let harm = a.sub(a.pow(x, 2), a.pow(y, 2))
  let lap = @moonsym.laplacian(a, harm, ["x", "y"])
  assert_true(approx_eq(a.eval(lap, Map([("x", 3.0), ("y", 5.0)])), 0.0))
  let c = @ode.curl(a, [y, a.int(0L), a.int(0L)], ["x", "y", "z"])
  assert_true(approx_eq(a.eval(c[2], Map([])), -1.0))
}

///|
test "bareiss_det, rref, solve_linear, inv, nullspace, eigenvalues" {
  let a = @moonsym.arena()
  let mat = @linalg.SymMat::new(2, 2, [
    a.int(2L),
    a.int(1L),
    a.int(1L),
    a.int(3L),
  ])
  assert_true(approx_eq(a.eval(@linalg.bareiss_det(a, mat), Map([])), 5.0))
  guard @linalg.rref(a, mat) is Some((r, pivs)) else {
    assert_true(false)
    return
  }
  assert_eq(pivs, [0, 1])
  assert_true(approx_eq(a.eval(r.at(0, 0), Map([])), 1.0))
  guard @linalg.inv(a, mat) is Some(inv_m) else {
    assert_true(false)
    return
  }
  // (2*inv[0,0] + 1*inv[1,0]) == 1
  let check00 = 2.0 * a.eval(inv_m.at(0, 0), Map([])) +
    a.eval(inv_m.at(1, 0), Map([]))
  assert_true(approx_eq(check00, 1.0))
  guard @linalg.solve_linear(a, mat, [a.int(5L), a.int(5L)]) is Some(sol) else {
    assert_true(false)
    return
  }
  assert_true(approx_eq(a.eval(sol[0], Map([])), 2.0))
  assert_true(approx_eq(a.eval(sol[1], Map([])), 1.0))
  let sing = @linalg.SymMat::new(2, 2, [
    a.int(1L),
    a.int(2L),
    a.int(2L),
    a.int(4L),
  ])
  assert_eq(@linalg.nullspace(a, sing).length(), 1)
  let evs = @linalg.eigenvalues_exact(a, mat)
  assert_eq(evs.length(), 2)
}

///|
test "FloatTape zero-alloc eval_into, grad, hvp, and f64 moonir" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  // f(x, y) = x^2 + 3*x*y + sin(y)
  let f = a.add(a.add(a.pow(x, 2), a.mul(a.int(3L), a.mul(x, y))), a.sin(y))
  let tape = @moonsym.float_tape(a, [f], ["x", "y"])
  let ws = @codegen.FloatWorkspace::for_tape(tape)
  let out : Array[Double] = [0.0]
  tape.eval_into([2.0, 1.0][:], ws, out)
  let expected = a.eval(f, Map([("x", 2.0), ("y", 1.0)]))
  assert_true(approx_eq(out[0], expected, tol=1.0e-12))
  let g = @codegen.eval_grad(a, f, ["x", "y"], [2.0, 1.0][:])
  assert_true(approx_eq(g[0], 7.0, tol=1.0e-12))
  assert_true(approx_eq(g[1], 6.0 + @math.cos(1.0), tol=1.0e-12))
  let hvp = @codegen.eval_hvp(a, f, ["x", "y"], [2.0, 0.0][:], [1.0, 0.0][:])
  assert_true(approx_eq(hvp[0], 2.0, tol=1.0e-6))
  assert_true(approx_eq(hvp[1], 3.0, tol=1.0e-6))
  let m = @codegen.lower_f64_to_ir(a, f, ["x", "y"])
  assert_true(m.find_function("sym_eval_f64") is Some(_))
}
