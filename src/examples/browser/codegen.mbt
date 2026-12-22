///|
fn node_reference(
  index : Map[@expr.ExprId, Int32],
  id : @expr.ExprId,
) -> String {
  match index.get(id) {
    Some(i) => "t" + i.to_string()
    None => "?"
  }
}

///|
fn format_node_rhs(
  node : @expr.ExprNode,
  index : Map[@expr.ExprId, Int32],
) -> String {
  match node {
    Rat(n, d) =>
      if d == 1L {
        n.to_string()
      } else {
        n.to_string() + "/" + d.to_string()
      }
    Sym(s) => s
    Add(xs) => {
      let parts = xs.map(fn(id) { node_reference(index, id) })
      parts.join(" + ")
    }
    Mul(xs) => {
      let parts = xs.map(fn(id) { node_reference(index, id) })
      parts.join(" * ")
    }
    Pow(b, e) => node_reference(index, b) + " ^ " + e.to_string()
    Sin(b) => "sin(" + node_reference(index, b) + ")"
    Cos(b) => "cos(" + node_reference(index, b) + ")"
    Exp(b) => "exp(" + node_reference(index, b) + ")"
    Ln(b) => "ln(" + node_reference(index, b) + ")"
    Sinh(b) => "sinh(" + node_reference(index, b) + ")"
    Cosh(b) => "cosh(" + node_reference(index, b) + ")"
    Tanh(b) => "tanh(" + node_reference(index, b) + ")"
    Asin(b) => "asin(" + node_reference(index, b) + ")"
    Acos(b) => "acos(" + node_reference(index, b) + ")"
    Atan(b) => "atan(" + node_reference(index, b) + ")"
    Abs(b) => "abs(" + node_reference(index, b) + ")"
    Piecewise(branches) => {
      let parts = branches.map(fn(br) {
        node_reference(index, br.0) + " if " + node_reference(index, br.1)
      })
      "piecewise(" + parts.join(", ") + ")"
    }
  }
}

///|
#export_name("sym_cse")
pub fn sym_cse(funcs : String) -> String {
  let a = @expr.SymArena::new()
  let roots = match parse_roots(a, funcs) {
    Ok(r) => r
    Err(e) => return fail(e)
  }
  let program = @codegen.cse(a, roots)
  let index : Map[@expr.ExprId, Int32] = Map([])
  for i, pair in program.temps {
    index[pair.0] = i
  }
  let lines : Array[String] = []
  for i, pair in program.temps {
    lines.push("t" + i.to_string() + " = " + format_node_rhs(pair.1, index))
  }
  let root_names : Array[String] = []
  for root in program.outputs {
    root_names.push(node_reference(index, root))
  }
  let line_json = lines.map(fn(line) { json_str(line) }).join(",")
  let root_json = root_names.map(fn(name) { json_str(name) }).join(",")
  "{\"ok\":true,\"temps\":" +
  program.temps.length().to_string() +
  ",\"lines\":[" +
  line_json +
  "],\"roots\":[" +
  root_json +
  "]}"
}

///|
#export_name("sym_det")
pub fn sym_det(matrix : String, lambda_var : String) -> String {
  let a = @expr.SymArena::new()
  let rows_raw = split_by(matrix, ';')
  let rows : Array[Array[@expr.ExprId]] = []
  for row_text in rows_raw {
    let t = trim_text(row_text)
    if t == "" {
      continue
    }
    let cells : Array[@expr.ExprId] = []
    for cell in split_by(t, ',') {
      match parse_or_fail(a, trim_text(cell)) {
        Ok(id) => cells.push(id)
        Err(e) => return fail(e)
      }
    }
    if cells.length() > 0 {
      rows.push(cells)
    }
  }
  if rows.length() == 0 {
    return fail("enter a matrix such as: x+1, y; 2, x-1")
  }
  let n = rows.length()
  for row in rows {
    if row.length() != n {
      return fail("matrix must be square")
    }
  }
  let data : Array[@expr.ExprId] = []
  for row in rows {
    for cell in row {
      data.push(cell)
    }
  }
  let m = @linalg.SymMat::new(n, n, data)
  if lambda_var == "" {
    ok_string(a.to_infix(@linalg.det(a, m)))
  } else {
    ok_string(a.to_infix(@linalg.char_poly(a, m, lambda_var)))
  }
}

