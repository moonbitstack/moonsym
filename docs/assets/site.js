/* Site entry: language, lighting, paper guards, home widgets, guide rail and boot. */

import { store, I18N, t, getLang, setLang, loadEngine, engineFailed, envelope, esc, prettyNumber } from "./shared.js";
import { initPlayground } from "./desk.js";

const root = document.documentElement;

/* ---------- language DOM application ---------- */

function applyLang() {
  const current = getLang();
  root.lang = current === "zh" ? "zh-CN" : "en";
  document.querySelectorAll("[data-i18n]").forEach((el) => {
    const key = el.getAttribute("data-i18n");
    const value = (I18N[current] && I18N[current][key]) || (I18N.en[key]);
    if (value != null) el.textContent = value;
  });
  document.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
    const key = el.getAttribute("data-i18n-placeholder");
    const value = (I18N[current] && I18N[current][key]) || (I18N.en[key]);
    if (value != null) el.setAttribute("placeholder", value);
  });
  const btn = document.getElementById("lang-toggle");
  if (btn) {
    btn.textContent = current === "zh" ? "EN" : "中文";
    btn.setAttribute("aria-label", current === "zh" ? "Switch interface to English" : "切换界面为中文");
  }
}

function initLang() {
  applyLang();
  const btn = document.getElementById("lang-toggle");
  if (btn) {
    btn.addEventListener("click", () => {
      const next = getLang() === "zh" ? "en" : "zh";
      setLang(next);
      store.set("moonsym.lang", next);
      applyLang();
      refreshDynamicLabels();
    });
  }
}


/* ---------- lighting: system / paper / slate / scheduled 07:00-19:00 ---------- */

const THEME_KEY = "moonsym.theme";
const TZ_KEY = "moonsym.tz";

let zone = store.get(TZ_KEY) || (Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC");

function hourInZone(tz) {
  try {
    const parts = new Intl.DateTimeFormat("en-US", {
      timeZone: tz,
      hour: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date());
    const hourPart = parts.find((p) => p.type === "hour");
    if (hourPart) return parseInt(hourPart.value, 10) % 24;
  } catch (err) {
    /* fall back to local time */
  }
  return new Date().getHours();
}

function isDaytime(tz) {
  const h = hourInZone(tz);
  return h >= 7 && h < 19;
}

function currentMode() {
  const mode = store.get(THEME_KEY);
  return mode === "light" || mode === "dark" || mode === "scheduled" || mode === "system" ? mode : "system";
}

function applyTheme() {
  const mode = currentMode();
  let dark;
  if (mode === "light") dark = false;
  else if (mode === "dark") dark = true;
  else if (mode === "scheduled") dark = !isDaytime(zone);
  else dark = window.matchMedia("(prefers-color-scheme: dark)").matches;
  root.dataset.theme = dark ? "dark" : "light";
  root.dataset.themeMode = mode;
  const sel = document.getElementById("theme-select");
  if (sel) sel.value = mode;
  const tzInput = document.getElementById("tz-input");
  if (tzInput && document.activeElement !== tzInput) tzInput.value = zone;
  const state = document.getElementById("lighting-state");
  if (state) {
    const hour = hourInZone(zone);
    const period = hour >= 7 && hour < 19 ? "day" : "night";
    state.textContent = mode === "scheduled"
      ? (getLang() === "zh" ? `定时 · ${zone} 现在是 ${String(hour).padStart(2, "0")}:00，用${period === "day" ? "草纸" : "石板"}` : `Scheduled · ${zone} is at ${String(hour).padStart(2, "0")}:00 (${period === "day" ? "paper by day" : "slate by night"})`)
      : (getLang() === "zh" ? `现在用${dark ? "石板" : "草纸"}` : `Current sheet: ${dark ? "slate" : "paper"}`);
  }
}

function initTheme() {
  applyTheme();
  const sel = document.getElementById("theme-select");
  if (sel) {
    sel.addEventListener("change", () => {
      store.set(THEME_KEY, sel.value);
      applyTheme();
    });
  }
  const tzInput = document.getElementById("tz-input");
  if (tzInput) {
    tzInput.value = zone;
    const commit = () => {
      const next = (tzInput.value || "").trim();
      if (!next) return;
      try {
        new Intl.DateTimeFormat("en-US", { timeZone: next }).format(new Date());
        zone = next;
        store.set(TZ_KEY, zone);
        applyTheme();
      } catch (err) {
        tzInput.setAttribute("aria-invalid", "true");
        return;
      }
      tzInput.removeAttribute("aria-invalid");
    };
    tzInput.addEventListener("change", commit);
    tzInput.addEventListener("keydown", (e) => {
      if (e.key === "Enter") {
        e.preventDefault();
        commit();
      }
    });
  }
  const media = window.matchMedia("(prefers-color-scheme: dark)");
  if (media && media.addEventListener) media.addEventListener("change", applyTheme);
  window.setInterval(applyTheme, 30000);
}


/* ---------- selection, dragging and details behaviour ---------- */

function initPaperGuards() {
  document.addEventListener("keydown", (e) => {
    if (!(e.ctrlKey || e.metaKey) || e.altKey) return;
    if (e.key !== "a" && e.key !== "A") return;
    const target = e.target;
    const tag = target && target.tagName ? target.tagName.toLowerCase() : "";
    if (tag === "input" || tag === "textarea" || (target && target.isContentEditable)) return;
    const sel = window.getSelection();
    const anchor = sel && sel.anchorNode;
    const node = anchor ? (anchor.nodeType === 1 ? anchor : anchor.parentElement) : null;
    const pre = node && node.closest ? node.closest("pre") : null;
    if (pre) {
      e.preventDefault();
      const range = document.createRange();
      range.selectNodeContents(pre);
      sel.removeAllRanges();
      sel.addRange(range);
      return;
    }
    e.preventDefault();
    if (sel) sel.removeAllRanges();
  });
  window.addEventListener("dragstart", (e) => {
    const target = e.target;
    if (target && target.closest && target.closest("input, textarea")) return;
    e.preventDefault();
  });
  document.addEventListener("click", (e) => {
    const box = document.querySelector(".toolbox");
    if (box && box.open && !box.contains(e.target)) box.open = false;
  });
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      const box = document.querySelector(".toolbox");
      if (box && box.open) box.open = false;
    }
  });
}


