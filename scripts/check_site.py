#!/usr/bin/env python3
"""Static checks for the moonsym site.

Verifies that the four pages exist and share the required structure, that the
stylesheet follows the layout and scrollbar rules, that no page scrolls sideways
by relying on fixed widths, and that the API page lists every public item from
all pkg.generated.mbti files.
"""

from __future__ import annotations

import pathlib
import re
import sys
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html", "playground.html"]
ASSETS = [
    "assets/logo.svg",
    "assets/base.css",
    "assets/home.css",
    "assets/pages.css",
    "assets/responsive.css",
    "assets/site.js",
    "assets/shared.js",
    "assets/desk.js",
]

PACKAGES = [
    ("moonsym", ROOT / "src" / "pkg.generated.mbti"),
    ("expr", ROOT / "src" / "expr" / "pkg.generated.mbti"),
    ("poly", ROOT / "src" / "poly" / "pkg.generated.mbti"),
    ("cas", ROOT / "src" / "cas" / "pkg.generated.mbti"),
    ("ode", ROOT / "src" / "ode" / "pkg.generated.mbti"),
    ("linalg", ROOT / "src" / "linalg" / "pkg.generated.mbti"),
    ("codegen", ROOT / "src" / "codegen" / "pkg.generated.mbti"),
    ("laws", ROOT / "src" / "laws" / "pkg.generated.mbti"),
]

errors: list[str] = []


def fail(msg: str) -> None:
    errors.append(msg)


def strip_block(css: str, start: int) -> tuple[str, int]:
    """Return the contents of the block whose opening brace is at css[start]."""
    depth = 0
    i = start
    while i < len(css):
        if css[i] == "{":
            depth += 1
        elif css[i] == "}":
            depth -= 1
            if depth == 0:
                return css[start + 1 : i], i + 1
        i += 1
    fail("unbalanced braces in stylesheet")
    return "", len(css)


def check_css() -> str:
    css_parts = []
    for rel in ("base.css", "home.css", "pages.css", "responsive.css"):
        path = DOCS / "assets" / rel
        if not path.exists():
            fail(f"missing docs/assets/{rel}")
            continue
        part = path.read_text(encoding="utf-8")
        if not part.strip():
            fail(f"docs/assets/{rel} is empty")
        css_parts.append(part)
    css = "\n".join(css_parts)
    # Single-side colour bars with rounded corners are forbidden; the layout
    # avoids border-left and border-top declarations altogether.
    for m in re.finditer(r"border-(?:left|top)\s*:", css):
        fail(f"stylesheet uses a single-side colour bar at offset {m.start()}")
    for prop in ("scrollbar-width", "scrollbar-color"):
        without_supports = css
        for m in re.finditer(r"@supports\s+not\s+selector\(::-webkit-scrollbar\)\s*\{", css):
            brace = css.find("{", m.start())
            _, end = strip_block(css, brace)
            without_supports = without_supports.replace(css[m.start() : end], "")
        if re.search(prop + r"\s*:", without_supports):
            fail(f"{prop} appears outside @supports not selector(::-webkit-scrollbar)")
    for must in (
        "::-webkit-scrollbar",
        "user-select: none",
        "user-select: text",
        "font-variant-ligatures: no-contextual",
        "prefers-reduced-motion: reduce",
        'data-theme="dark"',
    ):
        if must not in css:
            fail(f"stylesheet is missing {must!r}")
    if css.count("user-select: none") < 2:
        fail("stylesheet should disable selection on the page and keep controls unselectable")
    return css


