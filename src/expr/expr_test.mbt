///|
fn close_enough(
  actual : Double,
  expected : Double,
  tol~ : Double = 1.0e-9,
) -> Bool {
  (actual - expected).abs() <= tol
}

///|
test "interning shares ids and normalizes rationals" {
  let a = @expr.SymArena::new()
  let x1 = a.sym("x")
  let x2 = a.sym("x")
  let y = a.sym("y")
  assert_eq(x1, x2)
  assert_true(x1 != y)
  assert_eq(a.to_infix(x1), "x")
  assert_eq(a.to_infix(y), "y")

  assert_eq(a.rat(2L, 4L), a.rat(3L, 6L))
  assert_eq(a.to_infix(a.rat(2L, 4L)), "(1/2)")
  assert_eq(a.to_infix(a.rat(4L, -8L)), "(-1/2)")
  assert_eq(a.to_infix(a.rat(5L, 0L)), "0")
  assert_eq(a.to_infix(a.rat(0L, -3L)), "0")
  assert_eq(a.to_infix(a.int(0L)), "0")
  assert_eq(a.to_infix(a.int(7L)), "7")
  assert_true(a.is_zero(a.int(0L)))
  assert_false(a.is_zero(a.int(1L)))
  assert_true(a.is_one(a.int(1L)))
  assert_true(a.is_one(a.rat(3L, 3L)))
  assert_false(a.is_one(a.int(0L)))
  assert_false(a.is_one(x1))
}

///|
test "sums and products flatten and fold identities" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let z = a.sym("z")
  let zero = a.int(0L)
  let one = a.int(1L)

  assert_eq(a.add(x, zero), x)
  assert_eq(a.add(zero, x), x)
  assert_eq(a.mul(x, one), x)
  assert_eq(a.mul(one, x), x)
  assert_eq(a.mul(x, zero), zero)
  assert_eq(a.mul(zero, x), zero)

  let nested_sum = a.add(a.add(x, y), z)
  assert_eq(a.to_infix(nested_sum), "(x + y + z)")
  let nested_product = a.mul(a.mul(x, y), z)
  assert_eq(a.to_infix(nested_product), "(x * y * z)")

  assert_eq(a.to_infix(a.add(a.int(1L), a.rat(1L, 2L))), "(3/2)")
  assert_eq(a.to_infix(a.mul(a.rat(2L, 3L), a.rat(3L, 4L))), "(1/2)")
  assert_eq(a.to_infix(a.sub(x, y)), "(x + (-1 * y))")
}

///|
test "power construction and exact rational powers" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let zero = a.int(0L)
  let one = a.int(1L)
  assert_eq(a.pow(x, 0), one)
  assert_eq(a.pow(x, 1), x)
  assert_eq(a.pow(one, 5), one)
  assert_eq(a.pow(zero, 3), zero)
  assert_eq(a.pow(a.rat(2L, 3L), 2), a.rat(4L, 9L))
  assert_eq(a.pow(a.rat(-2L, 3L), 3), a.rat(-8L, 27L))
  assert_eq(a.to_infix(a.pow(x, 3)), "(x^3)")
  assert_eq(a.node(a.pow(x, 3)), @expr.ExprNode::Pow(x, 3))
  assert_true(a.pow(x, 2) != a.pow(x, 3))
}

///|
test "eval covers rationals, symbols and elementary functions" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let env : Map[String, Double] = Map([("x", 2.0)])
  assert_eq(a.eval(a.rat(3L, 4L), env), 0.75)
  assert_eq(a.eval(x, env), 2.0)
  assert_eq(a.eval(y, env), 0.0)
  assert_true(close_enough(a.eval(a.sin(x), env), 0.9092974268256817))
  assert_true(close_enough(a.eval(a.cos(x), env), -0.4161468365471424))
  assert_true(close_enough(a.eval(a.exp(x), env), 7.38905609893065))
  assert_true(close_enough(a.eval(a.ln(x), env), 0.6931471805599453))
  let f = a.add(a.mul(a.pow(x, 2), a.sin(x)), a.exp(y))
  assert_true(close_enough(a.eval(f, env), 4.0 * 0.9092974268256817 + 1.0))
}

///|
test "to_infix renders every node constructor" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let one = a.int(1L)
  let two = a.int(2L)
  let f = a.add(a.sin(a.cos(x)), a.mul(a.exp(x), a.ln(a.add(x, one))))
  assert_eq(a.to_infix(f), "(sin(cos(x)) + (exp(x) * ln((x + 1))))")
  assert_eq(a.to_infix(a.sub(two, one)), "1")
}

///|
test "egraph equivalence saturates local rewrite rules" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let zero = a.int(0L)
  let one = a.int(1L)
  assert_true(a.simplify_egraph_equiv(a.add(x, zero), x))
  assert_true(a.simplify_egraph_equiv(x, a.add(x, zero)))
  assert_true(a.simplify_egraph_equiv(a.mul(x, one), x))
  assert_true(a.simplify_egraph_equiv(a.mul(x, zero), zero))
  assert_true(a.simplify_egraph_equiv(a.add(x, a.mul(y, zero)), x))
  assert_true(a.simplify_egraph_equiv(a.mul(x, a.mul(y, one)), a.mul(x, y)))
  assert_false(a.simplify_egraph_equiv(a.add(x, y), x))
  assert_false(a.simplify_egraph_equiv(a.mul(x, y), x))
  assert_false(a.simplify_egraph_equiv(a.pow(x, 2), x))
  // A compound rewrite chain: (x * 1) + (y * 0) rewrites to x.
  let compound = a.add(a.mul(x, one), a.mul(y, zero))
  assert_true(a.simplify_egraph_equiv(compound, x))
}
