# moonsym

Pure symbolic computer algebra system (CAS) in MoonBit: hash-consed expression DAG, e-graph rewriting (`moonstl/egraph`), Buchberger Gröbner bases, symbolic calculus (`diff`/`integrate`/`taylor`), SMT assumption checks (`moonsmt`), ODEs, symbolic determinants, and CSE / `moonir` Wasm sparse Jacobian codegen.

## Quick Start

```moonbit
test "readme_quick_start" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let df = @moonsym.diff(a, a.pow(x, 3), "x")
  assert_eq(a.eval(df, Map([("x", 2.0)])), 12.0)
}
```

## Conformance

- Symbolic differentiation, polynomial ring, and expression simplification laws proved in `src/laws` (`moon prove src/laws`) and cross-checked against `sympy` (`scripts/verify_sym_ref.py`).
