#!/usr/bin/env python3
"""Generate docs/api.html from every package's pkg.generated.mbti and /// comments.

The output is deterministic: package order is fixed, values and types are sorted by
name, there are no timestamps, and line endings are LF. The docs workflow re-runs
this script and fails when docs/api.html changes.
"""

from __future__ import annotations

import html
import pathlib
import re
import sys
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUT = ROOT / "docs" / "api.html"

# alias, directory (relative to src; "" is the root package), module path, blurb
PACKAGES = [
    ("moonsym", "", "moonbitstack/moonsym", "Convenience entry points that forward to the expression, calculus and codegen packages."),
    ("expr", "expr", "moonbitstack/moonsym/expr", "Hash-consed expression DAG, exact rational nodes, evaluation, canonical infix printing and e-graph equivalence."),
    ("poly", "poly", "moonbitstack/moonsym/poly", "Multivariate rational polynomials, multivariate division and Buchberger Gröbner bases."),
    ("cas", "cas", "moonbitstack/moonsym/cas", "Symbolic differentiation, antiderivative rules, Taylor expansion and SMT assumption checks."),
    ("ode", "ode", "moonbitstack/moonsym/ode", "Second-order constant-coefficient linear ODE classification and initial-value evaluation."),
    ("linalg", "linalg", "moonbitstack/moonsym/linalg", "Dense symbolic matrices, determinant expansion and characteristic polynomials."),
    ("codegen", "codegen", "moonbitstack/moonsym/codegen", "CSE programs, sparse Jacobian and Hessian structure, and Int32 lowering to IR, Wasm and ELF64."),
    ("laws", "laws", "moonbitstack/moonsym/laws", "Five proved algebraic invariants with preconditions for the proof checker."),
]

FAVICON = ""


GITHUB_ICON = """<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M12 2.6c-5.3 0-9.6 4.3-9.6 9.6 0 4.3 2.8 7.9 6.6 9.2.5.1.7-.2.7-.5v-1.8c-2.7.6-3.3-1.2-3.3-1.2-.4-1.1-1.1-1.4-1.1-1.4-.9-.6.1-.6.1-.6 1 .1 1.5 1 1.5 1 .9 1.5 2.3 1.1 2.9.8.1-.6.3-1.1.6-1.4-2.2-.2-4.5-1.1-4.5-4.8 0-1.1.4-1.9 1-2.6-.1-.3-.4-1.3.1-2.6 0 0 .8-.3 2.7 1a9.3 9.3 0 0 1 4.9 0c1.9-1.3 2.7-1 2.7-1 .5 1.3.2 2.3.1 2.6.6.7 1 1.5 1 2.6 0 3.7-2.3 4.6-4.5 4.8.4.3.7 1 .7 2v2.9c0 .3.2.6.7.5a9.6 9.6 0 0 0 6.6-9.2c0-5.3-4.3-9.6-9.6-9.6Z" fill="currentColor"/></svg>"""

LIGHT_ICON = """<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M12 3.2c.5 0 .9.3.9.8v1.9a.9.9 0 0 1-1.8 0V4c0-.5.4-.8.9-.8Zm0 15.1c.5 0 .9.3.9.8v1.1a.9.9 0 0 1-1.8 0V19c0-.5.4-.7.9-.7ZM3.4 11.3h1.8a.9.9 0 0 1 0 1.8H3.4a.9.9 0 0 1 0-1.8Zm15.4 0h1.8a.9.9 0 0 1 0 1.8h-1.8a.9.9 0 0 1 0-1.8ZM6.3 5.1l1.3 1.3a.9.9 0 0 1-1.3 1.3L5 6.4a.9.9 0 0 1 1.3-1.3Zm10.1 10.1 1.3 1.3a.9.9 0 0 1-1.3 1.3l-1.3-1.3a.9.9 0 0 1 1.3-1.3Zm1.3-10.1a.9.9 0 0 1 1.3 1.3l-1.3 1.3a.9.9 0 0 1-1.3-1.3l1.3-1.3ZM6.3 15.2a.9.9 0 0 1 1.3 1.3L6.3 17.8a.9.9 0 0 1-1.3-1.3l1.3-1.3ZM12 7.1a4.9 4.9 0 1 1 0 9.8 4.9 4.9 0 0 1 0-9.8Zm0 1.8a3.1 3.1 0 1 0 0 6.2 3.1 3.1 0 0 0 0-6.2Z" fill="currentColor"/></svg>"""


