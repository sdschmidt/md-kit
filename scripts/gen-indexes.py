#!/usr/bin/env python3
"""Write an index.html into every folder of the build output.

Usage:
  gen-indexes.py --build BUILD --filter LUA [--css FILE ...] [--head FILE ...] -- FILE.md ...

Each index lists the pages of its folder (title, subtitle, date) and links to
its subfolders. If a source folder has its own index.md, that file is rendered
above the listing and the index page gets a PDF button (index.pdf is built by
the normal PDF rule). The CSS is inlined, including images it refers to, so
every index page is self-contained like the other pages.
"""
import argparse
import base64
import html
import re
import subprocess
import sys
from pathlib import Path

MIME = {
    ".svg": "image/svg+xml", ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg",
    ".gif": "image/gif", ".otf": "font/otf", ".ttf": "font/ttf", ".woff": "font/woff", ".woff2": "font/woff2",
}


def front_matter(md: Path) -> dict[str, str]:
    """title, subtitle and date from the YAML front matter (simple one-line values only)."""
    text = md.read_text(encoding="utf-8", errors="replace")
    meta: dict[str, str] = {}
    fm = re.match(r"^---\s*\n(.*?)\n(---|\.\.\.)\s*\n", text, re.S)
    if fm:
        for key in ("title", "subtitle", "date"):
            m = re.search(rf"^{key}:\s*(.+)$", fm.group(1), re.M)
            if m:
                meta[key] = m.group(1).strip().strip("'\"")
        text = text[fm.end():]
    if "title" not in meta:
        m = re.search(r"^#\s+(.+)$", text, re.M)
        meta["title"] = m.group(1).strip() if m else md.stem.replace("-", " ").replace("_", " ")
    return meta


def inline_css(css: Path) -> str:
    """CSS text with url(...) references embedded as data URIs (relative to the CSS file)."""
    def repl(m: re.Match) -> str:
        ref = m.group(2)
        path = css.parent / ref
        if ref.startswith(("data:", "http:", "https:", "#")) or not path.is_file():
            return m.group(0)
        data = base64.b64encode(path.read_bytes()).decode("ascii")
        return f"url('data:{MIME.get(path.suffix.lower(), 'application/octet-stream')};base64,{data}')"

    text = re.sub(r"url\((['\"]?)([^'\")]+)\1\)", repl, css.read_text(encoding="utf-8"))
    # The CSS goes into a <style> element, which the browser ends at the first
    # "</style", even inside a CSS comment. "<\/" means the same in CSS.
    return re.sub(r"</(?=style)", r"<\\/", text, flags=re.IGNORECASE)


def render_md(md: Path, lua: Path) -> str:
    """Render an index.md to an HTML fragment."""
    out = subprocess.run(
        ["pandoc", str(md), f"--lua-filter={lua}", "-t", "html"],
        check=True, capture_output=True, text=True,
    )
    return out.stdout


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build", type=Path, required=True)
    ap.add_argument("--filter", type=Path, required=True, help="md-to-html-links.lua")
    ap.add_argument("--css", type=Path, nargs="*", default=[])
    ap.add_argument("--head", type=Path, nargs="*", default=[], help="HTML snippets for <head>")
    ap.add_argument("files", type=Path, nargs="+")
    args = ap.parse_args()

    pages: dict[Path, list[tuple[str, dict[str, str]]]] = {}
    index_md: dict[Path, Path] = {}
    dirs: set[Path] = {Path(".")}
    for f in args.files:
        d = f.parent
        p = d
        while p not in dirs:
            dirs.add(p)
            p = p.parent
        if f.name == "index.md":
            index_md[d] = f
        else:
            pages.setdefault(d, []).append((f.with_suffix(".html").name, front_matter(f)))

    style = "\n".join(inline_css(c) for c in args.css)
    head_extra = "\n".join(h.read_text(encoding="utf-8") for h in args.head)

    for d in sorted(dirs):
        name = "Home" if d == Path(".") else d.name
        subdirs = sorted(c for c in dirs if c != d and c.parent == d)
        parts = []
        if d in index_md:
            parts.append(render_md(index_md[d], args.filter))
        else:
            parts.append(f"<h1>{html.escape(name)}</h1>")
        if subdirs:
            parts.append('<h2>Folders</h2>\n<ul class="md-kit-index">')
            parts += [f'<li><a href="{html.escape(s.name)}/index.html">{html.escape(s.name)}/</a></li>'
                      for s in subdirs]
            parts.append("</ul>")
        entries = sorted(pages.get(d, []), key=lambda e: e[0].lower())
        if entries:
            parts.append('<h2>Pages</h2>\n<ul class="md-kit-index">')
            for href, meta in entries:
                extra = " · ".join(html.escape(meta[k]) for k in ("subtitle", "date") if meta.get(k))
                meta_html = f'<span class="meta">{extra}</span>' if extra else ""
                parts.append(f'<li><a href="{html.escape(href)}">{html.escape(meta["title"])}</a>{meta_html}</li>')
            parts.append("</ul>")

        attrs = ' data-root="true"' if d == Path(".") else ""
        if d not in index_md:
            attrs += ' data-no-pdf="true"'  # no index.md, so no index.pdf
        doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(name)}</title>
<style>
{style}
</style>
{head_extra}
</head>
<body{attrs}>
{chr(10).join(parts)}
</body>
</html>
"""
        out = args.build / d / "index.html"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(doc, encoding="utf-8")
    print(f"wrote {len(dirs)} index pages")
    return 0


if __name__ == "__main__":
    sys.exit(main())
