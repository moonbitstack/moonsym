/* Shared state, dictionary, engine loader and formatting helpers. */

export const store = {
  get(key) {
    try {
      return sessionStorage.getItem(key);
    } catch (err) {
      return null;
    }
  },
  set(key, value) {
    try {
      sessionStorage.setItem(key, value);
    } catch (err) {
      /* storage disabled: keep the in-memory default */
    }
  },
};

/* ---------- language: first visit follows the browser, manual choice stays in session ---------- */

const I18N = {
  zh: {
    skip_link: "跳到正文",
    nav_home: "主页",
    nav_guide: "指南",
    nav_desk: "演算桌",
    nav_api: "API 参考",
    nav_github: "GitHub",
    tools_lighting: "光线",
    theme_label: "纸面模式",
    theme_system: "跟随系统",
    theme_paper: "草纸（浅色）",
    theme_slate: "石板（深色）",
    theme_scheduled: "定时 07:00–19:00",
    tz_label: "IANA 时区",
    tz_placeholder: "例如 Asia/Shanghai",
    lighting_note: "草纸与石板两套手写稿；定时模式在你的时区白天用草纸、夜里用石板。",
    foot_license: "Apache-2.0 许可",
    foot_source: "moonbitstack/moonsym 源码",
    foot_note_body: "正文与 API 参考以英文撰写，界面标签随语言切换。",
    eyebrow: "草稿纸 001 · 精确符号运算",
    hero_tagline: "一台写满演算的草稿纸。",
    hero_lede: "记号精确、推导透明、落笔可执行。",
    hero_intro: "把表达式存成哈希共享的 DAG，在等式饱和里验证重写，再用同一套内核求导、积分、展开泰勒级数、做 Gröbner 基与雅可比稀疏结构，最后降为整数 IR、Wasm 与 ELF64。",
    hero_cta_desk: "打开演算桌",
    hero_cta_guide: "读指南",
    installing: "安装",
    card_live: "草稿纸上的实时演算",
    card_computed: "同源内核现算",
    card_note: "浏览器里运行的就是本库编译出的 MoonBit。",
    ops_diff_x: "∂/∂x",
    ops_diff_y: "∂/∂y",
    ops_integrate: "∫ dx",
    ops_taylor: "泰勒四阶",
    hero_res_x: "对 x 求导",
    hero_res_y: "对 y 求导",
    hero_res_int: "对 x 积分",
    hero_res_taylor: "在 0 处四阶展开",
    hero_none: "当前规则未找到闭式原函数。",
    hero_engine_missing: "引擎脚本尚未生成：请先构建 docs/engine/moonsym.js。",
    hero_engine_loading: "正在唤醒内核……",
    s1_no: "01",
    s1_title: "桌上摊开的草稿",
    s1_sub: "八个包各管一件事，从表达式 DAG 一直铺到 x86_64 目标文件。",
    s2_no: "02",
    s2_title: "一张完整的演算纸",
    s2_sub: "从原式到结论，每一步都标出用了哪条规则；数值与符号互相印证。",
    s3_no: "03",
    s3_title: "落笔即可执行",
    s3_sub: "同一棵表达式树降为 Int32 IR，经 moonir 的寄存器机与后端得到 Wasm 与 ELF64。",
    s4_no: "04",
    s4_title: "三行起步",
    s4_sub: "依赖只有官方与同族基元；四个后端都能编译运行。",
    s5_no: "05",
    s5_title: "继续演算",
    s5_sub: "指南里的每段代码都真实编译，输出由本库实跑得到。",
    bench_wasm: "Wasm 字节",
    bench_elf: "ELF64 字节",
    bench_vm: "寄存器机求值",
    bench_cse: "CSE 临时量",
    bench_pending: "等待内核",
    work_rule_input: "原式",
    work_rule_diff: "对 x 求导",
    work_rule_eval: "数值回代",
    work_rule_taylor: "四阶泰勒",
    work_note_1_label: "为什么是草纸",
    work_note_1: "每一步推导都能擦掉重写；e-graph 饱和与 Buchberger 基把「等价」变成可以检查的物件。",
    work_note_2_label: "读法",
    work_note_2: "左侧是规则名，右侧是库返回的规范中缀串；先看结论，再顺着规则往回推。",
    pg_kicker: "草稿纸 002 · 交互演算台",
    pg_title: "演算桌",
    pg_lede: "写下表达式并选择运算；所有答案由本页编译的 MoonBit 引擎现算。",
    pg_tools: "选择运算",
    pg_clippings: "例题",
    op_diff: "求导",
    op_integrate: "积分",
    op_taylor: "泰勒展开",
    op_equiv: "等价判定",
    op_eval: "数值求值",
    op_jacobian: "稀疏雅可比",
    op_hessian: "稀疏黑塞",
    op_groebner: "Gröbner 基",
    op_cse: "程序",
    op_det: "符号行列式",
    op_ode: "二阶方程",
    op_codegen: "整数代码生成",
    pg_expr: "表达式",
    pg_expr_hint: "支持 + - * / ^ ( )、sin cos exp ln",
    pg_var: "求导或积分变量",
    pg_center: "展开中心 x0",
    pg_order: "阶数",
    pg_vars: "变量（逗号分隔）",
    pg_values: "数值（逗号分隔）",
    pg_expr_a: "左式 A",
    pg_expr_b: "右式 B",
    pg_funcs: "函数列表（分号分隔）",
    pg_gens: "多项式生成元（分号分隔）",
    pg_matrix: "矩阵（行用分号，列用逗号）",
    pg_lambda: "特征变量（留空则求行列式）",
    pg_ode_note: "二阶常系数方程 a·y″ + b·y′ + c·y = 0，并给出初值 y(0)、y′(0) 在 t 处的解。",
    pg_ode_a: "a",
    pg_ode_b: "b",
    pg_ode_c: "c",
    pg_ode_y0: "y(0)",
    pg_ode_dy0: "y′(0)",
    pg_ode_t: "t",
    pg_run: "计算",
    pg_run_hint: "按回车或稍作停顿即可重新计算。",
    pg_result: "演算结果",
    pg_engine_wait: "正在唤醒内核……",
    pg_engine_missing: "引擎脚本尚未生成：请先构建 docs/engine/moonsym.js。",
    pg_need_input: "请先输入表达式再计算。",
    pg_quiet_start: "选择一种运算，然后输入表达式。",
    pg_error: "错误",
    pg_vm: "寄存器机",
    pg_wasm: "Wasm",
    pg_elf: "ELF64",
    pg_nnz: "非零元",
    pg_grid: "稀疏结构",
    pg_basis: "格勒布纳基",
    pg_program: "CSE 程序",
    pg_roots: "返回",
    pg_integral_none: "现有规则没有找到闭式原函数。",
    pg_equiv_yes: "等价",
    pg_equiv_no: "未证明等价",
    pg_equiv_yes_note: "饱和 e-graph 证明两式相等。",
    pg_equiv_no_note: "在饱和预算内没有找到重写路径。",
    pg_infix: "规范中缀串",
    pg_taylor_note: "以 x0 为中心展开到指定阶。",
    pg_charpoly: "特征多项式",
    pg_det: "行列式",
    g1_title: "安装与第一段表达式",
    g2_title: "精确有理数与规范化",
    g3_title: "E-Graph 等式饱和",
    g4_title: "闭式微分",
    g5_title: "不定积分与定积分",
    g6_title: "泰勒展开",
    g7_title: "多项式与 Gröbner 基",
    g8_title: "SMT 假设判定",
    g9_title: "符号矩阵",
    g10_title: "常系数线性常微分方程",
    g11_title: "稀疏雅可比、黑塞与 CSE",
    g12_title: "降为 IR、Wasm 与 ELF64",
    g13_title: "证明法则",
    rail_title: "实验记录目录",
    api_rail_title: "包索引",
    api_rail_sub: "按包分组，包内按名称排列。",
  },
  en: {
    skip_link: "Skip to content",
    nav_home: "Home",
    nav_guide: "Guide",
    nav_desk: "Derivation Desk",
    nav_api: "API",
    nav_github: "GitHub",
    tools_lighting: "Lighting",
    theme_label: "Paper mode",
    theme_system: "Follow system",
    theme_paper: "Scratch paper (light)",
    theme_slate: "Slate (dark)",
    theme_scheduled: "Scheduled 07:00–19:00",
    tz_label: "IANA time zone",
    tz_placeholder: "e.g. Asia/Shanghai",
    lighting_note: "Two hand-written modes: cream scratch paper and chalk on slate. Scheduled uses paper during your local daytime.",
    foot_license: "Apache-2.0 license",
    foot_source: "moonbitstack/moonsym source",
    foot_note_body: "Prose and the API reference stay in English; interface labels follow the language switch.",
    eyebrow: "WORKING SHEET 001 · EXACT SYMBOLIC ALGEBRA",
    hero_tagline: "A scratchpad that does the algebra.",
    hero_lede: "Exact notations, visible steps, and derivations you can run.",
    hero_intro: "Keep expressions as a hash-consed DAG, check rewrites by saturating an e-graph, then differentiate, integrate, expand Taylor series, build Gröbner bases and sparse Jacobians before lowering the same tree to integer IR, Wasm and ELF64.",
    hero_cta_desk: "Open the derivation desk",
    hero_cta_guide: "Read the guide",
    installing: "install",
    card_live: "live on the scratchpad",
    card_computed: "computed in your browser",
    card_note: "The code running in your browser is this library compiled from MoonBit.",
    ops_diff_x: "∂/∂x",
    ops_diff_y: "∂/∂y",
    ops_integrate: "∫ dx",
    ops_taylor: "Taylor 4",
    hero_res_x: "partial derivative in x",
    hero_res_y: "partial derivative in y",
    hero_res_int: "antiderivative in x",
    hero_res_taylor: "degree-4 expansion at 0",
    hero_none: "No closed form under the current rules.",
    hero_engine_missing: "Engine bundle not built yet: build docs/engine/moonsym.js first.",
    hero_engine_loading: "waking the engine…",
    s1_no: "01",
    s1_title: "What is on the desk",
    s1_sub: "Each package owns one job, from the expression DAG down to an x86_64 object file.",
    s2_no: "02",
    s2_title: "One worked sheet",
    s2_sub: "Every line names the rule it used; symbolic results and numbers confirm each other.",
    s3_no: "03",
    s3_title: "Written to run",
    s3_sub: "The same expression tree lowers to Int32 IR, then to a register VM, Wasm and an ELF64 object through moonir.",
    s4_no: "04",
    s4_title: "Three lines to start",
    s4_sub: "Only core and family primitives are required; all four backends build and run.",
    s5_no: "05",
    s5_title: "Continue the derivation",
    s5_sub: "Every block in the guide compiles, and its output is produced by the library itself.",
    bench_wasm: "Wasm bytes",
    bench_elf: "ELF64 bytes",
    bench_vm: "Register VM value",
    bench_cse: "CSE temporaries",
    bench_pending: "waiting for engine",
    work_rule_input: "given",
    work_rule_diff: "differentiate in x",
    work_rule_eval: "plug in numbers",
    work_rule_taylor: "Taylor, degree 4",
    work_note_1_label: "why scratch paper",
    work_note_1: "Every step can be rubbed out and written again; e-graph saturation and Buchberger bases turn “equivalent” into something you can inspect.",
    work_note_2_label: "how to read it",
    work_note_2: "Rule names sit in the margin; the right column is the canonical infix string returned by the library.",
    pg_kicker: "WORKING SHEET 002 · THE INTERACTIVE DESK",
    pg_title: "The derivation desk",
    pg_lede: "Write an expression and choose an operation. Every answer is computed by the MoonBit engine compiled for this page.",
    pg_tools: "Choose an operation",
    pg_clippings: "Worked examples",
    op_diff: "Differentiate",
    op_integrate: "Integrate",
    op_taylor: "Taylor expansion",
    op_equiv: "Equivalence",
    op_eval: "Evaluate",
    op_jacobian: "Jacobian",
    op_hessian: "Hessian",
    op_groebner: "Gröbner basis",
    op_cse: "Program",
    op_det: "Determinant",
    op_ode: "Second-order",
    op_codegen: "Codegen",
    pg_expr: "Expression",
    pg_expr_hint: "supports + - * / ^ ( ), sin cos exp ln",
    pg_var: "Variable to differentiate or integrate in",
    pg_center: "Expansion centre x0",
    pg_order: "Order",
    pg_vars: "Variables (comma separated)",
    pg_values: "Values (comma separated)",
    pg_expr_a: "Left side A",
    pg_expr_b: "Right side B",
    pg_funcs: "Functions (semicolon separated)",
    pg_gens: "Polynomial generators (semicolon separated)",
    pg_matrix: "Matrix (rows by semicolon, columns by comma)",
    pg_lambda: "Eigenvalue variable (leave empty for determinant)",
    pg_ode_note: "Second-order constant coefficients a·y″ + b·y′ + c·y = 0, with y(0), y′(0) evaluated at t.",
    pg_ode_a: "a",
    pg_ode_b: "b",
    pg_ode_c: "c",
    pg_ode_y0: "y(0)",
    pg_ode_dy0: "y′(0)",
    pg_ode_t: "t",
    pg_run: "Compute",
    pg_run_hint: "Press Enter or pause to recompute.",
    pg_result: "Working result",
    pg_engine_wait: "waking the engine…",
    pg_engine_missing: "Engine bundle not built yet: build docs/engine/moonsym.js first.",
    pg_need_input: "Write an expression before computing.",
    pg_quiet_start: "Choose an operation and enter an expression.",
    pg_error: "Error",
    pg_vm: "Register VM",
    pg_wasm: "Wasm",
    pg_elf: "ELF64",
    pg_nnz: "non-zero entries",
    pg_grid: "sparsity grid",
    pg_basis: "Gröbner basis",
    pg_program: "CSE program",
    pg_roots: "returns",
    pg_integral_none: "No closed-form antiderivative under the current rules.",
    pg_equiv_yes: "Equivalent",
    pg_equiv_no: "Not proven",
    pg_equiv_yes_note: "The saturated e-graph proves both expressions equal.",
    pg_equiv_no_note: "No rewrite path was found inside the saturation budget.",
    pg_infix: "canonical infix",
    pg_taylor_note: "Expanded around x0 to the requested order.",
    pg_charpoly: "Characteristic polynomial",
    pg_det: "Determinant",
    g1_title: "Install and a first expression",
    g2_title: "Exact rationals and normalization",
    g3_title: "E-graph saturation",
    g4_title: "Closed-form differentiation",
    g5_title: "Indefinite and definite integrals",
    g6_title: "Taylor expansion",
    g7_title: "Polynomials and Gröbner bases",
    g8_title: "SMT assumption checks",
    g9_title: "Symbolic matrices",
    g10_title: "Linear constant-coefficient ODEs",
    g11_title: "Sparse Jacobians, Hessians and CSE",
    g12_title: "Lowering to IR, Wasm and ELF64",
    g13_title: "Proof laws",
    rail_title: "Lab notebook index",
    api_rail_title: "Package index",
    api_rail_sub: "Grouped by package, sorted by name inside each package.",
  },
};

