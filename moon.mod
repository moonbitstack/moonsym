name = "moonbitstack/moonsym"

version = "0.0.2"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsym"

license = "Apache-2.0"

keywords = [
  "symbolic",
  "cas",
  "algebra",
  "calculus",
  "groebner",
  "egraph",
  "jacobian",
  "moonbit",
]

description = "Pure symbolic computer algebra system (CAS): hash-consed DAG, e-graph rewriting, Groebner bases, calculus, ODE, symbolic linalg, and CSE/moonir sparse Jacobian codegen."

source = "src"

import {
  "moonbitstack/moonstl@0.4.0",
  "moonbitstack/moonnum@0.4.1",
  "moonbitstack/moonast@0.3.3",
  "moonbitstack/moonpsec@0.2.0",
  "moonbitstack/moonsmt@0.0.4",
  "moonbitstack/moonir@0.1.0",
}
