///|
/// Open code-generation backend trait accepting an optimized `CseProgram`.
pub(open) trait CodegenTarget {
  fn target_name(Self) -> String
  fn emit_program(Self, CseProgram, Array[String], String) -> String
}

///|
/// Built-in backend emitting standalone MoonBit `.mbt` functions with zero external deps.
#derive(Default, Eq, Debug)
pub(all) struct MbtTarget {}

///|
/// Built-in backend emitting WGSL compute-shader helper functions.
#derive(Default, Eq, Debug)
pub(all) struct WgslTarget {}

///|
fn emit_node_expr(
  node : @expr.ExprNode,
  temp_name : (@expr.ExprId) -> String,
  lang : String,
) -> String {
  let is_wgsl = lang == "wgsl"
  match node {
    Rat(n, d) => if d == 1L { "\{n}.0" } else { "(\{n}.0 / \{d}.0)" }
    Sym(s) => s
    Add(xs) => "(" + xs.map(temp_name).join(" + ") + ")"
    Mul(xs) => "(" + xs.map(temp_name).join(" * ") + ")"
    Pow(b, e) => {
      let bn = temp_name(b)
      if e == 0 {
        "1.0"
      } else if e == 1 {
        bn
      } else if e > 0 && e <= 4 {
        let parts : Array[String] = []
        for _i = 0; _i < e; _i = _i + 1 {
          parts.push(bn)
        }
        "(" + parts.join(" * ") + ")"
      } else if is_wgsl {
        "pow(\{bn}, \{e}.0)"
      } else {
        "@math.pow(\{bn}, \{e}.0)"
      }
    }
    Sin(x) =>
      if is_wgsl {
        "sin(\{temp_name(x)})"
      } else {
        "@math.sin(\{temp_name(x)})"
      }
    Cos(x) =>
      if is_wgsl {
        "cos(\{temp_name(x)})"
      } else {
        "@math.cos(\{temp_name(x)})"
      }
    Exp(x) =>
      if is_wgsl {
        "exp(\{temp_name(x)})"
      } else {
        "@math.exp(\{temp_name(x)})"
      }
    Ln(x) =>
      if is_wgsl {
        "log(\{temp_name(x)})"
      } else {
        "@math.ln(\{temp_name(x)})"
      }
    Sinh(x) =>
      if is_wgsl {
        "sinh(\{temp_name(x)})"
      } else {
        "((@math.exp(\{temp_name(x)}) - @math.exp(-\{temp_name(x)})) * 0.5)"
      }
    Cosh(x) =>
      if is_wgsl {
        "cosh(\{temp_name(x)})"
      } else {
        "((@math.exp(\{temp_name(x)}) + @math.exp(-\{temp_name(x)})) * 0.5)"
      }
    Tanh(x) =>
      if is_wgsl {
        "tanh(\{temp_name(x)})"
      } else {
        "((@math.exp(\{temp_name(x)}) - @math.exp(-\{temp_name(x)})) / (@math.exp(\{temp_name(x)}) + @math.exp(-\{temp_name(x)})))"
      }
    Asin(x) =>
      if is_wgsl {
        "asin(\{temp_name(x)})"
      } else {
        "@math.asin(\{temp_name(x)})"
      }
    Acos(x) =>
      if is_wgsl {
        "acos(\{temp_name(x)})"
      } else {
        "@math.acos(\{temp_name(x)})"
      }
    Atan(x) =>
      if is_wgsl {
        "atan(\{temp_name(x)})"
      } else {
        "@math.atan(\{temp_name(x)})"
      }
    Abs(x) =>
      if is_wgsl {
        "abs(\{temp_name(x)})"
      } else {
        "(\{temp_name(x)}).abs()"
      }
    Piecewise(branches) =>
      if branches.length() == 0 {
        "0.0"
      } else {
        let mut acc = temp_name(branches[branches.length() - 1].0)
        for i = branches.length() - 2; i >= 0; i = i - 1 {
          let v = temp_name(branches[i].0)
          let c = temp_name(branches[i].1)
          acc = if is_wgsl {
            "select(\{acc}, \{v}, \{c} > 0.0)"
          } else {
            "if \{c} > 0.0 { \{v} } else { \{acc} }"
          }
        }
        acc
      }
  }
}

