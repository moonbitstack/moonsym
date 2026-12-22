///|
/// Bytecode opcode for the allocation-free double-precision `FloatTape`.
#derive(Eq, Debug)
pub(all) enum FloatOp {
  LoadConst(val~ : Double)
  LoadParam(idx~ : Int32)
  Add(a~ : Int32, b~ : Int32)
  Mul(a~ : Int32, b~ : Int32)
  Pow(a~ : Int32, exp~ : Int32)
  Sin(a~ : Int32)
  Cos(a~ : Int32)
  Exp(a~ : Int32)
  Ln(a~ : Int32)
  Sinh(a~ : Int32)
  Cosh(a~ : Int32)
  Tanh(a~ : Int32)
  Asin(a~ : Int32)
  Acos(a~ : Int32)
  Atan(a~ : Int32)
  Abs(a~ : Int32)
  Select(val~ : Int32, cond~ : Int32, fallback~ : Int32)
}

///|
/// Pre-allocated register scratchpad eliminating heap allocations during `FloatTape::eval_into`.
pub struct FloatWorkspace {
  regs : Array[Double]
}

///|
/// Allocate a `FloatWorkspace` sized for `tape`.
pub fn FloatWorkspace::for_tape(tape : FloatTape) -> FloatWorkspace {
  { regs: Array::make(tape.ops.length(), 0.0), }
}

///|
/// Flat double-precision bytecode tape compiled from a `SymArena` DAG.
pub struct FloatTape {
  ops : Array[FloatOp]
  outputs : Array[Int32]
  num_params : Int32
}

///|
/// Compile one or more symbolic expressions into a flat `FloatTape` over `params`.
pub fn compile_float_tape(
  arena : @expr.SymArena,
  roots : Array[@expr.ExprId],
  params : Array[String],
) -> FloatTape {
  let ops : Array[FloatOp] = []
  let reg_of : Map[@expr.ExprId, Int32] = Map([])
  let param_idx : Map[String, Int32] = Map([])
  for i = 0; i < params.length(); i = i + 1 {
    param_idx[params[i]] = i
  }
  fn emit_op(op : FloatOp) -> Int32 {
    let idx = ops.length()
    ops.push(op)
    idx
  }
  fn compile_node(id : @expr.ExprId) -> Int32 {
    if reg_of.get(id) is Some(r) {
      return r
    }
    let reg = match arena.node(id) {
      Rat(n, d) => emit_op(LoadConst(val=n.to_double() / d.to_double()))
      Sym(name) =>
        match param_idx.get(name) {
          Some(p) => emit_op(LoadParam(idx=p))
          None => emit_op(LoadConst(val=0.0))
        }
      Add(xs) => {
        let mut acc = compile_node(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = compile_node(xs[i])
          acc = emit_op(Add(a=acc, b=rhs))
        }
        acc
      }
      Mul(xs) => {
        let mut acc = compile_node(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = compile_node(xs[i])
          acc = emit_op(Mul(a=acc, b=rhs))
        }
        acc
      }
      Pow(b, e) => emit_op(Pow(a=compile_node(b), exp=e))
      Sin(x) => emit_op(Sin(a=compile_node(x)))
      Cos(x) => emit_op(Cos(a=compile_node(x)))
      Exp(x) => emit_op(Exp(a=compile_node(x)))
      Ln(x) => emit_op(Ln(a=compile_node(x)))
      Sinh(x) => emit_op(Sinh(a=compile_node(x)))
      Cosh(x) => emit_op(Cosh(a=compile_node(x)))
      Tanh(x) => emit_op(Tanh(a=compile_node(x)))
      Asin(x) => emit_op(Asin(a=compile_node(x)))
      Acos(x) => emit_op(Acos(a=compile_node(x)))
      Atan(x) => emit_op(Atan(a=compile_node(x)))
      Abs(x) => emit_op(Abs(a=compile_node(x)))
      Piecewise(branches) =>
        if branches.length() == 0 {
          emit_op(LoadConst(val=0.0))
        } else {
          let mut acc = compile_node(branches[branches.length() - 1].0)
          for i = branches.length() - 2; i >= 0; i = i - 1 {
            let v = compile_node(branches[i].0)
            let c = compile_node(branches[i].1)
            acc = emit_op(Select(val=v, cond=c, fallback=acc))
          }
          acc
        }
    }
    reg_of[id] = reg
    reg
  }
  let outputs = roots.map(compile_node)
  { ops, outputs, num_params: params.length(), }
}

