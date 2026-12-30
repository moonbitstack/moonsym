name = "moonbitstack/moonsym"

version = "0.2.2"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsym"

license = "Apache-2.0"

keywords = [
  "symbolic",
  "cas",
  "sympy",
  "symengine",
  "algebra",
  "calculus",
  "groebner",
  "egraph",
  "jacobian",
  "hessian",
  "pde",
  "ode",
  "codegen",
  "wasm",
  "elf64",
  "factorization",
  "gruntz",
  "risch",
]

description = "Pure symbolic computer algebra system (CAS): hash-consed DAG, e-graph rewriting, Groebner bases, calculus, ODE, symbolic linalg, and CSE/moonir sparse Jacobian codegen."

source = "src"

import {
  "moonbitstack/moonstl@0.8.0",
  "moonbitstack/moonnum@0.7.0",
  "moonbitstack/moonast@0.6.0",
  "moonbitstack/moonpsec@0.5.0",
  "moonbitstack/moonsmt@0.2.0",
  "moonbitstack/moonir@0.4.0",
  "moonbitstack/moonknob@0.5.0",
  "moonbitstack/moonward@0.5.0",
}
