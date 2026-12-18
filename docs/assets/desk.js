/* The derivation desk: interactive playground backed by the compiled engine. */

import { t, getLang, loadEngine, engineUnavailable, envelope, esc, prettyNumber } from "./shared.js";

/* ---------- playground: the derivation desk ---------- */

export function initPlayground() {
  const desk = document.getElementById("desk-form");
  if (!desk) return;
  const $ = (sel) => document.querySelector(sel);
  const val = (id) => {
    const el = document.getElementById(id);
    return el ? el.value.trim() : "";
  };
  const opButtons = Array.from(document.querySelectorAll(".op"));
  const panes = Array.from(document.querySelectorAll(".op-pane"));
  const resultBody = $("#result-body");
  const resultTitle = $("#result-title");
  const resultKicker = $("#result-kicker");

  const opMeta = {
    diff: { title: "Differentiate", keys: ["diff"], panes: ["pane-expr", "pane-var"] },
    integrate: { title: "Integrate", keys: ["integrate"], panes: ["pane-expr", "pane-var"] },
    taylor: { title: "Taylor expansion", keys: ["taylor"], panes: ["pane-expr", "pane-var", "pane-taylor"] },
    equiv: { title: "E-graph equivalence", keys: ["equiv"], panes: ["pane-equiv"] },
    eval: { title: "Evaluate", keys: ["eval"], panes: ["pane-expr", "pane-eval"] },
    jacobian: { title: "Sparse Jacobian", keys: ["jacobian"], panes: ["pane-funcs", "pane-vars"] },
    hessian: { title: "Sparse Hessian", keys: ["hessian"], panes: ["pane-expr", "pane-vars"] },
    groebner: { title: "Gröbner basis", keys: ["groebner"], panes: ["pane-groebner"] },
    cse: { title: "Common subexpressions", keys: ["cse"], panes: ["pane-cse"] },
    det: { title: "Symbolic determinant", keys: ["det"], panes: ["pane-det"] },
    ode: { title: "Second-order ODE", keys: ["ode"], panes: ["pane-ode"] },
    codegen: { title: "Integer codegen", keys: ["codegen"], panes: ["pane-expr", "pane-eval"] },
  };

  const opTitles = {
    diff: { en: "Differentiate", zh: "求导" },
    integrate: { en: "Integrate", zh: "积分" },
    taylor: { en: "Taylor expansion", zh: "泰勒展开" },
    equiv: { en: "E-graph equivalence", zh: "E-Graph 等价判定" },
    eval: { en: "Evaluate", zh: "数值求值" },
    jacobian: { en: "Sparse Jacobian", zh: "稀疏雅可比" },
    hessian: { en: "Sparse Hessian", zh: "稀疏黑塞" },
    groebner: { en: "Gröbner basis", zh: "Gröbner 基" },
    cse: { en: "Common subexpressions", zh: "公共子表达式消除" },
    det: { en: "Symbolic determinant", zh: "符号行列式" },
    ode: { en: "Second-order ODE", zh: "二阶常系数 ODE" },
    codegen: { en: "Integer codegen", zh: "整数代码生成" },
  };

  let state = { op: "diff" };
  let timer = null;
  let token = 0;

  function readInputs(op) {
    const base = { expr: val("in-expr") };
    switch (op) {
      case "diff":
      case "integrate":
        return { ...base, variable: val("in-var") || "x" };
      case "taylor":
        return {
          ...base,
          variable: val("in-var") || "x",
          center: parseFloat(val("in-center") || "0"),
          order: parseInt(val("in-order") || "4", 10),
        };
      case "equiv":
        return { left: val("in-expr-a"), right: val("in-expr-b") };
      case "eval":
        return { ...base, vars: val("in-eval-vars"), values: val("in-eval-values") };
      case "jacobian":
        return { funcs: val("in-funcs"), vars: val("in-vars") };
      case "hessian":
        return { ...base, vars: val("in-vars") };
      case "groebner":
        return { gens: val("in-gens"), vars: val("in-groebner-vars") };
      case "cse":
        return { funcs: val("in-cse-funcs") };
      case "det":
        return { matrix: val("in-matrix"), lambda: val("in-lambda") };
      case "ode":
        return {
          a: parseFloat(val("in-ode-a")),
          b: parseFloat(val("in-ode-b")),
          c: parseFloat(val("in-ode-c")),
          y0: parseFloat(val("in-ode-y0")),
          dy0: parseFloat(val("in-ode-dy0")),
          t: parseFloat(val("in-ode-t")),
        };
      case "codegen":
        return { ...base, vars: val("in-eval-vars"), values: val("in-eval-values") };
      default:
        return base;
    }
  }

  function matrixHtml(data, vars) {
    const names = vars.split(",").map((s) => s.trim()).filter(Boolean);
    const rows = data.rows;
    const cols = data.cols;
    const map = new Map();
    let nnz = 0;
    for (const e of data.entries) {
      map.set(`${e.row}:${e.col}`, e.expr);
      nnz += 1;
    }
    let html = `<p class="quiet">${esc(t("pg_grid"))} · ${rows} × ${cols} · ${esc(t("pg_nnz"))}: ${nnz}</p>`;
    html += `<div class="matrix-wrap"><table class="matrix-grid"><thead><tr><th></th>`;
    for (let c = 0; c < cols; c += 1) {
      html += `<th>${esc(names[c] || `x${c + 1}`)}</th>`;
    }
    html += `</tr></thead><tbody>`;
    for (let r = 0; r < rows; r += 1) {
      html += `<tr><th>${esc(names[r] || `f${r + 1}`)}</th>`;
      for (let c = 0; c < cols; c += 1) {
        const key = `${r}:${c}`;
        if (map.has(key)) {
          html += `<td>${esc(map.get(key))}</td>`;
        } else {
          html += `<td class="zero">0</td>`;
        }
      }
      html += `</tr>`;
    }
    html += `</tbody></table></div>`;
    return html;
  }

  const runners = {
    async diff(M, v) {
      if (!v.expr) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_diff(v.expr, v.variable));
      return `<span class="math-line"><span class="lhs">∂f/∂${esc(v.variable)}</span></span><span class="big-answer">${esc(data.value)}</span>`;
    },
    async integrate(M, v) {
      if (!v.expr) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_integrate(v.expr, v.variable));
      if (!data.value) return `<span class="quiet">${esc(t("pg_integral_none"))}</span>`;
      return `<span class="math-line"><span class="lhs">∫ f d${esc(v.variable)}</span></span><span class="big-answer">${esc(data.value)}</span>`;
    },
    async taylor(M, v) {
      if (!v.expr) throw new Error(t("pg_need_input"));
      if (!Number.isFinite(v.center) || !Number.isInteger(v.order) || v.order < 0) {
        throw new Error("order must be a non-negative integer and centre a number");
      }
      const data = envelope(await M.sym_taylor(v.expr, v.variable, v.center, v.order));
      return `<span class="math-line"><span class="lhs">T<sub>${v.order}</sub></span> ${esc(t("pg_taylor_note"))}</span><span class="big-answer">${esc(data.value)}</span>`;
    },
    async equiv(M, v) {
      if (!v.left || !v.right) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_equiv(v.left, v.right));
      let leftInfix = v.left;
      let rightInfix = v.right;
      try {
        leftInfix = envelope(await M.sym_infix(v.left)).value;
        rightInfix = envelope(await M.sym_infix(v.right)).value;
      } catch (err) {
        /* keep the typed text if normalized form is unavailable */
      }
      if (data.value) {
        return `<span class="verdict">${esc(t("pg_equiv_yes"))}</span><p class="quiet">${esc(t("pg_equiv_yes_note"))}</p><span class="math-line"><span class="lhs">A</span>${esc(leftInfix)}</span><span class="math-line"><span class="lhs">B</span>${esc(rightInfix)}</span>`;
      }
      return `<span class="verdict no">${esc(t("pg_equiv_no"))}</span><p class="quiet">${esc(t("pg_equiv_no_note"))}</p><span class="math-line"><span class="lhs">A</span>${esc(leftInfix)}</span><span class="math-line"><span class="lhs">B</span>${esc(rightInfix)}</span>`;
    },
    async eval(M, v) {
      if (!v.expr) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_eval(v.expr, v.vars, v.values));
      return `<span class="math-line"><span class="lhs">f(${esc(v.vars)})</span>at (${esc(v.values)})</span><span class="big-answer">${esc(prettyNumber(data.value))}</span>`;
    },
    async jacobian(M, v) {
      if (!v.funcs || !v.vars) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_jacobian(v.funcs, v.vars));
      return matrixHtml(data, v.vars);
    },
    async hessian(M, v) {
      if (!v.expr || !v.vars) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_hessian(v.expr, v.vars));
      return matrixHtml(data, v.vars);
    },
    async groebner(M, v) {
      if (!v.gens || !v.vars) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_groebner(v.gens, v.vars));
      let html = `<p class="quiet">${esc(t("pg_basis"))} · ${data.basis.length}</p><ol class="list-lines plain">`;
      for (let i = 0; i < data.basis.length; i += 1) {
        html += `<li><span class="idx">${i + 1}.</span><span>${esc(data.basis[i])}</span></li>`;
      }
      html += `</ol>`;
      return html;
    },
    async cse(M, v) {
      if (!v.funcs) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_cse(v.funcs));
      let html = `<p class="quiet">${esc(t("pg_program"))} · ${data.temps} temporaries</p><ol class="list-lines">`;
      for (const line of data.lines) {
        html += `<li><span>${esc(line)}</span></li>`;
      }
      html += `</ol><p class="quiet">${esc(t("pg_roots"))}: ${esc(data.roots.join(", "))}</p>`;
      return html;
    },
    async det(M, v) {
      if (!v.matrix) throw new Error(t("pg_need_input"));
      const data = envelope(await M.sym_det(v.matrix, v.lambda));
      const label = v.lambda ? t("pg_charpoly") : t("pg_det");
      return `<span class="math-line"><span class="lhs">${esc(label)}</span></span><span class="big-answer">${esc(data.value)}</span>`;
    },
    async ode(M, v) {
      if ([v.a, v.b, v.c, v.y0, v.dy0, v.t].some((x) => !Number.isFinite(x))) {
        throw new Error("all ODE coefficients must be numbers");
      }
      const data = envelope(await M.sym_ode(v.a, v.b, v.c, v.y0, v.dy0, v.t));
      return `<span class="math-line"><span class="lhs">${esc(data.kind)}</span>${esc(data.detail)}</span><span class="big-answer">y(${esc(v.t)}) ≈ ${esc(prettyNumber(data.value))}</span>`;
    },
    async codegen(M, v) {
      if (!v.expr) throw new Error(t("pg_need_input"));
      const vm = envelope(await M.sym_vm_eval(v.expr, v.vars, v.values));
      const wasm = envelope(await M.sym_wasm_bytes(v.expr, v.vars));
      const elf = envelope(await M.sym_elf_bytes(v.expr, v.vars));
      let html = `<span class="math-line"><span class="lhs">${esc(v.expr)}</span>at (${esc(v.values)})</span>`;
      html += `<span class="big-answer">${esc(prettyNumber(vm.value))}</span>`;
      html += `<div class="bench-inline">`;
      html += `<div class="stat"><b>${esc(prettyNumber(vm.value))}</b><span>${esc(t("pg_vm"))}</span><code>opt=true</code></div>`;
      html += `<div class="stat"><b>${wasm.bytes} B</b><span>${esc(t("pg_wasm"))}</span><code>${esc(wasm.magic)}</code></div>`;
      html += `<div class="stat"><b>${elf.bytes} B</b><span>${esc(t("pg_elf"))}</span><code>${esc(elf.magic)}</code></div>`;
      html += `</div>`;
      return html;
    },
  };

  function showOp(op) {
    state.op = op;
    opButtons.forEach((b) => b.setAttribute("aria-pressed", b.dataset.op === op ? "true" : "false"));
    const meta = opMeta[op];
    panes.forEach((pane) => {
      pane.hidden = !meta.panes.includes(pane.id);
    });
    if (resultTitle) resultTitle.textContent = opTitles[op][getLang()] || opTitles[op].en;
    if (resultKicker) resultKicker.textContent = t("pg_result");
  }

  async function run() {
    const op = state.op;
    const my = ++token;
    if (resultKicker) resultKicker.textContent = t("pg_result");
    if (resultBody) {
      resultBody.innerHTML = `<p class="quiet">${esc(t("pg_engine_wait"))}</p>`;
    }
    try {
      const M = await loadEngine();
      const html = await runners[op](M, readInputs(op));
      if (my !== token) return;
      if (resultBody) resultBody.innerHTML = html;
    } catch (err) {
      if (my !== token) return;
      if (err && err.message && /Failed to fetch|dynamically imported|import/i.test(String(err.message))) {
        engineFailed(err);
      }
      const missing = engineUnavailable();
      if (resultBody) {
        if (missing) {
          resultBody.innerHTML = `<p class="quiet">${esc(t("pg_engine_missing"))}</p>`;
        } else {
          resultBody.innerHTML = `<span class="error-stamp">${esc(t("pg_error"))}</span><span class="error-detail">${esc(err.message || String(err))}</span>`;
        }
      }
    }
  }

  function schedule(delay = 260) {
    window.clearTimeout(timer);
    timer = window.setTimeout(run, delay);
  }

  opButtons.forEach((btn) => {
    btn.addEventListener("click", () => {
      showOp(btn.dataset.op);
      run();
    });
  });

  desk.addEventListener("submit", (e) => {
    e.preventDefault();
    window.clearTimeout(timer);
    run();
  });

  desk.addEventListener("input", (e) => {
    if (e.target && (e.target.tagName === "INPUT" || e.target.tagName === "TEXTAREA")) schedule();
  });

  desk.querySelectorAll("input, textarea").forEach((el) => {
    el.addEventListener("keydown", (e) => {
      if (e.key === "Enter" && el.tagName === "INPUT") {
        e.preventDefault();
        window.clearTimeout(timer);
        run();
      }
    });
  });

  const samples = {
    "diff-power": { op: "diff", set: { "in-expr": "x^3*sin(y)+exp(2*x)", "in-var": "x" } },
    "diff-chain": { op: "diff", set: { "in-expr": "ln(cos(exp(x)))", "in-var": "x" } },
    "integral": { op: "integrate", set: { "in-expr": "3*x^2+cos(x)", "in-var": "x" } },
    "taylor": { op: "taylor", set: { "in-expr": "exp(x)", "in-var": "x", "in-center": "0", "in-order": "4" } },
    "equiv-yes": { op: "equiv", set: { "in-expr-a": "x + y*0", "in-expr-b": "x" } },
    "equiv-no": { op: "equiv", set: { "in-expr-a": "sin(x)^2 + cos(x)^2", "in-expr-b": "1" } },
    "jacobian": { op: "jacobian", set: { "in-funcs": "x^2*y; sin(x)+y; exp(x*y)", "in-vars": "x,y" } },
    "hessian": { op: "hessian", set: { "in-expr": "x^2*y + y^3", "in-vars": "x,y" } },
    "groebner": { op: "groebner", set: { "in-gens": "x*y - 1; x - y", "in-groebner-vars": "x,y" } },
    "cse": { op: "cse", set: { "in-cse-funcs": "x^2*y + sin(x); x^2*y - cos(y)" } },
    "det": { op: "det", set: { "in-matrix": "x+1, y; 2, x-1", "in-lambda": "" } },
    "charpoly": { op: "det", set: { "in-matrix": "1, 2; 3, 4", "in-lambda": "L" } },
    "ode": { op: "ode", set: { "in-ode-a": "1", "in-ode-b": "2", "in-ode-c": "5", "in-ode-y0": "1", "in-ode-dy0": "0", "in-ode-t": "1" } },
    "codegen": { op: "codegen", set: { "in-expr": "x^2 + 2*y", "in-eval-vars": "x,y", "in-eval-values": "3,4" } },
    "eval": { op: "eval", set: { "in-expr": "x^3*sin(y)+exp(2*x)", "in-eval-vars": "x,y", "in-eval-values": "1,0.5" } },
  };

  document.querySelectorAll(".clip").forEach((btn) => {
    btn.addEventListener("click", () => {
      const sample = samples[btn.dataset.sample];
      if (!sample) return;
      showOp(sample.op);
      Object.entries(sample.set).forEach(([id, value]) => {
        const el = document.getElementById(id);
        if (el) el.value = value;
      });
      run();
    });
  });

  window.__rerunPlayground = (shouldRun = true) => {
    if (resultTitle) resultTitle.textContent = opTitles[state.op][getLang()] || opTitles[state.op].en;
    if (resultKicker) resultKicker.textContent = t("pg_result");
    if (shouldRun) run();
  };

  showOp("diff");
  if (resultBody) {
    resultBody.innerHTML = `<p class="quiet">${esc(t("pg_quiet_start"))}</p>`;
  }
  run();
}
