///|
test "from_terms reuses existing monomials and merges like terms" {
  let x = @poly.Poly::var_sym("x")
  let term = x.terms[0]
  let doubled = @poly.Poly::from_terms([term, term])
  assert_eq(doubled, x.add(x))
  assert_eq(doubled.terms.length(), 1)
  assert_eq(doubled.terms[0].num, 2L)
  assert_eq(doubled.terms[0].den, 1L)
  assert_eq(doubled.terms[0].powers.get("x"), Some(1))
  // An empty term list is the zero polynomial.
  let empty = @poly.Poly::from_terms([])
  assert_true(empty.is_zero())
  assert_eq(empty, @poly.Poly::zero())
  // Adding then subtracting the same monomial cancels it completely.
  let cancelled = x.add(x).sub(x.mul(@poly.Poly::const_int(2L)))
  assert_true(cancelled.is_zero())
  assert_eq(cancelled.terms.length(), 0)
}

///|
test "zero and constant constructors" {
  assert_true(@poly.Poly::zero().is_zero())
  assert_true(@poly.Poly::const_int(0L).is_zero())
  assert_false(@poly.Poly::const_int(7L).is_zero())
  assert_eq(@poly.Poly::const_int(7L).terms.length(), 1)
  assert_eq(@poly.Poly::const_int(7L).terms[0].num, 7L)
  assert_eq(@poly.Poly::const_int(7L).terms[0].den, 1L)
  assert_eq(@poly.Poly::const_int(-4L).terms[0].num, -4L)
  assert_true(@poly.Poly::var_sym("x").terms.length() == 1)
  assert_eq(@poly.Poly::var_sym("x").terms[0].powers.get("x"), Some(1))
}

///|
test "add, sub and mul produce normalized integer polynomials" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let zero = @poly.Poly::zero()
  let one = @poly.Poly::const_int(1L)
  let two = @poly.Poly::const_int(2L)
  let three = @poly.Poly::const_int(3L)

  let sum = x.add(y)
  assert_eq(sum.terms.length(), 2)
  assert_true(x.sub(x).is_zero())
  assert_eq(x.add(one).sub(one), x)
  assert_eq(x.add(zero), x)
  assert_eq(zero.add(x), x)

  let square = x.add(y).mul(x.add(y))
  let expected = x.mul(x).add(two.mul(x.mul(y))).add(y.mul(y))
  assert_eq(square, expected)
  assert_eq(square.terms.length(), 3)
  // Locate the cross term and check its coefficient and exponents.
  let mut cross_idx = -1
  for i, term in square.terms {
    if term.powers.get("x") == Some(1) && term.powers.get("y") == Some(1) {
      cross_idx = i
    }
  }
  assert_true(cross_idx >= 0)
  let cross = square.terms[cross_idx]
  assert_eq(cross.num, 2L)
  assert_eq(cross.den, 1L)

  assert_true(x.mul(zero).is_zero())
  assert_eq(x.mul(one), x)
  assert_eq(one.mul(x), x)
  let scaled = x.mul(three)
  assert_eq(scaled.terms.length(), 1)
  assert_eq(scaled.terms[0].num, 3L)
  assert_eq(scaled.terms[0].den, 1L)
  // (x + 1)(x - 1) = x^2 - 1.
  let factors = x.add(one).mul(x.sub(one))
  assert_eq(factors, x.mul(x).sub(one))
}

///|
test "reduce removes leading terms under lexicographic order" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  // x^2 divided by (x - 1) leaves 1.
  let divisor = x.sub(one)
  let rem = x.mul(x).reduce([divisor], ["x"])
  assert_eq(rem, one)
  assert_eq(rem.terms.length(), 1)
  // (x^2 - 1) is divisible by both (x - 1) and (x + 1).
  let product = x.sub(one).mul(x.add(one))
  assert_true(product.reduce([x.sub(one)], ["x"]).is_zero())
  assert_true(product.reduce([x.add(one)], ["x"]).is_zero())
  // Division by an empty divisor list leaves the polynomial untouched.
  assert_eq(x.mul(y).reduce([], ["x", "y"]), x.mul(y))
  // A polynomial whose leading term is not divisible stays in the remainder.
  assert_eq(y.reduce([x], ["x", "y"]), y)
}

///|
test "Buchberger basis is monic and reduces every generator" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let g1 = x.mul(y).sub(one)
  let g2 = x.sub(y)
  let basis = @poly.groebner_buchberger([g1, g2], ["x", "y"])
  assert_true(basis.length() >= 2)
  let expected = y.mul(y).sub(one)
  assert_true(basis.contains(expected))
  for g in basis {
    assert_false(g.is_zero())
    // The leading term under lexicographic order over ["x", "y"] is monic.
    let mut lead = g.terms[0]
    for t in g.terms {
      let ex = t.powers.get("x").unwrap_or(0)
      let lx = lead.powers.get("x").unwrap_or(0)
      let ey = t.powers.get("y").unwrap_or(0)
      let ly = lead.powers.get("y").unwrap_or(0)
      if ex > lx || (ex == lx && ey > ly) {
        lead = t
      }
    }
    assert_eq(lead.num, lead.den)
  }
  for g in [g1, g2] {
    assert_true(g.reduce(basis, ["x", "y"]).is_zero())
  }
  // Zero generators are ignored and a scaled generator becomes monic.
  let trivial = @poly.groebner_buchberger([@poly.Poly::zero()], ["x"])
  assert_eq(trivial.length(), 0)
  let four = @poly.Poly::const_int(4L)
  let single = @poly.groebner_buchberger([x.mul(four)], ["x"])
  assert_eq(single.length(), 1)
  assert_eq(single[0], x)
}

///|
test "Buchberger solves a diagonal line and circle system" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let two = @poly.Poly::const_int(2L)
  let circle = x.mul(x).add(y.mul(y)).sub(one)
  let line = x.sub(y)
  let basis = @poly.groebner_buchberger([circle, line], ["x", "y"])
  assert_true(basis.length() >= 2)
  assert_true(circle.reduce(basis, ["x", "y"]).is_zero())
  assert_true(line.reduce(basis, ["x", "y"]).is_zero())
  // y^2 reduces to the constant 1/2 modulo the basis.
  let y2 = y.mul(y).reduce(basis, ["x", "y"])
  assert_eq(y2.terms.length(), 1)
  assert_eq(y2.terms[0].num, 1L)
  assert_eq(y2.terms[0].den, 2L)
  assert_true(y2.terms[0].powers.is_empty())
  // Scaling a generator does not change the monic basis.
  let scaled = @poly.groebner_buchberger([circle.mul(two), line], ["x", "y"])
  assert_eq(scaled.length(), basis.length())
  for p in scaled {
    assert_true(basis.contains(p))
  }
}

///|
test "poly_residual verifies solve_poly_system outputs" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let gens = [x.mul(x).add(y.mul(y)).sub(one), x.sub(y)]
  let sols = @poly.solve_poly_system(gens, ["x", "y"])
  assert_true(sols.length() == 2)
  for sol in sols {
    assert_true(@poly.poly_residual(gens, sol) < 1.0e-6)
  }
}

///|
test "fglm_to_lex and rur_isolate solve zero-dimensional systems" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let gens = [x.mul(x).add(y.mul(y)).sub(one), x.sub(y)]
  let lex = @poly.fglm_to_lex(gens, ["x", "y"])
  assert_true(lex.length() >= 2)
  let sols = @poly.rur_isolate(gens, ["x", "y"])
  assert_eq(sols.length(), 2)
  for sol in sols {
    assert_true(@poly.poly_residual(gens, sol) < 1.0e-6)
  }
}
