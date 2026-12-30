///|
fn close_mat(
  actual : Double,
  expected : Double,
  tol~ : Double = 1.0e-9,
) -> Bool {
  (actual - expected).abs() <= tol
}

///|
fn empty_env() -> Map[String, Double] {
  Map([])
}

///|
test "determinant of 1x1 and 2x2 symbolic matrices" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let m1 = @linalg.SymMat::new(1, 1, [a.add(x, a.int(1L))])
  assert_eq(@linalg.det(a, m1), a.add(x, a.int(1L)))
  assert_eq(m1.at(0, 0), a.add(x, a.int(1L)))

  let m2 = @linalg.SymMat::new(2, 2, [
    a.add(x, a.int(1L)),
    y,
    a.int(2L),
    a.sub(x, a.int(1L)),
  ])
  let d = @linalg.det(a, m2)
  // det = (x+1)(x-1) - 2y
  let expected = a.sub(
    a.mul(a.add(x, a.int(1L)), a.sub(x, a.int(1L))),
    a.mul(y, a.int(2L)),
  )
  assert_eq(d, expected)
  assert_eq(m2.at(0, 1), y)
  assert_eq(m2.at(1, 0), a.int(2L))
  assert_true(close_mat(a.eval(d, Map([("x", 3.0), ("y", 2.0)])), 4.0))
}

///|
test "determinant of a 3x3 matrix expands along the first row" {
  let a = @expr.SymArena::new()
  let m = @linalg.SymMat::new(3, 3, [
    a.int(2L),
    a.int(0L),
    a.int(1L),
    a.int(3L),
    a.int(0L),
    a.int(0L),
    a.int(5L),
    a.int(1L),
    a.int(1L),
  ])
  let d = @linalg.det(a, m)
  assert_true(close_mat(a.eval(d, empty_env()), 3.0))
  // A triangular matrix has the product of its diagonal as determinant.
  let x = a.sym("x")
  let t = @linalg.SymMat::new(3, 3, [
    a.int(2L),
    a.int(7L),
    a.int(-1L),
    a.int(0L),
    x,
    a.int(4L),
    a.int(0L),
    a.int(0L),
    a.int(3L),
  ])
  let dt = @linalg.det(a, t)
  assert_true(close_mat(a.eval(dt, Map([("x", 5.0)])), 30.0))
}

///|
test "determinant of empty or non-square matrices is zero" {
  let a = @expr.SymArena::new()
  let empty = @linalg.SymMat::new(0, 0, [])
  assert_true(a.is_zero(@linalg.det(a, empty)))
  let wide = @linalg.SymMat::new(1, 2, [a.int(1L), a.int(2L)])
  assert_true(a.is_zero(@linalg.det(a, wide)))
  let tall = @linalg.SymMat::new(2, 1, [a.int(3L), a.int(4L)])
  assert_true(a.is_zero(@linalg.det(a, tall)))
}

///|
test "characteristic polynomial equals det(lambda*I - m)" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let m = @linalg.SymMat::new(2, 2, [a.int(1L), a.int(2L), a.int(3L), a.int(4L)])
  let cp = @linalg.char_poly(a, m, "λ")
  // trace = 5, determinant = -2: the polynomial evaluates to
  // lambda^2 - 5*lambda - 2 at every sample point.
  for lam in [0.0, 1.0, 2.0, -3.0] {
    assert_true(
      close_mat(a.eval(cp, Map([("λ", lam)])), lam * lam - 5.0 * lam - 2.0),
    )
  }
  // 1x1 matrix [[x]] has characteristic polynomial lambda - x.
  let one = @linalg.SymMat::new(1, 1, [x])
  let cp1 = @linalg.char_poly(a, one, "L")
  assert_eq(cp1, a.sub(a.sym("L"), x))
  assert_true(close_mat(a.eval(cp1, Map([("L", 3.0), ("x", 1.0)])), 2.0))
}

///|
test "symbolic matrix arithmetic, inv_sym, solve_linear_sym and Berkowitz char_poly" {
  let a = @expr.SymArena::new()
  let p = a.sym("p")
  let q = a.sym("q")
  let m = @linalg.SymMat::new(2, 2, [p, a.int(1L), a.int(0L), q])
  let minv = @linalg.inv_sym(a, m).unwrap()
  let prod = @linalg.mat_mul(a, m, minv).unwrap()
  let env : Map[String, Double] = Map([("p", 3.0), ("q", 4.0)])
  assert_true(close_mat(a.eval(prod.at(0, 0), env), 1.0))
  assert_true(close_mat(a.eval(prod.at(0, 1), env), 0.0))
  assert_true(close_mat(a.eval(prod.at(1, 0), env), 0.0))
  assert_true(close_mat(a.eval(prod.at(1, 1), env), 1.0))
  assert_true(close_mat(a.eval(@linalg.mat_trace(a, m), env), 7.0))

  // Symbolic 3x3 diagonal matrix inverse
  let d3 = @linalg.SymMat::new(3, 3, [
    p,
    a.int(0L),
    a.int(0L),
    a.int(0L),
    q,
    a.int(0L),
    a.int(0L),
    a.int(0L),
    a.int(2L),
  ])
  let d3_inv = @linalg.inv_sym(a, d3).unwrap()
  let d3_id = @linalg.mat_mul(a, d3, d3_inv).unwrap()
  assert_true(close_mat(a.eval(d3_id.at(0, 0), env), 1.0))
  assert_true(close_mat(a.eval(d3_id.at(1, 1), env), 1.0))
  assert_true(close_mat(a.eval(d3_id.at(2, 2), env), 1.0))

  // Cramer solve_linear_sym
  let sol = @linalg.solve_linear_sym(a, m, [a.int(5L), a.int(8L)]).unwrap()
  // q=4 -> y=2; p*x + 2 = 5 -> x=1
  assert_true(close_mat(a.eval(sol[0], env), 1.0))
  assert_true(close_mat(a.eval(sol[1], env), 2.0))

  // Berkowitz characteristic polynomial matches det(lam*I - M)
  let m3 = @linalg.SymMat::new(3, 3, [
    a.int(2L),
    a.int(1L),
    a.int(0L),
    a.int(0L),
    a.int(3L),
    a.int(4L),
    a.int(1L),
    a.int(0L),
    a.int(1L),
  ])
  let cp_det = @linalg.char_poly(a, m3, "λ")
  let cp_bk = @linalg.char_poly_berkowitz(a, m3, "λ")
  for lam in [-1.0, 0.0, 2.0, 5.0] {
    let lenv : Map[String, Double] = Map([("λ", lam)])
    assert_true(close_mat(a.eval(cp_bk, lenv), a.eval(cp_det, lenv)))
  }

  // mat_add and mat_transpose
  let mt = @linalg.mat_transpose(m)
  assert_eq(mt.at(0, 1), a.int(0L))
  assert_eq(mt.at(1, 0), a.int(1L))
  let sum = @linalg.mat_add(a, m, mt).unwrap()
  assert_true(close_mat(a.eval(sum.at(0, 0), env), 6.0))
}
