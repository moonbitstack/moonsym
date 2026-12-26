name = "moonbitstack/moonsym"

version = "0.1.7"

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
  "moonbitstack/moonstl@0.7.2",
  "moonbitstack/moonnum@0.6.1",
  "moonbitstack/moonast@0.5.0",
  "moonbitstack/moonpsec@0.4.1",
  "moonbitstack/moonsmt@0.1.7",
  "moonbitstack/moonir@0.3.1",
}