function refreshDynamicLabels() {
  document.querySelectorAll("[data-hero-status]").forEach((el) => {
    if (el.dataset.engineState === "missing") el.textContent = t("hero_engine_missing");
  });
  document.querySelectorAll("[data-bench]").forEach((el) => {
    if (el.dataset.benchState === "pending") {
      const value = el.querySelector(".bench-value");
      if (value) value.textContent = t("bench_pending");
    }
  });
  if (window.__rerunPlayground) window.__rerunPlayground(false);
  applyTheme();
}


/* ---------- home hero mini derivation ---------- */

const HERO_EXPR = "x^3*sin(y)+exp(2*x)";

function initHero() {
  const result = document.getElementById("hero-result");
  if (!result) return;
  const status = document.getElementById("hero-status");
  const buttons = Array.from(document.querySelectorAll(".mini-op"));
  let active = "dx";

  function describe(op, value) {
    const label = t(
      op === "dx" ? "hero_res_x" : op === "dy" ? "hero_res_y" : op === "integrate" ? "hero_res_int" : "hero_res_taylor",
    );
    if (op === "integrate" && (!value || value.trim() === "")) {
      return `<span class="quiet">${esc(t("hero_none"))}</span>`;
    }
    return `<span class="quiet">${esc(label)}</span>\n<span class="answer">${esc(value)}</span>`;
  }

  async function run(op) {
    active = op;
    buttons.forEach((b) => b.setAttribute("aria-pressed", b.dataset.op === op ? "true" : "false"));
    if (status) {
      status.textContent = t("hero_engine_loading");
      status.dataset.engineState = "loading";
    }
    try {
      const M = await loadEngine();
      const started = performance.now();
      let data;
      if (op === "dx") data = envelope(await M.sym_diff(HERO_EXPR, "x"));
      else if (op === "dy") data = envelope(await M.sym_diff(HERO_EXPR, "y"));
      else if (op === "integrate") data = envelope(await M.sym_integrate(HERO_EXPR, "x"));
      else data = envelope(await M.sym_taylor(HERO_EXPR, "x", 0, 4));
      if (op !== active) return;
      result.innerHTML = describe(op, data.value);
      if (status) {
        const ms = Math.max(1, Math.round(performance.now() - started));
        status.dataset.engineState = "ready";
        status.textContent = getLang() === "zh" ? `同一内核在浏览器里算完 · ${ms} ms` : `computed live in your browser by the same kernel · ${ms} ms`;
      }
    } catch (err) {
      if (op !== active) return;
      engineFailed(err);
      result.innerHTML = `<span class="quiet">${esc(t("hero_engine_missing"))}</span>`;
      if (status) {
        status.dataset.engineState = "missing";
        status.textContent = t("hero_engine_missing");
      }
    }
  }

  buttons.forEach((btn) => btn.addEventListener("click", () => run(btn.dataset.op)));
  run(active);
  window.__heroRun = run;
}