///|
/// Execute the tape into caller-owned `out` using pre-allocated `ws` (zero heap allocations).
pub fn FloatTape::eval_into(
  self : FloatTape,
  args : ArrayView[Double],
  ws : FloatWorkspace,
  out : Array[Double],
) -> Unit {
  let regs = ws.regs
  for i = 0; i < self.ops.length(); i = i + 1 {
    regs[i] = match self.ops[i] {
      LoadConst(val~) => val
      LoadParam(idx~) => if idx < args.length() { args[idx] } else { 0.0 }
      Add(a~, b~) => regs[a] + regs[b]
      Mul(a~, b~) => regs[a] * regs[b]
      Pow(a~, exp~) => @math.pow(regs[a], exp.to_double())
      Sin(a~) => @math.sin(regs[a])
      Cos(a~) => @math.cos(regs[a])
      Exp(a~) => @math.exp(regs[a])
      Ln(a~) => @math.ln(regs[a])
      Sinh(a~) => {
        let v = regs[a]
        (@math.exp(v) - @math.exp(-v)) * 0.5
      }
      Cosh(a~) => {
        let v = regs[a]
        (@math.exp(v) + @math.exp(-v)) * 0.5
      }
      Tanh(a~) => {
        let v = regs[a]
        let ep = @math.exp(v)
        let en = @math.exp(-v)
        (ep - en) / (ep + en)
      }
      Asin(a~) => @math.asin(regs[a])
      Acos(a~) => @math.acos(regs[a])
      Atan(a~) => @math.atan(regs[a])
      Abs(a~) => regs[a].abs()
      Select(val~, cond~, fallback~) =>
        if regs[cond] > 0.0 {
          regs[val]
        } else {
          regs[fallback]
        }
    }
  }
  for i = 0; i < self.outputs.length() && i < out.length(); i = i + 1 {
    out[i] = regs[self.outputs[i]]
  }
}

///|
/// Convenience evaluation returning a freshly allocated output array.
pub fn FloatTape::eval(
  self : FloatTape,
  args : ArrayView[Double],
) -> Array[Double] {
  let ws = FloatWorkspace::for_tape(self)
  let out = Array::make(self.outputs.length(), 0.0)
  self.eval_into(args, ws, out)
  out
}

///|
/// Compile and evaluate the symbolic gradient vector of scalar `expr` at `args`.
pub fn eval_grad(
  arena : @expr.SymArena,
  expr : @expr.ExprId,
  params : Array[String],
  args : ArrayView[Double],
) -> Array[Double] {
  let grads = params.map(fn(p) { @cas.diff(arena, expr, p) })
  compile_float_tape(arena, grads, params).eval(args)
}

///|
/// Compile and evaluate the nonzero numerical values of `sparse_jacobian` at `args`.
pub fn eval_sparse_jacobian(
  arena : @expr.SymArena,
  entries : Array[SparseEntry],
  params : Array[String],
  args : ArrayView[Double],
) -> Array[Double] {
  let exprs = entries.map(fn(e) { e.expr })
  compile_float_tape(arena, exprs, params).eval(args)
}

