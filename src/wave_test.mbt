///|
test "expr knob config, CostModel, eval_exact, and egglog explanations" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let cfg = @expr.SimplifyConfig::resolve(max_iters=4, node_limit=128)
  assert_eq(cfg.max_iters, 4)
  assert_eq(cfg.node_limit, 128)
  let trig = a.add(a.pow(a.sin(x), 2), a.pow(a.cos(x), 2))
  let cm = @expr.DefaultCostModel::{ }
  let (res, steps) = a.explain_simplify(trig, cost=cm, config=cfg)
  assert_true(a.is_one(res))
  assert_true(steps.length() >= 1)
  // Hyperbolic identity: cosh^2(x) - sinh^2(x) -> 1
  let hyp = a.sub(a.pow(a.cosh(x), 2), a.pow(a.sinh(x), 2))
  assert_true(a.is_one(a.simplify_with(hyp, config=cfg)))
  // Rational like-term combination: 2*x + 3*x -> 5*x
  let comb = a.add(a.mul(a.int(2L), x), a.mul(a.int(3L), x))
  let sc = a.simplify(comb)
  assert_true(approx_eq(a.eval(sc, Map([("x", 2.0)])), 10.0))
  // Arbitrary-precision exact evaluation: (1/3 + 1/6)^2 = 1/4
  let r_expr = a.pow(a.add(a.rat(1L, 3L), a.rat(1L, 6L)), 2)
  guard a.eval_exact(r_expr, Map([])) is Some(exact) else {
    assert_true(false)
    return
  }
  assert_eq(exact.to_string(), "1/4")
  // Arena indexing alias a[id]
  assert_eq(a[x], @expr.ExprNode::Sym("x"))
}

///|
test "f4 Macaulay reduction and solve_poly_system real roots" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  // System: x*y - 1 = 0, x - y = 0 -> solutions (1, 1) and (-1, -1)
  let sols = @poly.solve_poly_system([x.mul(y).sub(one), x.sub(y)], ["x", "y"])
  assert_eq(sols.length(), 2)
  for s in sols {
    let xv = s["x"]
    let yv = s["y"]
    assert_true(approx_eq(xv * yv - 1.0, 0.0, tol=1.0e-5))
    assert_true(approx_eq(xv - yv, 0.0, tol=1.0e-5))
  }
  // Univariate real root isolation for x^2 - 2 = 0
  let p = x.mul(x).sub(@poly.Poly::const_int(2L))
  let roots = @poly.isolate_real_roots(p, "x")
  assert_eq(roots.length(), 2)
  assert_true(approx_eq(roots[0], -1.41421356237, tol=1.0e-7))
  assert_true(approx_eq(roots[1], 1.41421356237, tol=1.0e-7))
}

