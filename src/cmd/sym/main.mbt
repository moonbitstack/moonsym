///|
fn emit_builder(arena : @expr.SymArena, id : @expr.ExprId) -> String {
  match arena.node(id) {
    Rat(n, d) => if d == 1L { "a.int(\{n}L)" } else { "a.rat(\{n}L, \{d}L)" }
    Sym(name) => "a.sym(\"\{name}\")"
    Add(xs) => {
      let mut acc = emit_builder(arena, xs[0])
      for i = 1; i < xs.length(); i = i + 1 {
        acc = "a.add(\{acc}, \{emit_builder(arena, xs[i])})"
      }
      acc
    }
    Mul(xs) => {
      let mut acc = emit_builder(arena, xs[0])
      for i = 1; i < xs.length(); i = i + 1 {
        acc = "a.mul(\{acc}, \{emit_builder(arena, xs[i])})"
      }
      acc
    }
    Pow(b, e) => "a.pow(\{emit_builder(arena, b)}, \{e})"
    Sin(x) => "a.sin(\{emit_builder(arena, x)})"
    Cos(x) => "a.cos(\{emit_builder(arena, x)})"
    Exp(x) => "a.exp(\{emit_builder(arena, x)})"
    Ln(x) => "a.ln(\{emit_builder(arena, x)})"
    Sinh(x) => "a.sinh(\{emit_builder(arena, x)})"
    Cosh(x) => "a.cosh(\{emit_builder(arena, x)})"
    Tanh(x) => "a.tanh(\{emit_builder(arena, x)})"
    Asin(x) => "a.asin(\{emit_builder(arena, x)})"
    Acos(x) => "a.acos(\{emit_builder(arena, x)})"
    Atan(x) => "a.atan(\{emit_builder(arena, x)})"
    Abs(x) => "a.abs(\{emit_builder(arena, x)})"
    Piecewise(branches) => {
      let parts = branches.map(fn(br) {
        "(\{emit_builder(arena, br.0)}, \{emit_builder(arena, br.1)})"
      })
      "a.piecewise([" + parts.join(", ") + "])"
    }
  }
}

///|
fn main {
  let arena = @expr.SymArena::new()
  let expr = arena.parse("sin(x)^2 + cos(x)^2") catch {
    e => {
      println("parse error: \{e}")
      return
    }
  }
  let code = emit_builder(arena, expr)
  println("let a = @expr.SymArena::new()")
  println("let expr = \{code}")
}
