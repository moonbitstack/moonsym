///|
fn close_cg(actual : Double, expected : Double, tol~ : Double = 1.0e-9) -> Bool {
  (actual - expected).abs() <= tol
}

///|
test "sparse Jacobian records non-zero entries with coordinates" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let f0 = a.mul(x, y)
  let f1 = a.add(a.pow(x, 2), y)
  let f2 = a.sin(x)
  let jac = @codegen.sparse_jacobian(a, [f0, f1, f2], ["x", "y"])
  assert_eq(jac.length(), 5)
  let coords = jac.map(fn(e) { (e.row, e.col) })
  assert_eq(coords, [(0, 0), (0, 1), (1, 0), (1, 1), (2, 0)])
  let env : Map[String, Double] = Map([("x", 0.5), ("y", 2.0)])
  assert_true(close_cg(a.eval(jac[0].expr, env), 2.0))
  assert_true(close_cg(a.eval(jac[1].expr, env), 0.5))
  assert_true(close_cg(a.eval(jac[2].expr, env), 1.0))
  assert_true(close_cg(a.eval(jac[3].expr, env), 1.0))
  assert_true(close_cg(a.eval(jac[4].expr, env), @math.cos(0.5)))
}

///|
test "sparse Hessian covers the upper triangle only" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let f = a.add(a.mul(a.pow(x, 2), y), a.pow(y, 3))
  let hess = @codegen.sparse_hessian(a, f, ["x", "y"])
  assert_eq(hess.length(), 3)
  let coords = hess.map(fn(e) { (e.row, e.col) })
  assert_eq(coords, [(0, 0), (0, 1), (1, 1)])
  let env : Map[String, Double] = Map([("x", 1.0), ("y", 2.0)])
  assert_true(close_cg(a.eval(hess[0].expr, env), 4.0))
  assert_true(close_cg(a.eval(hess[1].expr, env), 2.0))
  assert_true(close_cg(a.eval(hess[2].expr, env), 12.0))
  // Separable quadratic has a diagonal Hessian.
  let g = a.add(a.pow(x, 2), a.pow(y, 2))
  let diagonal = @codegen.sparse_hessian(a, g, ["x", "y"])
  assert_eq(diagonal.length(), 2)
  assert_eq(diagonal.map(fn(e) { (e.row, e.col) }), [(0, 0), (1, 1)])
  // A linear function has an empty Hessian.
  assert_eq(@codegen.sparse_hessian(a, a.add(x, y), ["x", "y"]).length(), 0)
}

///|
test "CSE emits each shared node once in dependency order" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let shared = a.add(x, y)
  let out0 = a.mul(shared, shared)
  let out1 = a.mul(shared, x)
  let program = @codegen.cse(a, [out0, out1])
  assert_eq(program.outputs.length(), 2)
  // Nodes: x, y, x + y, (x+y)*(x+y), (x+y) + x.
  assert_eq(program.temps.length(), 5)
  let ids = program.temps.map(fn(pair) { pair.0 })
  let unique : Map[@expr.ExprId, Bool] = Map([])
  for id in ids {
    unique[id] = true
  }
  assert_eq(unique.length(), 5)
  // The shared sum is the third temporary and is referenced by both roots.
  assert_eq(program.temps[2].1, @expr.ExprNode::Add([x, y]))
  assert_eq(program.temps[3].1, @expr.ExprNode::Mul([shared, shared]))
  assert_eq(program.temps[4].1, @expr.ExprNode::Mul([shared, x]))
}

///|
test "integer lowering agrees with the symbolic evaluator" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let expr = a.add(
    a.mul(a.add(x, a.int(1L)), a.add(y, a.int(-2L))),
    a.pow(x, 2),
  )
  let cases : Array[(Int32, Int32)] = [(3, 5), (-4, 2), (0, 0), (7, -3)]
  for pair in cases {
    let xv = pair.0
    let yv = pair.1
    let expected = (xv + 1) * (yv - 2) + xv * xv
    assert_eq(
      @codegen.eval_i32_vm(a, expr, ["x", "y"], [xv, yv][:], opt=false),
      expected,
    )
    assert_eq(
      @codegen.eval_i32_vm(a, expr, ["x", "y"], [xv, yv][:], opt=true),
      expected,
    )
  }
  // Symbols missing from the parameter list lower to zero.
  let uses_z = a.add(x, a.sym("z"))
  assert_eq(@codegen.eval_i32_vm(a, uses_z, ["x"], [9][:]), 9)
  // Rational constants are truncated toward zero.
  let frac = a.add(a.rat(7L, 2L), x)
  assert_eq(@codegen.eval_i32_vm(a, frac, ["x"], [1][:]), 4)
}

///|
test "Wasm and ELF64 emission produce well-formed headers" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let y = a.sym("y")
  let poly = a.add(a.pow(x, 2), a.mul(a.int(2L), y))
  let wasm = @codegen.lower_i32_to_wasm(a, poly, ["x", "y"])
  assert_eq(wasm[0:4], b"\x00asm"[:])
  assert_true(wasm.length() > 8)
  let elf = @codegen.lower_i32_to_elf64(a, poly, ["x", "y"])
  assert_eq(elf[0:4], b"\x7fELF"[:])
  assert_eq(elf[4], b'\x02')
  assert_eq(elf[5], b'\x01')
  assert_true(elf.length() > 64)
  // Lowering with optimization disabled still returns a verified module.
  let _ = @codegen.lower_i32_to_ir(a, poly, ["x", "y"], opt=false)
}

///|
test "horner recurses inside trig nodes and flop_count tracks ops" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  // sin(x^3 + 2*x^2 + 3*x + 4)
  let poly = a.add(
    a.pow(x, 3),
    a.add(a.mul(a.int(2L), a.pow(x, 2)), a.add(a.mul(a.int(3L), x), a.int(4L))),
  )
  let expr = a.sin(poly)
  let h = @codegen.horner(a, expr, ["x"])
  let (_, m_before) = @codegen.flop_count(a, expr)
  let (_, m_after) = @codegen.flop_count(a, h)
  assert_true(m_after < m_before)
  for xv in [-1.5, 0.0, 0.7, 2.1] {
    let env : Map[String, Double] = Map([("x", xv)])
    assert_true(close_cg(a.eval(h, env), a.eval(expr, env)))
  }
}

///|
test "emit_mbt, emit_wgsl and emit_llvm_ir produce valid target code" {
  let a = @expr.SymArena::new()
  let x = a.sym("x")
  let f = a.add(a.mul(x, x), a.sin(x))
  let prog = @codegen.cse(a, [f])
  let mbt = @codegen.emit_mbt(prog, ["x"], fn_name="fn_demo")
  assert_true(mbt.contains("pub fn fn_demo(x : Double) -> Double"))
  assert_true(mbt.contains("@math.sin"))
  let wgsl = @codegen.emit_wgsl(prog, ["x"], fn_name="fn_demo")
  assert_true(wgsl.contains("fn fn_demo(x: f32) -> f32"))
  assert_true(wgsl.contains("sin("))
  let llvm = @codegen.emit_llvm_ir(prog, ["x"], fn_name="fn_demo")
  assert_true(llvm.contains("define double @fn_demo(double %x)"))
  assert_true(llvm.contains("@llvm.sin.f64"))
}
