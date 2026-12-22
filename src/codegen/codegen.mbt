///|
/// One nonzero entry of a sparse matrix together with its symbolic value.
#derive(Eq, Debug)
pub struct SparseEntry {
  row : Int32
  col : Int32
  expr : @expr.ExprId
}

///|
/// Output of common-subexpression elimination.
/// 
/// `temps` lists the unique DAG nodes in dependency order and `outputs` keeps
/// the requested root expressions.
#derive(Eq, Debug)
pub struct CseProgram {
  temps : Array[(@expr.ExprId, @expr.ExprNode)]
  outputs : Array[@expr.ExprId]
}

///|
/// Extracts a common-subexpression program for `roots`.
/// 
/// Every reachable node is emitted once in post-order, so shared
/// subexpressions appear as a single temporary.
pub fn cse(arena : @expr.SymArena, roots : Array[@expr.ExprId]) -> CseProgram {
  let temps : Array[(@expr.ExprId, @expr.ExprNode)] = []
  let seen : Map[@expr.ExprId, Bool] = Map([])
  fn visit(id : @expr.ExprId) {
    if seen.get(id).unwrap_or(false) {
      return
    }
    seen[id] = true
    let node = arena.node(id)
    match node {
      Add(xs) | Mul(xs) =>
        for x in xs {
          visit(x)
        }
      Pow(b, _)
      | Sin(b)
      | Cos(b)
      | Exp(b)
      | Ln(b)
      | Sinh(b)
      | Cosh(b)
      | Tanh(b)
      | Asin(b)
      | Acos(b)
      | Atan(b)
      | Abs(b) => visit(b)
      Piecewise(branches) =>
        for br in branches {
          visit(br.0)
          visit(br.1)
        }
      Rat(_, _) | Sym(_) => ()
    }
    temps.push((id, node))
  }
  for r in roots {
    visit(r)
  }
  { temps, outputs: roots, }
}

///|
/// Builds the sparse Jacobian of `funcs` with respect to `vars`.
/// 
/// Row `r` corresponds to `funcs[r]`, column `c` to `vars[c]`; entries whose
/// partial derivative is zero are omitted.
pub fn sparse_jacobian(
  arena : @expr.SymArena,
  funcs : Array[@expr.ExprId],
  vars : Array[String],
) -> Array[SparseEntry] {
  let entries : Array[SparseEntry] = []
  for r = 0; r < funcs.length(); r = r + 1 {
    for c = 0; c < vars.length(); c = c + 1 {
      let d = @cas.diff(arena, funcs[r], vars[c])
      if !arena.is_zero(d) {
        entries.push({ row: r, col: c, expr: d, })
      }
    }
  }
  entries
}

///|
/// Builds the upper-triangular sparse Hessian of `f` with respect to `vars`.
/// 
/// Only entries on or above the diagonal with a nonzero second derivative
/// are returned.
pub fn sparse_hessian(
  arena : @expr.SymArena,
  f : @expr.ExprId,
  vars : Array[String],
) -> Array[SparseEntry] {
  let entries : Array[SparseEntry] = []
  for r = 0; r < vars.length(); r = r + 1 {
    let df = @cas.diff(arena, f, vars[r])
    if arena.is_zero(df) {
      continue
    }
    for c = r; c < vars.length(); c = c + 1 {
      let d2f = @cas.diff(arena, df, vars[c])
      if !arena.is_zero(d2f) {
        entries.push({ row: r, col: c, expr: d2f, })
      }
    }
  }
  entries
}

///|
/// Lowers symbolic `id` to a verified `@ir.Module`, optionally running
/// `@pass.PassPipeline::o2()`.
pub fn lower_i32_to_ir(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  params : Array[String],
  fn_name~ : String = "sym_eval",
  opt~ : Bool = true,
) -> @ir.Module raise @ir.Refused {
  let p_types = params.map(fn(_) { @ir.Type::I32 })
  let f = @ir.Function::new(fn_name, p_types, @ir.Type::I32)
  let entry = 0
  let param_map : Map[String, Int32] = Map([])
  for i = 0; i < params.length(); i = i + 1 {
    param_map[params[i]] = f.param(i)
  }
  fn emit_expr(eid : @expr.ExprId) -> Int32 {
    match arena.node(eid) {
      Rat(n, d) => {
        let v = if d != 0L { (n / d).to_int() } else { 0 }
        f.emit(entry, @ir.Inst::ConstI32(v))
      }
      Sym(s) =>
        match param_map.get(s) {
          Some(pid) => pid
          None => f.emit(entry, @ir.Inst::ConstI32(0))
        }
      Add(xs) => {
        let mut acc = emit_expr(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = emit_expr(xs[i])
          acc = f.emit(entry, @ir.Inst::Add(acc, rhs, @ir.Type::I32))
        }
        acc
      }
      Mul(xs) => {
        let mut acc = emit_expr(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = emit_expr(xs[i])
          acc = f.emit(entry, @ir.Inst::Mul(acc, rhs, @ir.Type::I32))
        }
        acc
      }
      Pow(b, exp) =>
        if exp <= 0 {
          f.emit(entry, @ir.Inst::ConstI32(1))
        } else {
          let bv = emit_expr(b)
          let mut acc = bv
          for _i = 1; _i < exp; _i = _i + 1 {
            acc = f.emit(entry, @ir.Inst::Mul(acc, bv, @ir.Type::I32))
          }
          acc
        }
      _ => f.emit(entry, @ir.Inst::ConstI32(0))
    }
  }
  let res = emit_expr(id)
  ignore(f.emit(entry, @ir.Inst::Ret(Some(res))))
  @ir.verify_function(f)
  let final_f = if opt { @pass.PassPipeline::o2().run(f) } else { f }
  let m = @ir.Module::new("moonsym")
  m.add_function(final_f)
  m
}

///|
/// Lowers `id` to a WebAssembly binary.
/// 
/// Builds the `Int32` IR with optimization enabled and emits Wasm bytes.
pub fn lower_i32_to_wasm(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  params : Array[String],
  fn_name~ : String = "sym_eval",
) -> Bytes raise @ir.Refused {
  let m = lower_i32_to_ir(arena, id, params, fn_name~, opt=true)
  @wasm.emit_wasm(m)
}

///|
/// Evaluates symbolic `id` via `moonir/vm.RegisterVm` over `args`.
pub fn eval_i32_vm(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  params : Array[String],
  args : ArrayView[Int32],
  opt~ : Bool = true,
) -> Int32 raise {
  let m = lower_i32_to_ir(arena, id, params, fn_name="sym_eval", opt~)
  let vm = @vm.RegisterVm::new(m)
  vm.call_i32("sym_eval", args)
}

///|
/// Compiles symbolic `id` to a native `x86_64` `ELF64` object via `moonir/isa` + `moonir/obj`.
pub fn lower_i32_to_elf64(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  params : Array[String],
  fn_name~ : String = "sym_eval",
) -> Bytes raise @ir.Refused {
  let m = lower_i32_to_ir(arena, id, params, fn_name~, opt=true)
  let cm = @isa.compile_module(@isa.X64Backend::new(), m)
  @obj.emit_elf64(cm)
}