function detectLang() {
  const saved = store.get("moonsym.lang");
  if (saved === "zh" || saved === "en") return saved;
  const list = (navigator.languages && navigator.languages.length > 0 ? navigator.languages : [navigator.language || "en"]);
  const primary = String(list[0] || "en").toLowerCase();
  return primary.startsWith("zh") ? "zh" : "en";
}

let lang = detectLang();

export function getLang() {
  return lang;
}

export function setLang(next) {
  if (next === "zh" || next === "en") lang = next;
}

export function t(key) {
  const table = I18N[lang] || I18N.en;
  return key in table ? table[key] : I18N.en[key] || key;
}

/* ---------- live engine ---------- */

let enginePromise = null;
let engineError = null;

export function loadEngine() {
  if (!enginePromise) {
    enginePromise = import(new URL("engine/moonsym.js", document.baseURI).href)
      .then((mod) => mod)
      .catch((err) => {
        engineError = err;
        throw err;
      });
  }
  return enginePromise;
}

export function engineUnavailable() {
  return !enginePromise || !!engineError;
}

export function engineFailed(err) {
  console.warn("moonsym engine unavailable:", err);
  engineError = err;
}

export function envelope(raw) {
  let data;
  try {
    data = JSON.parse(raw);
  } catch (err) {
    throw new Error("the engine returned a malformed answer");
  }
  if (!data.ok) throw new Error(data.error || "the engine rejected the input");
  return data;
}

export function esc(text) {
  return String(text)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export function prettyNumber(value) {
  if (typeof value !== "number") return String(value);
  if (Number.isInteger(value)) return String(value);
  const rounded = Number(value.toPrecision(12));
  return String(rounded);
}

export { I18N, detectLang };
