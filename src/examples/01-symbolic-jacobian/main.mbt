///|
fn main {
  let a = @moonsym.arena()
  let x = a.sym("x")
  let y = a.sym("y")
  let f0 = a.mul(a.pow(x, 2), a.sin(y))
  let f1 = a.add(x, a.exp(y))
  let jac = @moonsym.sparse_jacobian(a, [f0, f1], ["x", "y"])
  let expr_i32 = a.add(a.pow(x, 2), a.mul(a.int(3L), y))
  let wasm = @codegen.lower_i32_to_wasm(a, expr_i32, ["x", "y"]) catch {
    _ => b""
  }
  println(
    "01-symbolic-jacobian OK: nnz=\{jac.length()}, wasm_bytes=\{wasm.length()}",
  )
}