///|
test "limit_exact cancels high-order 0/0, special functions, and symbolic definite integral" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  // (exp(x) - 1 - x - x^2/2) / x^3 -> 1/6 as x -> 0
  let num = a.sub(
    a.sub(a.sub(a.exp(x), a.int(1L)), x),
    a.mul(a.rat(1L, 2L), a.pow(x, 2)),
  )
  let f = a.mul(num, a.pow(x, -3))
  guard @cas.limit_exact(a, f, "x", a.int(0L)) is Some(Exact(lim_e)) else {
    assert_true(false)
    return
  }
  assert_eq(lim_e, a.rat(1L, 6L))
  // Orthogonal polynomials: P_2(2) = (3*4 - 1)/2 = 5.5, T_2(2) = 2*4 - 1 = 7, H_2(2) = 4*4 - 2 = 14
  assert_true(
    approx_eq(
      @cas.legendre_p(a, 2, x) |> e => { a.eval(e, Map([("x", 2.0)])) },
      5.5,
    ),
  )
  assert_true(
    approx_eq(
      @cas.chebyshev_t(a, 2, x) |> e => { a.eval(e, Map([("x", 2.0)])) },
      7.0,
    ),
  )
  assert_true(
    approx_eq(
      @cas.hermite_h(a, 2, x) |> e => { a.eval(e, Map([("x", 2.0)])) },
      14.0,
    ),
  )
  assert_true(
    approx_eq(
      @cas.laguerre_l(a, 2, x) |> e => { a.eval(e, Map([("x", 2.0)])) },
      -1.0,
    ),
  )
  assert_eq(@cas.gamma_int(5), 24L)
  assert_true(approx_eq(@cas.erf_approx(0.0), 0.0, tol=1.0e-6))
  assert_true(approx_eq(@cas.erf_approx(1.0), 0.84270079, tol=1.0e-6))
  assert_true(approx_eq(@cas.erfc_approx(1.0), 1.0 - @cas.erf_approx(1.0)))
  // Exact symbolic definite integral: ∫_0^b 2*x dx = b^2
  let b = a.sym("b")
  guard @cas.integrate_exact_definite(a, a.mul(a.int(2L), x), "x", a.int(0L), b)
    is Some(area_e) else {
    assert_true(false)
    return
  }
  assert_true(approx_eq(a.eval(area_e, Map([("b", 3.0)])), 9.0))
}

///|
test "symbolic 2x2 inv and jordan_form canonical decomposition" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let m_sym = @linalg.SymMat::new(2, 2, [x, y, a.int(0L), a.int(1L)])
  guard @linalg.inv(a, m_sym) is Some(inv_sym) else {
    assert_true(false)
    return
  }
  let env : Map[String, Double] = Map([("x", 2.0), ("y", 3.0)])
  // At x=2, y=3: inv = [[1/2, -3/2], [0, 1]]
  assert_true(approx_eq(a.eval(inv_sym.at(0, 0), env), 0.5))
  assert_true(approx_eq(a.eval(inv_sym.at(0, 1), env), -1.5))
  // Defective matrix [[2, 1], [0, 2]] has Jordan block [[2, 1], [0, 2]]
  let def_m = @linalg.SymMat::new(2, 2, [
    a.int(2L),
    a.int(1L),
    a.int(0L),
    a.int(2L),
  ])
  guard @linalg.jordan_form(a, def_m) is Some(jf) else {
    assert_true(false)
    return
  }
  assert_true(approx_eq(a.eval(jf.j.at(0, 0), Map([])), 2.0))
  assert_true(approx_eq(a.eval(jf.j.at(0, 1), Map([])), 1.0))
  assert_true(approx_eq(a.eval(jf.j.at(1, 0), Map([])), 0.0))
  assert_true(approx_eq(a.eval(jf.j.at(1, 1), Map([])), 2.0))
}

///|
test "horner optimization reduces multiplies and emit_mbt/emit_wgsl generate code" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  // p(x) = 1 + 2*x + 3*x^2 + 4*x^3
  let p = a.add(
    a.add(a.int(1L), a.mul(a.int(2L), x)),
    a.add(a.mul(a.int(3L), a.pow(x, 2)), a.mul(a.int(4L), a.pow(x, 3))),
  )
  let h = @codegen.horner(a, p, ["x"])
  assert_true(@codegen.mul_count(a, h) <= @codegen.mul_count(a, p))
  let env : Map[String, Double] = Map([("x", 2.5)])
  assert_true(approx_eq(a.eval(h, env), a.eval(p, env), tol=1.0e-12))
  let prog = @codegen.optimize_cse(a, [p], ["x"])
  let mbt = @codegen.emit_mbt(prog, ["x"], fn_name="eval_poly")
  assert_true(mbt.contains("pub fn eval_poly(x : Double) -> Double"))
  let wgsl = @codegen.emit_wgsl(prog, ["x"], fn_name="eval_poly")
  assert_true(wgsl.contains("fn eval_poly(x: f32) -> f32"))
}
