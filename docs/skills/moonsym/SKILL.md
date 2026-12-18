---
name: moonsym
description: "Symbolic computer algebra in MoonBit: hash-consed expression DAGs, e-graph equivalence, differentiation, integration, Taylor series, Gröbner bases, ODEs, symbolic matrices and sparse Wasm/ELF64 codegen."
---

# moonsym

Use this skill when a MoonBit program needs exact symbolic algebra instead of numeric arrays: build expression trees, test rewrite equivalence, differentiate or integrate symbolically, expand Taylor polynomials, compute Gröbner bases, classify linear ODEs, or extract sparse Jacobians and lower integer expressions to a register VM, Wasm or ELF64.

## Install

```sh
moon add moonbitstack/moonsym
```

Packages: `moonbitstack/moonsym` (entry functions), `moonbitstack/moonsym/expr`, `.poly`, `.cas`, `.ode`, `.linalg`, `.codegen` and `.laws`.

## Build, differentiate and evaluate

`@moonsym.arena()` returns a hash-consing arena. Create symbols and constants on the arena, combine them with `a.add`, `a.sub`, `a.mul`, `a.pow`, `a.sin`, `a.cos`, `a.exp` and `a.ln`, then read results with `a.to_infix` or plug in numbers with `a.eval`.

```moonbit
test "skill_expressions" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let f = a.add(a.mul(a.pow(x, 3), a.sin(y)), a.exp(a.mul(a.int(2L), x)))
  let df_dx = @moonsym.diff(a, f, "x")
  assert_eq(a.to_infix(df_dx), "((3 * (x^2) * sin(y)) + (exp((2 * x)) * 2))")
  assert_eq(a.to_infix(@moonsym.diff(a, f, "y")), "(cos(y) * (x^3))")
  let env : Map[String, Double] = Map([("x", 1.0), ("y", 0.5)])
  assert_true((a.eval(df_dx, env) - 16.2163888137).abs() < 1.0e-7)
}
```

`@moonsym.integrate` returns `ExprId?`; `None` means no rule applies. `@moonsym.taylor(a, expr, variable, centre, order)` expands around `centre`.

```moonbit
test "skill_calculus" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let g = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x))
  let ig = @moonsym.integrate(a, g, "x").unwrap()
  assert_eq(a.to_infix(ig), "((3 * (1/3) * (x^3)) + sin(x))")
  let t = @moonsym.taylor(a, a.exp(x), "x", 0.0, 4)
  assert_eq(a.eval(t, Map([("x", 0.5)])), 1.6484375)
  assert_eq(@moonsym.integrate(a, a.sin(a.pow(x, 2)), "x") is None, true)
}
```

Use `a.to_infix(id)` for a string, `a.eval(id, env)` for a number and `a.node(id)` when pattern matching on the tree.

## E-graph equivalence and assumptions

`a.simplify_egraph_equiv(left, right)` saturates `add-zero`, `mul-one` and `mul-zero` in an e-graph and reports whether the two expressions share an e-class. `@cas.check_assumption_sat` takes an SMT-LIB script and reports whether the solver answer contains `sat`.

```moonbit
test "skill_equivalence" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  assert_true(a.simplify_egraph_equiv(a.add(x, a.mul(y, a.int(0L))), x))
  assert_false(a.simplify_egraph_equiv(a.add(x, y), x))
  assert_true(@cas.check_assumption_sat("(set-logic QF_LIA)(declare-fun x () Int)(assert (> x 0))(check-sat)"))
}
```

## Polynomials, matrices and ODEs

```moonbit
test "skill_polynomials" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let basis = @poly.groebner_buchberger([x.mul(y).sub(one), x.sub(y)], ["x", "y"])
  assert_true(basis.contains(y.mul(y).sub(one)))
  let a = @moonsym.arena()
  let m = @linalg.SymMat::new(2, 2, [a.int(1L), a.int(2L), a.int(3L), a.int(4L)])
  assert_eq(a.eval(@linalg.det(a, m), Map([])), -2.0)
  match @ode.solve_second_order_const(1.0, 2.0, 5.0) {
    ComplexConjugate(alpha~, beta~) => assert_eq(alpha, -1.0)
    _ => assert_true(false)
  }
}
```

## Sparse derivatives and integer lowering

`@moonsym.sparse_jacobian` and `@codegen.sparse_hessian` return only nonzero entries. `@codegen.cse` emits unique DAG nodes in dependency order. Integer expressions lower through `@codegen.eval_i32_vm`, `lower_i32_to_wasm` and `lower_i32_to_elf64`.

```moonbit
test "skill_sparse_jacobian" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let jac = @moonsym.sparse_jacobian(a, [a.pow(x, 2), y], ["x", "y"])
  assert_eq(jac.length(), 2)
  let poly = a.add(a.pow(x, 2), a.mul(a.int(2L), y))
  assert_eq(@codegen.eval_i32_vm(a, poly, ["x", "y"], [3, 4][:], opt=true), 17)
  let wasm = @codegen.lower_i32_to_wasm(a, poly, ["x", "y"])
  assert_eq(wasm[0:4], b"\x00asm"[:])
}
```

## Pitfalls

- Integer literals use the `Int64` suffix `L` (`a.int(2L)`, `a.rat(1L, 2L)`); powers take `Int32` exponents.
- Symbols missing from an `eval` environment evaluate to `0.0`.
- `integrate` returns `None` for unsupported shapes; unwrap only when you know the pattern is covered.
- Integer lowering maps unknown symbols to `0`, truncates rational constants toward zero, expands non-negative powers and lowers function nodes outside the integer subset to `0`.
- Gröbner reduction uses lexicographic order over the variable list; a generator list is completed with Buchberger's algorithm and bounded at 16 basis elements.