///|
/// Returns the target identifier `"mbt"`.
pub impl CodegenTarget for MbtTarget with fn target_name(_self) {
  "mbt"
}

///|
/// Emits a standalone MoonBit `.mbt` function from `prog`.
pub impl CodegenTarget for MbtTarget with fn emit_program(
  _self,
  prog,
  params,
  fn_name,
) {
  let buf = StringBuilder()
  let sig_params = params.map(fn(p) { "\{p} : Double" }).join(", ")
  let ret_ty = if prog.outputs.length() == 1 {
    "Double"
  } else {
    "Array[Double]"
  }
  buf.write_string("pub fn \{fn_name}(\{sig_params}) -> \{ret_ty} {\n")
  let names : Map[@expr.ExprId, String] = Map([])
  for i = 0; i < prog.temps.length(); i = i + 1 {
    let (id, node) = prog.temps[i]
    let tname = "t\{i}"
    let rhs = emit_node_expr(
      node,
      fn(cid) { names.get(cid).unwrap_or("0.0") },
      "mbt",
    )
    buf.write_string("  let \{tname} : Double = \{rhs}\n")
    names[id] = tname
  }
  if prog.outputs.length() == 1 {
    let out_name = names.get(prog.outputs[0]).unwrap_or("0.0")
    buf.write_string("  \{out_name}\n}\n")
  } else {
    let outs = prog.outputs
      .map(fn(o) { names.get(o).unwrap_or("0.0") })
      .join(", ")
    buf.write_string("  [\{outs}]\n}\n")
  }
  buf.to_string()
}

///|
/// Returns the target identifier `"wgsl"`.
pub impl CodegenTarget for WgslTarget with fn target_name(_self) {
  "wgsl"
}

///|
/// Emits a WGSL shader function from `prog`.
pub impl CodegenTarget for WgslTarget with fn emit_program(
  _self,
  prog,
  params,
  fn_name,
) {
  let buf = StringBuilder()
  let sig_params = params.map(fn(p) { "\{p}: f32" }).join(", ")
  buf.write_string("fn \{fn_name}(\{sig_params}) -> f32 {\n")
  let names : Map[@expr.ExprId, String] = Map([])
  for i = 0; i < prog.temps.length(); i = i + 1 {
    let (id, node) = prog.temps[i]
    let tname = "t\{i}"
    let rhs = emit_node_expr(
      node,
      fn(cid) { names.get(cid).unwrap_or("0.0") },
      "wgsl",
    )
    buf.write_string("  let \{tname}: f32 = \{rhs};\n")
    names[id] = tname
  }
  let out_expr = if prog.outputs.length() > 0 {
    names.get(prog.outputs[0]).unwrap_or("0.0")
  } else {
    "0.0"
  }
  buf.write_string("  return \{out_expr};\n}\n")
  buf.to_string()
}

///|
/// Emits `prog` using any implementation of `CodegenTarget`.
pub fn emit_target(
  prog : CseProgram,
  target : &CodegenTarget,
  params : Array[String],
  fn_name : String,
) -> String {
  target.emit_program(prog, params, fn_name)
}

///|
/// Emits standalone MoonBit `.mbt` source for `prog`.
pub fn emit_mbt(
  prog : CseProgram,
  params : Array[String],
  fn_name~ : String = "sym_eval",
) -> String {
  let target = MbtTarget::{ }
  emit_target(prog, target, params, fn_name)
}

///|
/// Emits WGSL shader source for `prog`.
pub fn emit_wgsl(
  prog : CseProgram,
  params : Array[String],
  fn_name~ : String = "sym_eval",
) -> String {
  let target = WgslTarget::{ }
  emit_target(prog, target, params, fn_name)
}
