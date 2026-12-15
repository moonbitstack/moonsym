---
name: moonsym
description: "Symbolic CAS in MoonBit: hash-consed DAG, e-graph rewriting, Groebner bases, calculus, ODE, symbolic linalg, and sparse Jacobian codegen."
---

# moonsym

Use `@moonsym` for symbolic differentiation, integration, Taylor series, Gröbner bases, and sparse Jacobian codegen.

```moonbit
test "skill_sparse_jacobian" {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let jac = @moonsym.sparse_jacobian(a, [a.pow(x, 2), y], ["x", "y"])
  assert_eq(jac.length(), 2)
}
```