def header(active: str) -> str:
    items = [
        ("index.html", "nav_home", "Home"),
        ("guide.html", "nav_guide", "Guide"),
        ("playground.html", "nav_desk", "Derivation Desk"),
        ("api.html", "nav_api", "API"),
    ]
    tabs = []
    for href, key, label in items:
        cur = ' aria-current="page"' if href == active else ""
        tabs.append(f'      <a class="tab" href="{href}"{cur} data-i18n="{key}">{label}</a>')
    tabs = "\n".join(tabs)
    return f"""<header class="masthead">
  <a class="brand" href="index.html" aria-label="moonsym home">
    <img src="assets/logo.svg" width="48" height="48" alt="">
    <span class="wordmark">moonsym</span>
    <span class="brand-sub" data-i18n="brand_sub">symbolic algebra</span>
  </a>
  <nav class="tabs" aria-label="Primary">
{tabs}
  </nav>
  <div class="tools">
    <details class="toolbox">
      <summary class="chip">{LIGHT_ICON}<span data-i18n="tools_lighting">Lighting</span></summary>
      <div class="tool-panel">
        <label><span data-i18n="theme_label">Paper mode</span>
          <select id="theme-select" aria-label="Paper mode">
            <option value="system" data-i18n="theme_system">Follow system</option>
            <option value="light" data-i18n="theme_paper">Scratch paper (light)</option>
            <option value="dark" data-i18n="theme_slate">Slate (dark)</option>
            <option value="scheduled" data-i18n="theme_scheduled">Scheduled 07:00–19:00</option>
          </select>
        </label>
        <label><span data-i18n="tz_label">IANA time zone</span>
          <input id="tz-input" type="text" list="tz-list" autocomplete="off" spellcheck="false" data-i18n-placeholder="tz_placeholder" placeholder="e.g. Asia/Shanghai">
        </label>
        <datalist id="tz-list">
          <option value="UTC"></option>
          <option value="Asia/Shanghai"></option>
          <option value="Asia/Tokyo"></option>
          <option value="Asia/Singapore"></option>
          <option value="Europe/London"></option>
          <option value="Europe/Berlin"></option>
          <option value="America/New_York"></option>
          <option value="America/Los_Angeles"></option>
          <option value="Australia/Sydney"></option>
        </datalist>
        <p class="note" data-i18n="lighting_note">Two hand-written modes: cream scratch paper and chalk on slate. Scheduled uses paper during your local daytime.</p>
        <p class="note" id="lighting-state"></p>
      </div>
    </details>
    <button class="chip" id="lang-toggle" type="button">ZH</button>
    <a class="chip" href="https://github.com/moonbitstack/moonsym" aria-label="moonsym on GitHub">{GITHUB_ICON}<span data-i18n="nav_github">GitHub</span></a>
  </div>
</header>"""


FOOTER = """<footer class="colophon">
  <span class="foot-note" data-i18n="foot_note_body">Prose and the API reference stay in English; interface labels follow the language switch.</span>
  <div class="foot-links">
    <a href="https://github.com/moonbitstack/moonsym">github.com/moonbitstack/moonsym</a>
    <a href="https://mooncakes.io/docs/moonbitstack/moonsym">mooncakes</a>
    <a href="https://github.com/moonbitstack/moonsym/blob/master/LICENSE">Apache-2.0</a>
  </div>
</footer>"""


