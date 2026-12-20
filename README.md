<p align="center"><img src="docs/assets/logo.svg" width="112" height="112" alt="moonsym"></p>

<h1 align="center">moonsym</h1>

<p align="center">Exact symbolic algebra in MoonBit: hash-consed expressions, e-graph equivalence, calculus, Gröbner bases, ODEs and sparse integer codegen.</p>

<p align="center">
  <a href="https://moonbitstack.github.io/moonsym/">Home</a> ·
  <a href="https://moonbitstack.github.io/moonsym/guide.html">Guide</a> ·
  <a href="https://moonbitstack.github.io/moonsym/api.html">API</a> ·
  <a href="https://mooncakes.io/docs/moonbitstack/moonsym">mooncakes</a>
</p>

## Install

```sh
moon add moonbitstack/moonsym
```

The library works on the `wasm`, `wasm-gc`, `js` and `native` targets.

## Quick start

```moonbit
test "readme_quick_start" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let df = @moonsym.diff(a, a.pow(x, 3), "x")
  assert_eq(a.to_infix(df), "(3 * (x^2))")
  assert_eq(a.eval(df, Map([("x", 2.0)])), 12.0)
}
```

## Packages

| Package | What it does |
|:--|:--|
| `moonsym` | Entry points: `arena`, `diff`, `integrate`, `taylor`, `sparse_jacobian`. |
| `moonsym/expr` | Hash-consing `SymArena`, exact `Rat` nodes, `ExprNode` constructors, evaluation, canonical infix printing and e-graph equivalence. |
| `moonsym/poly` | Multivariate rational polynomials, multivariate `reduce` and Buchberger `groebner_buchberger`. |
| `moonsym/cas` | Closed-form `diff`, optional `integrate`, `taylor` and SMT-backed `check_assumption_sat`. |
| `moonsym/ode` | Root classification for `a*y'' + b*y' + c*y = 0`, initial-value evaluation and first-order linear solutions. |
| `moonsym/linalg` | Dense `SymMat`, cofactor `det` and `char_poly`. |
| `moonsym/codegen` | `cse` programs, `sparse_jacobian`, `sparse_hessian`, `Int32` IR lowering, register VM evaluation, Wasm and ELF64 emission. |
| `moonsym/laws` | Proved invariants for derivative degrees, polynomial products, CSE bounds, Taylor term counts and matrix sizes. |

## Expressions and equivalence

Every node is interned in a `SymArena`, so structurally equal subexpressions share one `ExprId`. Sums and products flatten as they are built, rationals stay exact, and `simplify_egraph_equiv` saturates an e-graph to decide whether two trees are equal under the `add-zero`, `mul-one` and `mul-zero` rules.

```moonbit
test "readme_expressions" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  assert_eq(a.sym("x"), x)
  assert_eq(a.to_infix(a.mul(a.rat(1L, 2L), a.rat(2L, 3L))), "(1/3)")
  let rewritten = a.add(x, a.mul(y, a.int(0L)))
  assert_true(a.simplify_egraph_equiv(rewritten, x))
  assert_false(a.simplify_egraph_equiv(a.add(x, y), x))
}
```

## Calculus

`diff` applies the sum, product, power, trigonometric, exponential and logarithm rules. `integrate` returns an optional antiderivative and reports `None` for shapes outside its rules. `taylor` expands around a centre with exact rational coefficients.

```moonbit
test "readme_calculus" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let f = a.add(a.mul(a.pow(x, 3), a.sin(y)), a.exp(a.mul(a.int(2L), x)))
  let df_dx = @moonsym.diff(a, f, "x")
  assert_eq(a.to_infix(df_dx), "((3 * (x^2) * sin(y)) + (exp((2 * x)) * 2))")
  let g = a.add(a.mul(a.int(3L), a.pow(x, 2)), a.cos(x))
  let ig = @moonsym.integrate(a, g, "x").unwrap()
  assert_eq(a.to_infix(ig), "((3 * (1/3) * (x^3)) + sin(x))")
  let t = @moonsym.taylor(a, a.exp(x), "x", 0.0, 4)
  assert_eq(a.eval(t, Map([("x", 0.5)])), 1.6484375)
}
```

## Polynomials and symbolic matrices

```moonbit
test "readme_polynomials" {
  let x = @poly.Poly::var_sym("x")
  let y = @poly.Poly::var_sym("y")
  let one = @poly.Poly::const_int(1L)
  let basis = @poly.groebner_buchberger([x.mul(y).sub(one), x.sub(y)], ["x", "y"])
  assert_true(basis.contains(y.mul(y).sub(one)))
  let a = @moonsym.arena()
  let m = @linalg.SymMat::new(2, 2, [
    a.add(a.sym("x"), a.int(1L)), a.sym("y"),
    a.int(2L), a.sub(a.sym("x"), a.int(1L)),
  ])
  let d = @linalg.det(a, m)
  assert_eq(a.eval(d, Map([("x", 3.0), ("y", 2.0)])), 4.0)
}
```

## Sparse derivatives and integer codegen

`sparse_jacobian` and `sparse_hessian` skip zero entries. `cse` emits each shared DAG node once. Integer expressions lower to a verified `Int32` function that runs in the register VM, compiles to WebAssembly and emits an ELF64 object.

```moonbit
test "readme_codegen" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let jac = @moonsym.sparse_jacobian(a, [a.mul(a.pow(x, 2), a.sin(y)), a.add(x, a.exp(y))], ["x", "y"])
  assert_eq(jac.length(), 4)
  let program = @codegen.cse(a, [a.mul(a.add(x, y), x), a.add(x, y)])
  assert_eq(program.outputs.length(), 2)
  let poly = a.add(a.pow(x, 2), a.mul(a.int(2L), y))
  assert_eq(@codegen.eval_i32_vm(a, poly, ["x", "y"], [3, 4][:], opt=true), 17)
  let wasm = @codegen.lower_i32_to_wasm(a, poly, ["x", "y"])
  assert_eq(wasm[0:4], b"\x00asm"[:])
}
```

## ODEs and assumptions

```moonbit
test "readme_odes" {
  let sol = @ode.solve_second_order_const(1.0, 2.0, 5.0)
  match sol {
    ComplexConjugate(alpha~, beta~) => {
      assert_eq(alpha, -1.0)
      assert_eq(beta, 2.0)
    }
    _ => assert_true(false)
  }
  assert_eq(@ode.eval_second_order_ivp(sol, 1.0, 0.0, 0.0), 1.0)
  let sat = "(set-logic QF_LIA)(declare-fun x () Int)(assert (> x 0))(check-sat)"
  assert_true(@cas.check_assumption_sat(sat))
}
```

## Documentation

- [Home](https://moonbitstack.github.io/moonsym/) — what is on the desk and a live scratchpad derivation.
- [Guide](https://moonbitstack.github.io/moonsym/guide.html) — progressive chapters with compiling blocks and real outputs.
- [Derivation Desk](https://moonbitstack.github.io/moonsym/playground.html) — interactive symbolic algebra running in the browser.
- [API reference](https://moonbitstack.github.io/moonsym/api.html) — every public value, type and method of all packages.

## Conformance

CI verifies all targets on `ubuntu-26.04`, `macos-26`, and `windows-2025`, and runs a parallel `conformance` job covering `moon prove src/laws` formal invariants, `scripts/verify_sym_ref.py`, `moon test` conformance suite.

## License

Apache-2.0. See [LICENSE](LICENSE).