///|
fn fmt_number(value : Double) -> String {
  let rounded = (value * 1000000.0).round() / 1000000.0
  rounded.to_string()
}

///|
#export_name("sym_ode")
pub fn sym_ode(
  a_coef : Double,
  b_coef : Double,
  c_coef : Double,
  y0 : Double,
  dy0 : Double,
  t : Double,
) -> String {
  let sol = @ode.solve_second_order_const(a_coef, b_coef, c_coef)
  let value = @ode.eval_second_order_ivp(sol, y0, dy0, t)
  let (kind, detail) = match sol {
    RealDistinct(r1~, r2~) =>
      (
        "real-distinct",
        "real roots " + fmt_number(r1) + " and " + fmt_number(r2),
      )
    RealRepeated(r~) => ("real-repeated", "repeated root " + fmt_number(r))
    ComplexConjugate(alpha~, beta~) =>
      (
        "complex-conjugate",
        "alpha = " + fmt_number(alpha) + ", beta = " + fmt_number(beta),
      )
    FirstOrder(p~, q~, ..) =>
      ("first-order", "p = " + fmt_number(p) + ", q = " + fmt_number(q))
  }
  "{\"ok\":true,\"kind\":" +
  json_str(kind) +
  ",\"detail\":" +
  json_str(detail) +
  ",\"value\":" +
  value.to_string() +
  "}"
}

///|
#export_name("sym_vm_eval")
pub fn sym_vm_eval(expr : String, vars : String, values : String) -> String {
  let a = @expr.SymArena::new()
  let id = match parse_or_fail(a, expr) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  let names = split_list(vars)
  let raw = split_list(values)
  if names.length() != raw.length() {
    return fail("variable and value counts differ")
  }
  let args : Array[Int32] = []
  for item in raw {
    match parse_int_text(item) {
      Some(v) => args.push(v)
      None => return fail("integer inputs only: " + item)
    }
  }
  let result = @codegen.eval_i32_vm(a, id, names, args[:], opt=true) catch {
    _ => return fail("integer lowering failed for this expression")
  }
  ok_number(result.to_double())
}

///|
#export_name("sym_wasm_bytes")
pub fn sym_wasm_bytes(expr : String, vars : String) -> String {
  let a = @expr.SymArena::new()
  let id = match parse_or_fail(a, expr) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  let names = split_list(vars)
  let bytes = @codegen.lower_i32_to_wasm(a, id, names) catch {
    _ => return fail("Wasm lowering failed for this expression")
  }
  "{\"ok\":true,\"bytes\":" +
  bytes.length().to_string() +
  ",\"magic\":" +
  json_str(
    hex_byte(bytes[0]) +
    " " +
    hex_byte(bytes[1]) +
    " " +
    hex_byte(bytes[2]) +
    " " +
    hex_byte(bytes[3]),
  ) +
  "}"
}

///|
#export_name("sym_elf_bytes")
pub fn sym_elf_bytes(expr : String, vars : String) -> String {
  let a = @expr.SymArena::new()
  let id = match parse_or_fail(a, expr) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  let names = split_list(vars)
  let bytes = @codegen.lower_i32_to_elf64(a, id, names) catch {
    _ => return fail("ELF lowering failed for this expression")
  }
  "{\"ok\":true,\"bytes\":" +
  bytes.length().to_string() +
  ",\"magic\":" +
  json_str(
    hex_byte(bytes[0]) +
    " " +
    hex_byte(bytes[1]) +
    " " +
    hex_byte(bytes[2]) +
    " " +
    hex_byte(bytes[3]),
  ) +
  "}"
}

///|
#export_name("sym_assumption")
pub fn sym_assumption(script : String) -> String {
  ok_bool(@cas.check_assumption_sat(script))
}