/* ---------- home bench strip ---------- */

function initBench() {
  const nodes = Array.from(document.querySelectorAll("[data-bench]"));
  if (nodes.length === 0) return;
  nodes.forEach((el) => {
    el.dataset.benchState = "pending";
    const value = el.querySelector(".bench-value");
    if (value) value.textContent = t("bench_pending");
  });
  loadEngine()
    .then(async (M) => {
      for (const el of nodes) {
        try {
          let value = "";
          let sub = "";
          if (el.dataset.bench === "wasm") {
            const data = envelope(await M.sym_wasm_bytes(el.dataset.expr, el.dataset.vars));
            value = `${data.bytes} B`;
            sub = `magic ${data.magic}`;
          } else if (el.dataset.bench === "elf") {
            const data = envelope(await M.sym_elf_bytes(el.dataset.expr, el.dataset.vars));
            value = `${data.bytes} B`;
            sub = `magic ${data.magic}`;
          } else if (el.dataset.bench === "vm") {
            const data = envelope(await M.sym_vm_eval(el.dataset.expr, el.dataset.vars, el.dataset.values));
            value = prettyNumber(data.value);
            sub = `${el.dataset.expr} = ${data.value} at (${el.dataset.values})`;
          } else if (el.dataset.bench === "cse") {
            const data = envelope(await M.sym_cse(el.dataset.expr));
            value = String(data.temps);
            sub = `roots ${data.roots.join(", ")}`;
          }
          el.querySelector(".bench-value").textContent = value;
          el.querySelector(".bench-sub").textContent = sub;
          el.dataset.benchState = "ready";
        } catch (err) {
          el.querySelector(".bench-value").textContent = "—";
          el.querySelector(".bench-sub").textContent = err.message || "unavailable";
          el.dataset.benchState = "error";
        }
      }
    })
    .catch((err) => {
      engineFailed(err);
      nodes.forEach((el) => {
        el.dataset.benchState = "missing";
        el.querySelector(".bench-value").textContent = "—";
        el.querySelector(".bench-sub").textContent = t("hero_engine_missing");
      });
    });
}


/* ---------- guide rail highlight ---------- */

function initRail() {
  const links = Array.from(document.querySelectorAll(".rail-link"));
  if (links.length === 0 || !("IntersectionObserver" in window)) return;
  const map = new Map();
  links.forEach((link) => {
    const id = link.getAttribute("href").slice(1);
    const sec = document.getElementById(id);
    if (sec) map.set(sec, link);
  });
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          links.forEach((l) => l.classList.remove("active"));
          const link = map.get(entry.target);
          if (link) link.classList.add("active");
        }
      });
    },
    { rootMargin: "-15% 0px -70% 0px", threshold: 0 },
  );
  map.forEach((_, sec) => observer.observe(sec));
}


/* ---------- boot ---------- */

function boot() {
  initLang();
  initTheme();
  initPaperGuards();
  initHero();
  initBench();
  initPlayground();
  initRail();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot);
} else {
  boot();
}