///|
/// Evaluate the Hessian-vector product `H(f)(args) * vec` symbolically via directional derivatives.
pub fn eval_hvp(
  arena : @expr.SymArena,
  f : @expr.ExprId,
  params : Array[String],
  args : ArrayView[Double],
  vec : ArrayView[Double],
) -> Array[Double] {
  let grads = params.map(fn(p) { @cas.diff(arena, f, p) })
  let mut dir_deriv = arena.int(0L)
  for i = 0; i < params.length() && i < vec.length(); i = i + 1 {
    let w = (vec[i] * 1000000.0).round().to_int64()
    if w != 0L {
      dir_deriv = arena.add(
        dir_deriv,
        arena.mul(arena.rat(w, 1000000L), grads[i]),
      )
    }
  }
  eval_grad(arena, dir_deriv, params, args)
}

///|
/// Lower a double-precision symbolic expression into a verified `@ir.Module` using `F64` SSA instructions.
pub fn lower_f64_to_ir(
  arena : @expr.SymArena,
  id : @expr.ExprId,
  params : Array[String],
  fn_name~ : String = "sym_eval_f64",
) -> @ir.Module raise @ir.Refused {
  let p_types = params.map(fn(_) { @ir.Type::F64 })
  let f = @ir.Function::new(fn_name, p_types, @ir.Type::F64)
  let entry = 0
  let param_map : Map[String, Int32] = Map([])
  for i = 0; i < params.length(); i = i + 1 {
    param_map[params[i]] = f.param(i)
  }
  fn emit_expr(eid : @expr.ExprId) -> Int32 {
    match arena.node(eid) {
      Rat(n, d) =>
        f.emit(entry, @ir.Inst::ConstF64(n.to_double() / d.to_double()))
      Sym(s) =>
        match param_map.get(s) {
          Some(pid) => pid
          None => f.emit(entry, @ir.Inst::ConstF64(0.0))
        }
      Add(xs) => {
        let mut acc = emit_expr(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = emit_expr(xs[i])
          acc = f.emit(entry, @ir.Inst::Add(acc, rhs, @ir.Type::F64))
        }
        acc
      }
      Mul(xs) => {
        let mut acc = emit_expr(xs[0])
        for i = 1; i < xs.length(); i = i + 1 {
          let rhs = emit_expr(xs[i])
          acc = f.emit(entry, @ir.Inst::Mul(acc, rhs, @ir.Type::F64))
        }
        acc
      }
      Pow(b, exp) =>
        if exp == 0 {
          f.emit(entry, @ir.Inst::ConstF64(1.0))
        } else if exp > 0 {
          let bv = emit_expr(b)
          let mut acc = bv
          for _i = 1; _i < exp; _i = _i + 1 {
            acc = f.emit(entry, @ir.Inst::Mul(acc, bv, @ir.Type::F64))
          }
          acc
        } else {
          let bv = emit_expr(b)
          let mut denom = bv
          for _i = 1; _i < -exp; _i = _i + 1 {
            denom = f.emit(entry, @ir.Inst::Mul(denom, bv, @ir.Type::F64))
          }
          let one = f.emit(entry, @ir.Inst::ConstF64(1.0))
          f.emit(entry, @ir.Inst::Div(one, denom, @ir.Type::F64))
        }
      Sin(x) =>
        f.emit(
          entry,
          @ir.Inst::Call(callee="sin", args=[emit_expr(x)], ty=@ir.Type::F64),
        )
      Cos(x) =>
        f.emit(
          entry,
          @ir.Inst::Call(callee="cos", args=[emit_expr(x)], ty=@ir.Type::F64),
        )
      Exp(x) =>
        f.emit(
          entry,
          @ir.Inst::Call(callee="exp", args=[emit_expr(x)], ty=@ir.Type::F64),
        )
      Ln(x) =>
        f.emit(
          entry,
          @ir.Inst::Call(callee="ln", args=[emit_expr(x)], ty=@ir.Type::F64),
        )
      _ => f.emit(entry, @ir.Inst::ConstF64(0.0))
    }
  }
  let res = emit_expr(id)
  ignore(f.emit(entry, @ir.Inst::Ret(Some(res))))
  @ir.verify_function(f)
  let m = @ir.Module::new("moonsym_f64")
  m.add_function(f)
  m
}