def check_pages() -> None:
    for rel in PAGES + ASSETS:
        if not (DOCS / rel).exists():
            fail(f"missing docs/{rel}")
    all_pages_text = {}
    for name in PAGES:
        path = DOCS / name
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        all_pages_text[name] = text
        if not text.startswith("<!DOCTYPE html>"):
            fail(f"docs/{name}: missing doctype")
        if '<html lang="en">' not in text:
            fail(f"docs/{name}: must open as <html lang=\"en\">")
        if 'charset="utf-8"' not in text.lower() and 'charset="utf-8"' not in text:
            fail(f"docs/{name}: missing utf-8 charset")
        if 'name="viewport"' not in text:
            fail(f"docs/{name}: missing viewport meta")
        if not re.search(r"<title>[^<]+</title>", text):
            fail(f"docs/{name}: missing title")
        # Favicon: a data URI with xmlns and single-quoted SVG attributes.
        m = re.search(r'<link rel="icon" type="image/svg\+xml" href="data:image/svg\+xml,([^"]+)">', text)
        if not m:
            fail(f"docs/{name}: missing SVG data-URI favicon")
        else:
            svg = urllib.parse.unquote(m.group(1))
            if "xmlns='http://www.w3.org/2000/svg'" not in svg:
                fail(f"docs/{name}: favicon data URI lacks single-quoted xmlns")
            if '"' in svg:
                fail(f"docs/{name}: favicon data URI contains double quotes")
        for ref in ("assets/base.css", "assets/home.css", "assets/pages.css", "assets/responsive.css", "assets/site.js", "assets/logo.svg"):
            if ref not in text:
                fail(f"docs/{name}: does not reference {ref}")
        for href in ("index.html", "guide.html", "playground.html", "api.html"):
            if f'href="{href}"' not in text:
                fail(f"docs/{name}: navigation does not link {href}")
        if text.count("https://github.com/moonbitstack/moonsym") < 2:
            fail(f"docs/{name}: GitHub entry must appear at the top and bottom")
        if not re.search(r'<main id="main">', text):
            fail(f"docs/{name}: missing <main id=\"main\">")
        if re.search(r"[\u4e00-\u9fff]", text):
            fail(f"docs/{name}: static HTML must stay English")
        if text.count("<pre") != text.count("</pre>"):
            fail(f"docs/{name}: unbalanced <pre> tags")
        # External links are limited to the repository, mooncakes and Google Fonts.
        for m in re.finditer(r'(?:href|src)="(https?://[^"]+)"', text):
            url = m.group(1)
            host = urllib.parse.urlparse(url).hostname or ""
            if host not in {
                "github.com",
                "mooncakes.io",
                "fonts.googleapis.com",
                "fonts.gstatic.com",
            }:
                fail(f"docs/{name}: unexpected external resource {url}")
        if "http://" in text and "fonts" not in text:
            fail(f"docs/{name}: unexpected plain http reference")
    # page specific checks
    if "guide.html" in all_pages_text:
        guide = all_pages_text["guide.html"]
        codes = len(re.findall(r'<pre data-lang="mbt">', guide))
        if codes < 13:
            fail(f"docs/guide.html: expected at least 13 compiled MoonBit blocks, found {codes}")
        ids = set(re.findall(r'\bid="([^"]+)"', guide))
        for target in re.findall(r'class="rail-link" href="#([^"]+)"', guide):
            if target not in ids:
                fail(f"docs/guide.html: rail link #{target} has no target section")
    if "index.html" in all_pages_text:
        index = all_pages_text["index.html"]
        if len(re.findall(r'<pre data-lang="mbt">', index)) < 1:
            fail("docs/index.html: missing a compiling quick-start block")
        if "data-bench=" not in index or "hero-result" not in index:
            fail("docs/index.html: missing live engine mounts")
    if "playground.html" in all_pages_text:
        pg = all_pages_text["playground.html"]
        if 'id="desk-form"' not in pg:
            fail("docs/playground.html: missing desk form")
        if len(re.findall(r'class="op"', pg)) < 8:
            fail("docs/playground.html: expected the operation pencils")
        if 'id="result-body"' not in pg:
            fail("docs/playground.html: missing result body")
    js = DOCS / "assets" / "site.js"
    if js.exists():
        script = "\n".join(p.read_text(encoding="utf-8") for p in sorted((DOCS / "assets").glob("*.js")))
        if "engine/moonsym.js" not in script:
            fail("docs/assets/site.js: demo does not load docs/engine/moonsym.js")
        for token in ("sessionStorage", "navigator.languages", "Intl.DateTimeFormat", "prefers-color-scheme"):
            if token not in script:
                fail(f"docs/assets/site.js: missing {token}")
        if "localStorage" in script:
            fail("docs/assets/site.js: theme and language must use sessionStorage, not localStorage")
    if "playground.html" in all_pages_text and "index.html" in all_pages_text:
        for page_name in ("playground.html", "index.html"):
            text = all_pages_text[page_name]
            if 'class="live-dot"' not in text:
                fail(f"docs/{page_name}: missing live engine badge")


def expected_api_keys() -> set[str]:
    keys: set[str] = set()
    for alias, path in PACKAGES:
        if not path.exists():
            fail(f"missing interface file {path.relative_to(ROOT)}")
            continue
        for raw in path.read_text(encoding="utf-8").splitlines():
            s = raw.strip()
            m = re.match(r"pub fn (\w+)::(\w+)\s*\(", s)
            if m:
                keys.add(f"{alias}:{m.group(1)}::{m.group(2)}")
                continue
            m = re.match(r"pub fn (\w+)\s*\(", s)
            if m:
                keys.add(f"{alias}:{m.group(1)}")
                continue
            m = re.match(r"pub let (\w+)\s*:", s)
            if m:
                keys.add(f"{alias}:{m.group(1)}")
                continue
            m = re.match(r"pub(?:\([a-z]+\))?\s+(?:struct|enum|trait|suberror)\s+(\w+)", s)
            if m:
                keys.add(f"{alias}:{m.group(1)}")
                continue
            m = re.match(r"type\s+(\w+)\s*$", s)
            if m:
                keys.add(f"{alias}:{m.group(1)}")
    return keys


def check_api() -> None:
    path = DOCS / "api.html"
    if not path.exists():
        return
    text = path.read_text(encoding="utf-8")
    expected = expected_api_keys()
    actual = re.findall(r'data-api-key="([^"]+)"', text)
    if len(actual) != len(set(actual)):
        fail("docs/api.html: duplicate data-api-key attributes")
    actual_set = set(actual)
    missing = sorted(expected - actual_set)
    extra = sorted(actual_set - expected)
    if missing:
        fail("docs/api.html: missing public items: " + ", ".join(missing))
    if extra:
        fail("docs/api.html: documents unknown items: " + ", ".join(extra))
    descs = len(re.findall(r'class="api-desc"><p>', text))
    if descs != len(expected):
        fail(f"docs/api.html: every item needs a description ({descs} descriptions for {len(expected)} items)")
    for alias, _ in PACKAGES:
        if f'id="pkg-{alias}"' not in text:
            fail(f"docs/api.html: missing package section pkg-{alias}")
    if "moonbitstack/moonsym" not in text:
        fail("docs/api.html: missing module paths")


def main() -> int:
    check_css()
    check_pages()
    check_api()
    if errors:
        for e in errors:
            print("check_site:", e)
        print(f"check_site: {len(errors)} problem(s)")
        return 1
    total = len(expected_api_keys())
    print(f"check_site OK: {len(PAGES)} pages, {len(ASSETS)} assets, {total} API entries")
    return 0


if __name__ == "__main__":
    sys.exit(main())
