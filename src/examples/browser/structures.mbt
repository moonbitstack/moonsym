///|
fn sparse_json(
  entries : Array[@codegen.SparseEntry],
  a : @expr.SymArena,
) -> String {
  let parts : Array[String] = []
  for e in entries {
    parts.push(
      "{\"row\":" +
      e.row.to_string() +
      ",\"col\":" +
      e.col.to_string() +
      ",\"expr\":" +
      json_str(a.to_infix(e.expr)) +
      "}",
    )
  }
  "[" + parts.join(",") + "]"
}

///|
fn parse_roots(
  a : @expr.SymArena,
  text : String,
) -> Result[Array[@expr.ExprId], String] {
  let roots : Array[@expr.ExprId] = []
  for item in split_by(text, ';') {
    let t = trim_text(item)
    if t == "" {
      continue
    }
    match parse_or_fail(a, t) {
      Ok(id) => roots.push(id)
      Err(e) => return Err(e)
    }
  }
  if roots.length() == 0 {
    Err("enter at least one expression")
  } else {
    Ok(roots)
  }
}

///|
#export_name("sym_jacobian")
pub fn sym_jacobian(funcs : String, vars : String) -> String {
  let a = @expr.SymArena::new()
  let roots = match parse_roots(a, funcs) {
    Ok(r) => r
    Err(e) => return fail(e)
  }
  let names = split_list(vars)
  if names.length() == 0 {
    return fail("enter at least one variable")
  }
  let entries = @codegen.sparse_jacobian(a, roots, names)
  "{\"ok\":true,\"rows\":" +
  roots.length().to_string() +
  ",\"cols\":" +
  names.length().to_string() +
  ",\"entries\":" +
  sparse_json(entries, a) +
  "}"
}

///|
#export_name("sym_hessian")
pub fn sym_hessian(expr : String, vars : String) -> String {
  let a = @expr.SymArena::new()
  let id = match parse_or_fail(a, expr) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  let names = split_list(vars)
  if names.length() == 0 {
    return fail("enter at least one variable")
  }
  let entries = @codegen.sparse_hessian(a, id, names)
  "{\"ok\":true,\"rows\":" +
  names.length().to_string() +
  ",\"cols\":" +
  names.length().to_string() +
  ",\"entries\":" +
  sparse_json(entries, a) +
  "}"
}

///|
fn expr_to_poly(
  a : @expr.SymArena,
  id : @expr.ExprId,
) -> Result[@poly.Poly, String] {
  match a.node(id) {
    Rat(n, d) =>
      if d == 1L {
        Ok(@poly.Poly::const_int(n))
      } else if n % d == 0L {
        Ok(@poly.Poly::const_int(n / d))
      } else {
        Err("Gröbner basis demo expects integer coefficients")
      }
    Sym(s) => Ok(@poly.Poly::var_sym(s))
    Add(xs) => {
      let mut acc = @poly.Poly::zero()
      for x in xs {
        match expr_to_poly(a, x) {
          Ok(p) => acc = acc.add(p)
          Err(e) => return Err(e)
        }
      }
      Ok(acc)
    }
    Mul(xs) => {
      let mut acc = @poly.Poly::const_int(1L)
      for x in xs {
        match expr_to_poly(a, x) {
          Ok(p) => acc = acc.mul(p)
          Err(e) => return Err(e)
        }
      }
      Ok(acc)
    }
    Pow(base, exp) =>
      if exp < 0 {
        Err("negative exponent is not a polynomial")
      } else {
        match expr_to_poly(a, base) {
          Ok(p) => {
            let mut acc = @poly.Poly::const_int(1L)
            for _i = 0; _i < exp; _i = _i + 1 {
              acc = acc.mul(p)
            }
            Ok(acc)
          }
          Err(e) => Err(e)
        }
      }
    Sin(_)
    | Cos(_)
    | Exp(_)
    | Ln(_)
    | Sinh(_)
    | Cosh(_)
    | Tanh(_)
    | Asin(_)
    | Acos(_)
    | Atan(_)
    | Abs(_)
    | Piecewise(_) =>
      Err("not a polynomial; use +, -, *, ^ with integer constants")
  }
}

///|
fn poly_to_string(p : @poly.Poly, vars : Array[String]) -> String {
  let buf = StringBuilder()
  let mut first = true
  for t in p.terms {
    let neg = t.num < 0L
    if first {
      if neg {
        buf.write_char('-')
      }
      first = false
    } else if neg {
      buf.write_string(" - ")
    } else {
      buf.write_string(" + ")
    }
    let abs_num = if neg { -t.num } else { t.num }
    let has_vars = !t.powers.is_empty()
    if !(abs_num == 1L && t.den == 1L && has_vars) {
      buf.write_string(abs_num.to_string())
      if t.den != 1L {
        buf.write_char('/')
        buf.write_string(t.den.to_string())
      }
      if has_vars {
        buf.write_char('*')
      }
    }
    let parts : Array[String] = []
    for v in vars {
      let e = t.powers.get(v).unwrap_or(0)
      if e > 0 {
        parts.push(if e == 1 { v } else { v + "^" + e.to_string() })
      }
    }
    let extras : Array[String] = []
    for key, e in t.powers {
      if e > 0 && !vars.contains(key) {
        extras.push(key)
      }
    }
    extras.sort_by(fn(a, b) { a.compare(b) })
    for key in extras {
      let e = t.powers.get(key).unwrap_or(0)
      parts.push(if e == 1 { key } else { key + "^" + e.to_string() })
    }
    buf.write_string(parts.join("*"))
  }
  if first {
    buf.write_string("0")
  }
  buf.to_string()
}

///|
#export_name("sym_groebner")
pub fn sym_groebner(gens : String, vars : String) -> String {
  let a = @expr.SymArena::new()
  let names = split_list(vars)
  if names.length() == 0 {
    return fail("enter at least one variable")
  }
  let polys : Array[@poly.Poly] = []
  for item in split_by(gens, ';') {
    let t = trim_text(item)
    if t == "" {
      continue
    }
    match parse_or_fail(a, t) {
      Ok(id) =>
        match expr_to_poly(a, id) {
          Ok(p) => polys.push(p)
          Err(e) => return fail(e)
        }
      Err(e) => return fail(e)
    }
  }
  if polys.length() == 0 {
    return fail("enter at least one polynomial")
  }
  let basis = @poly.groebner_buchberger(polys, names)
  let parts : Array[String] = []
  for p in basis {
    parts.push(json_str(poly_to_string(p, names)))
  }
  "{\"ok\":true,\"basis\":[" + parts.join(",") + "]}"
}
