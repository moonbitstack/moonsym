///|
#export_name("sym_infix")
pub fn sym_infix(expr : String) -> String {
  let a = @expr.SymArena::new()
  match parse_or_fail(a, expr) {
    Ok(id) => ok_string(a.to_infix(id))
    Err(e) => fail(e)
  }
}

///|
#export_name("sym_diff")
pub fn sym_diff(expr : String, variable : String) -> String {
  let a = @expr.SymArena::new()
  match parse_or_fail(a, expr) {
    Ok(id) => ok_string(a.to_infix(@cas.diff(a, id, variable)))
    Err(e) => fail(e)
  }
}

///|
#export_name("sym_integrate")
pub fn sym_integrate(expr : String, variable : String) -> String {
  let a = @expr.SymArena::new()
  match parse_or_fail(a, expr) {
    Ok(id) =>
      match @cas.integrate(a, id, variable) {
        Some(result) => ok_string(a.to_infix(result))
        None => ok_string("")
      }
    Err(e) => fail(e)
  }
}

///|
#export_name("sym_taylor")
pub fn sym_taylor(
  expr : String,
  variable : String,
  center : Double,
  order : Int32,
) -> String {
  let a = @expr.SymArena::new()
  match parse_or_fail(a, expr) {
    Ok(id) => ok_string(a.to_infix(@cas.taylor(a, id, variable, center, order)))
    Err(e) => fail(e)
  }
}

///|
#export_name("sym_eval")
pub fn sym_eval(expr : String, vars : String, values : String) -> String {
  let a = @expr.SymArena::new()
  match parse_or_fail(a, expr) {
    Err(e) => fail(e)
    Ok(id) => {
      let names = split_list(vars)
      let raw = split_list(values)
      if names.length() != raw.length() {
        return fail("variable and value counts differ")
      }
      let env : Map[String, Double] = Map([])
      for i = 0; i < names.length(); i = i + 1 {
        match parse_double_text(raw[i]) {
          Some(v) => env[names[i]] = v
          None => return fail("invalid number: " + raw[i])
        }
      }
      ok_number(a.eval(id, env))
    }
  }
}

///|
#export_name("sym_equiv")
pub fn sym_equiv(left : String, right : String) -> String {
  let a = @expr.SymArena::new()
  let l = match parse_or_fail(a, left) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  let r = match parse_or_fail(a, right) {
    Ok(id) => id
    Err(e) => return fail(e)
  }
  ok_bool(a.simplify_egraph_equiv(l, r))
}