def page(title: str, description: str, active: str, main: str, extra_scripts: str = "") -> str:
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<meta name="color-scheme" content="light dark">
<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,{FAVICON}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Caveat:wght@500;600;700&amp;family=EB+Garamond:wght@500;600;700&amp;family=IBM+Plex+Mono:wght@400;500;600&amp;family=Kalam:wght@300;400;700&amp;family=LXGW+WenKai+TC:wght@400;700&amp;family=Ma+Shan+Zheng&amp;family=Zhi+Mang+Xing&amp;display=swap" rel="stylesheet">
<link rel="stylesheet" href="assets/base.css">
<link rel="stylesheet" href="assets/home.css">
<link rel="stylesheet" href="assets/pages.css">
<link rel="stylesheet" href="assets/responsive.css">
</head>
<body>
<a class="skip-link" href="#main" data-i18n="skip_link">Skip to content</a>
<div class="desk">
<div class="sheet">
{header(active)}
<main id="main">
{main}
</main>
{FOOTER}
</div>
</div>
<script type="module" src="assets/site.js"></script>{extra_scripts}
</body>
</html>
"""


ICON_ROOT = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M18 18 C18 14 17.6 10 17.2 6.8"/><path d="M18 18 C14 19.8 10.2 22.4 7.2 25.6"/><path d="M18 18 C22 19.8 25.8 22.4 28.8 25.6"/><circle cx="17.2" cy="6.2" r="2.2"/><circle cx="6.6" cy="26.4" r="2.2"/><circle cx="29.4" cy="26.4" r="2.2"/><circle cx="18" cy="18" r="2.4" fill="currentColor"/></g></svg>'''
ICON_EXPR = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 10.5 C13.5 12 15.8 14.2 17 17.6"/><path d="M27 10.5 C22.8 12.2 20.6 14.4 19.4 17.6"/><path d="M18 20 C17.6 22.4 17.6 24.2 18 26.2"/><circle cx="8" cy="9.8" r="2.5"/><circle cx="28" cy="9.8" r="2.5"/><circle cx="18" cy="18.2" r="2.6"/><circle cx="18" cy="27.2" r="2.5"/><path d="M8 14.3 v4.2 M28 14.3 v3.4"/></g></svg>'''
ICON_POLY = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M6.5 27.5 V8.5 H15 M29.5 27.5 V8.5 H21"/><path d="M6.5 27.5 H29.5"/><path d="M15.2 14.2 l5.6 4.4 M20.8 14.2 l-5.6 4.4 M18 12.4 v8.2"/><path d="M14.8 25 C17.2 22.2 19.6 22 22 25"/></g></svg>'''
ICON_CAS = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M20.5 5.5 C15.8 4.8 17.6 13 18.2 18.2 C18.8 23.4 17.2 31 12 30.4"/><path d="M7 18.2 H30"/><path d="M13 8.2 H22 M25 26.8 H31"/><path d="M27.4 24 l3.6 2.8 -3.6 2.6"/></g></svg>'''
ICON_ODE = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5.5 8 V28.5 H31"/><path d="M7 19 C11 11 15 11 18.2 19 C21.4 27 25.4 27 29.6 16"/><path d="M7 24.2 C12 20.4 16.2 20.8 19.6 24 C23 27.2 26.4 26.8 29.2 23" stroke-dasharray="2.5 3"/></g></svg>'''
ICON_LINALG = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M10 7.5 H6.5 V28.5 H10 M26 7.5 H29.5 V28.5 H26"/><path d="M12.5 13.4 C15 11.6 17.4 12 18.4 14.6 M23.4 13.4 C22 12 20.6 12 19.6 13.4 M12.8 22.8 C14.6 24.8 17 25 18.4 22.2 M19.8 21.8 C21.4 25 23.8 24.8 25 22.4"/></g></svg>'''
ICON_CODEGEN = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="7" y="10.5" width="13" height="15" rx="1.4"/><path d="M10.2 10.5 V7.4 M13.5 10.5 V7.4 M16.8 10.5 V7.4 M10.2 25.5 V28.6 M13.5 25.5 V28.6 M16.8 25.5 V28.6"/><path d="M20 15.5 C23.6 15.2 26 16.4 28.6 18.4 C26.4 20.2 23.8 21 20 20.8"/><circle cx="26.2" cy="18.2" r="1.6"/><path d="M11 18.6 h5 M11 21.6 h3.4"/></g></svg>'''
ICON_LAWS = '''<svg viewBox="0 0 36 36" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6.5 H25 C26.6 6.5 27.5 7.4 27.5 9 V27 C27.5 28.6 26.6 29.5 25 29.5 H10 C8.4 29.5 7.5 28.6 7.5 27 V10"/><path d="M7.5 10 C7.5 8 8.6 6.5 10.4 6.5"/><path d="M12.2 18.4 l3.2 3.4 6.4 -7.4"/><path d="M12.4 26 H22.2"/></g></svg>'''



# ------------------------------------------------------------------ comments


def collect_docs(pkg_dir: pathlib.Path) -> dict[str, str]:
    files: list[pathlib.Path] = []
    if pkg_dir == SRC:
        files = sorted(
            p
            for p in SRC.glob("*.mbt")
            if not p.name.endswith(("_test.mbt", "_wbtest.mbt"))
        )
    else:
        files = sorted(
            p
            for p in pkg_dir.glob("*.mbt")
            if not p.name.endswith(("_test.mbt", "_wbtest.mbt"))
        )
    docs: dict[str, str] = {}
    for path in files:
        buf: list[str] = []
        for raw in path.read_text(encoding="utf-8").splitlines():
            line = raw.rstrip()
            stripped = line.strip()
            if stripped.startswith("///"):
                content = stripped[3:]
                if content.startswith("|"):
                    content = content[1:]
                content = content.strip()
                if content:
                    buf.append(content)
                continue
            if not stripped or stripped.startswith("#"):
                continue
            key = None
            m = re.match(r"pub fn (\w+)::(\w+)", stripped)
            if m:
                key = f"{m.group(1)}::{m.group(2)}"
            else:
                m = re.match(r"pub fn (\w+)", stripped)
                if m:
                    key = m.group(1)
                else:
                    m = re.match(r"pub let (\w+)", stripped)
                    if m:
                        key = m.group(1)
                    else:
                        m = re.match(
                            r"pub(?:\([a-z]+\))?\s+(?:struct|enum|trait|suberror)\s+(\w+)",
                            stripped,
                        )
                        if m:
                            key = m.group(1)
                        else:
                            m = re.match(r"type\s+(\w+)\s*$", stripped)
                            if m:
                                key = m.group(1)
            if key is not None:
                text = "\n".join(buf).strip()
                if text:
                    docs[key] = text
                buf = []
            elif not stripped.startswith("//"):
                buf = []
    return docs


# ------------------------------------------------------------------ mbti


def parse_mbti(path: pathlib.Path):
    raw = path.read_text(encoding="utf-8").splitlines()
    values: list[dict] = []
    types: list[dict] = []
    by_name: dict[str, dict] = {}
    pending_methods: list[dict] = []
    cur: dict | None = None
    i = 0
    while i < len(raw):
        line = raw[i].rstrip()
        s = line.strip()
        i += 1
        if cur is not None:
            if s == "}":
                cur = None
            elif s:
                cur["body"].append(s)
            continue
        if not s or s.startswith("//"):
            continue
        m = re.match(
            r"pub(?:\([a-z]+\))?\s+(struct|enum|trait|suberror)\s+(\w+)\s*\{\s*$",
            s,
        )
        if m:
            kind = m.group(1)
            name = m.group(2)
            header = s[: s.rfind("{")].strip()
            cur = {"kind": kind, "name": name, "header": header, "body": [], "methods": []}
            types.append(cur)
            by_name[name] = cur
            continue
        if s.startswith("pub fn "):
            sig = s
            while sig.count("(") > sig.count(")") and i < len(raw):
                sig += " " + raw[i].strip()
                i += 1
            m = re.match(r"pub fn (\w+)::(\w+)\s*\(", sig)
            if m:
                pending_methods.append({"owner": m.group(1), "name": m.group(2), "sig": sig})
            else:
                m = re.match(r"pub fn (\w+)\s*\(", sig)
                if m:
                    values.append({"kind": "fn", "name": m.group(1), "sig": sig})
            continue
        if s.startswith("pub let "):
            m = re.match(r"pub let (\w+)\s*:", s)
            if m:
                values.append({"kind": "let", "name": m.group(1), "sig": s})
            continue
        m = re.match(r"type\s+(\w+)\s*$", s)
        if m:
            t = {"kind": "type", "name": m.group(1), "header": s, "body": [], "methods": []}
            types.append(t)
            by_name[t["name"]] = t
            continue
        # anything else in the mbti (imports, section markers) is not an API item
    for meth in pending_methods:
        owner = by_name.get(meth["owner"])
        if owner is not None:
            owner["methods"].append({"name": meth["name"], "sig": meth["sig"]})
        else:
            raise SystemExit(f"method {meth['owner']}::{meth['name']} has no owning type in {path}")
    values.sort(key=lambda v: v["name"])
    types.sort(key=lambda t: t["name"])
    for t in types:
        t["methods"].sort(key=lambda m: m["name"])
    return values, types


# ------------------------------------------------------------------ rendering


def slug(key: str) -> str:
    return re.sub(r"[^A-Za-z0-9_-]", "-", key)


def render_inline(text: str) -> str:
    escaped = html.escape(text)
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)


def render_desc(text: str) -> str:
    if not text:
        return ""
    parts = [p.strip() for p in re.split(r"\n\s*\n", text) if p.strip()]
    out = []
    for part in parts:
        joined = " ".join(line.strip() for line in part.splitlines())
        out.append(f"<p>{render_inline(joined)}</p>")
    return "\n".join(out)


def sig_html(sig: str) -> str:
    s = html.escape(sig)
    s = re.sub(
        r"\b(pub(?:\(all\)|\(open\))?\s+(?:fn|struct|enum|trait|suberror)|pub\s+let|type)\b",
        r'<span class="kw">\1</span>',
        s,
    )
    s = re.sub(
        r'(<span class="kw">pub fn</span>\s+)([A-Za-z_][\w:]*)',
        r'\1<span class="fn">\2</span>',
        s,
    )
    s = re.sub(
        r'(<span class="kw">pub\(all\)\s+(?:struct|enum|suberror)</span>\s+)(\w+)',
        r'\1<span class="fn">\2</span>',
        s,
    )
    return s


def render_item(pkg_alias: str, key: str, sig: str, desc: str) -> str:
    anchor = f"{pkg_alias}-{slug(key)}"
    return (
        f'      <article class="api-item" id="{anchor}" data-api-key="{html.escape(pkg_alias + ":" + key)}">\n'
        f'        <div class="api-sig">{sig_html(sig)}</div>\n'
        f'        <div class="api-desc">{render_desc(desc)}</div>\n'
        f"      </article>"
    )


def render_type(pkg_alias: str, t: dict, docs: dict[str, str], keys: list[str]) -> str:
    name = t["name"]
    pkg_key = f"{pkg_alias}:{name}"
    keys.append(pkg_key)
    anchor = f"{pkg_alias}-{slug(name)}"
    body_lines = "\n".join("  " + line for line in t["body"])
    sig_text = t["header"] + ("\n" + body_lines if body_lines else "")
    out = [
        f'      <article class="api-type" id="{anchor}" data-api-key="{html.escape(pkg_key)}">',
        f'        <div class="api-sig">{sig_html(sig_text)}</div>',
        f'        <div class="api-desc">{render_desc(docs.get(name, ""))}</div>',
    ]
    if t["methods"]:
        out.append('        <div class="method-block">')
        out.append("          <h4>Methods</h4>")
        for m in t["methods"]:
            key = f"{name}::{m['name']}"
            keys.append(f"{pkg_alias}:{key}")
            out.append(render_item(pkg_alias, key, m["sig"], docs.get(key, "")))
        out.append("        </div>")
    out.append("      </article>")
    return "\n".join(out)


def build():
    global FAVICON
    svg = (ROOT / "docs" / "assets" / "logo.svg").read_text(encoding="utf-8").strip()
    svg = re.sub(r">\s+<", "><", svg).replace('"', "'")
    FAVICON = urllib.parse.quote(svg, safe="=-._~:/?@!$&()*+,;")
    all_keys: list[str] = []
    pkg_sections: list[str] = []
    rail_items: list[str] = []
    total_keys = 0

    for idx, (alias, rel, module_path, blurb) in enumerate(PACKAGES, start=1):
        pkg_dir = SRC / rel if rel else SRC
        mbti_path = pkg_dir / "pkg.generated.mbti"
        if not mbti_path.exists():
            raise SystemExit(f"missing interface file: {mbti_path}")
        values, types = parse_mbti(mbti_path)
        docs = collect_docs(pkg_dir)
        missing = []
        expected_keys = []
        for v in values:
            expected_keys.append(f"{alias}:{v['name']}")
        for t in types:
            expected_keys.append(f"{alias}:{t['name']}")
            for m in t["methods"]:
                expected_keys.append(f"{alias}:{t['name']}::{m['name']}")
        for key in expected_keys:
            local = key[len(alias) + 1 :]
            if local not in docs:
                missing.append(f"{alias}:{local}")
        if missing:
            raise SystemExit("missing /// documentation for: " + ", ".join(missing))

        section = [
            f'    <section class="api-pkg" id="pkg-{alias}" data-api-pkg="{module_path}">',
            f'      <div class="pkg-head"><span class="pkg-index">{idx:02d}</span><h2>{alias}</h2><code class="pkg-path">{module_path}</code></div>',
            f'      <p class="pkg-desc">{html.escape(blurb)}</p>',
        ]
        keys_here: list[str] = []
        if values:
            section.append('      <span class="api-group-title">Values</span>')
            for v in values:
                keys_here.append(f"{alias}:{v['name']}")
                section.append(render_item(alias, v["name"], v["sig"], docs[v["name"]]))
        if types:
            section.append('      <span class="api-group-title">Types</span>')
            for t in types:
                section.append(render_type(alias, t, docs, keys_here))
        if not values and not types:
            section.append('      <span class="api-empty">No public items.</span>')
        section.append("    </section>")
        pkg_sections.append("\n".join(section))
        all_keys.extend(keys_here)
        if sorted(keys_here) != sorted(expected_keys):
            raise SystemExit(f"rendered keys mismatch in {alias}")
        count = len(keys_here)
        total_keys += count
        rail_items.append(
            f'      <li><a href="#pkg-{alias}"><span>{alias}</span><span class="pk-count">{count}</span></a></li>'
        )
        print(f"package {module_path}: {len(values)} values, {len(types)} types, {count} entries")

    body = f'''<div class="api-layout">
  <aside class="api-rail" aria-label="Packages">
    <span class="rail-title" data-i18n="api_rail_title">Package index</span>
    <ul>
{chr(10).join(rail_items)}
    </ul>
    <p class="rail-sub" data-i18n="api_rail_sub">Grouped by package, sorted by name inside each package.</p>
  </aside>
  <div class="api-body">
    <div class="api-intro">
      <p class="eyebrow"><span class="dash"></span>REFERENCE · ALL PACKAGES</p>
      <h1 style="font-family: var(--font-display); font-weight: 600; font-size: clamp(2.7rem, 6vw, 4.1rem); line-height: 1.02; margin: 2px 0 6px;">API reference</h1>
      <p class="sec-sub">Generated from each package's <code>pkg.generated.mbti</code> and the <code>///</code> comments in its source. Every public value, type and method is listed once.</p>
    </div>
{chr(10).join(pkg_sections)}
  </div>
</div>'''

    document = page(
        "API reference — moonsym",
        "Complete API reference for moonsym: all public functions, types and methods of the root, expr, poly, cas, ode, linalg, codegen and laws packages.",
        "api.html",
        body,
    )
    OUT.write_text(document, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT)} with {total_keys} public entries")


if __name__ == "__main__":
    build()
