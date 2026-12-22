#!/usr/bin/env python3
"""Independent SymPy reference verification for moonsym."""

import sympy as sp


def main() -> int:
    x, y = sp.symbols("x y", real=True)
    f = x**3 * sp.sin(y) + sp.exp(2 * x)
    df_dx = sp.diff(f, x)
    df_dy = sp.diff(f, y)
    val_dx = float(df_dx.subs({x: 1.0, y: 0.5}))
    val_dy = float(df_dy.subs({x: 1.0, y: 0.5}))

    # Integral of 3*x**2 + cos(x)
    integ = sp.integrate(3 * x**2 + sp.cos(x), x)
    integ_val = float(integ.subs(x, 1.0) - integ.subs(x, 0.0))

    # Taylor of exp(x) at 0 order 4
    tay = sp.series(sp.exp(x), x, 0, 5).removeO()
    tay_val = float(tay.subs(x, 0.5))

    # Symbolic 2x2 determinant
    M = sp.Matrix([[x + 1, y], [2, x - 1]])
    det_val = int(sp.det(M).subs({x: 3, y: 2}))

    # Groebner basis of [x*y - 1, x - y]
    gb = sp.groebner([x * y - 1, x - y], x, y, order="lex")
    assert gb.polys[-1].as_expr() == y**2 - 1

    # Factorization & partial fractions
    fact = sp.factor(x**2 - 1)
    assert sp.expand(fact) == x**2 - 1
    ap = sp.apart(1 / (x**2 - 1), x)
    assert sp.simplify(ap - 1 / (x**2 - 1)) == 0

    # Gruntz limit: (exp(x) - 1)/x -> 1 and x*ln(x) -> 0+
    assert sp.limit((sp.exp(x) - 1) / x, x, 0) == 1
    assert sp.limit(x * sp.log(x), x, 0, "+") == 0

    # Matrix RREF, inverse, and Bareiss determinant
    A = sp.Matrix([[2, 1], [1, 3]])
    assert sp.det(A) == 5
    assert A * A.inv() == sp.eye(2)
    rref_m, pivs = A.rref()
    assert rref_m == sp.eye(2) and pivs == (0, 1)

    # PDE Laplacian of x^2 - y^2 is 0 (harmonic)
    lap = sp.diff(x**2 - y**2, x, 2) + sp.diff(x**2 - y**2, y, 2)
    assert lap == 0

    print(
        "verify_sym_ref OK:"
        f" df_dx={val_dx:.10f}"
        f" df_dy={val_dy:.10f}"
        f" integ={integ_val:.10f}"
        f" tay={tay_val:.10f}"
        f" det={det_val}"
        " factor/apart/limit/inv/laplacian=OK"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
