#!/usr/bin/env python3
"""Build the GitHub Pages website into _site/.

The landing page is hand-written in site/. The guide's text comes from
README.md: every `##` section except those in SKIPPED_SECTIONS becomes a
section of the guide. The bundled dictionary is copied in so visitors can type
on the landing page. CSS and JavaScript are minified, and every asset link gets
a version from the file's contents.

    pip install -r scripts/site_requirements.txt
    python3 scripts/build_site.py && open _site/index.html
"""
from __future__ import annotations

import hashlib
import html
import json
import os
import re
import shutil
import sys
import urllib.request
from pathlib import Path

import markdown
import rcssmin
import rjsmin

ROOT = Path(__file__).resolve().parent.parent
SITE_SRC = ROOT / "site"
OUT = ROOT / "_site"
DICTIONARY = ROOT / "BundleResources" / "system_dict.tsv"

REPO = os.environ.get("GITHUB_REPOSITORY", "dilipgurung/sajilo")
REPO_URL = f"https://github.com/{REPO}"

SKIPPED_SECTIONS = {"Building from source / contributing", "Credits", "License"}
# Sections that the landing page links to.
REQUIRED_SECTIONS = {"Install", "Basic keys", "Typing guide", "Privacy"}


def fail(msg: str) -> None:
    print(f"build_site: {msg}", file=sys.stderr)
    sys.exit(1)


def latest_download() -> tuple[str, str]:
    """(download URL, version label) for the newest release's versioned .pkg.

    A link to the versioned asset saves as Sajilo-X.Y.Z.pkg, so users can see
    what they downloaded. If GitHub can't be reached (offline preview) or the
    release lacks that asset, fall back to the fixed-name latest/download link.
    """
    fallback = (f"{REPO_URL}/releases/latest/download/Sajilo.pkg", "")
    request = urllib.request.Request(
        f"https://api.github.com/repos/{REPO}/releases/latest",
        headers={"Accept": "application/vnd.github+json"},
    )
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            release = json.load(response)
    except (OSError, ValueError) as err:
        print(f"build_site: warning: latest release lookup failed ({err}); "
              "using the unversioned download link", file=sys.stderr)
        return fallback
    tag = release.get("tag_name", "")
    version = tag.removeprefix("v")
    asset = f"Sajilo-{version}.pkg"
    if not version or asset not in {a.get("name") for a in release.get("assets", [])}:
        print(f"build_site: warning: release {tag!r} has no {asset}; "
              "using the unversioned download link", file=sys.stderr)
        return fallback
    return f"{REPO_URL}/releases/download/{tag}/{asset}", f"v{version}"


def github_slug(heading: str) -> str:
    """Anchor id GitHub generates for a heading, so README links keep working."""
    slug = heading.strip().lower()
    slug = re.sub(r"[^\w\- ]", "", slug)
    return slug.replace(" ", "-")


def split_readme(text: str) -> list[tuple[str, str]]:
    """Return [(heading, body), ...]; `##` inside code fences is ignored."""
    sections: list[tuple[str, list[str]]] = []
    in_fence = False
    for line in text.splitlines():
        if line.startswith("```"):
            in_fence = not in_fence
        if not in_fence and line.startswith("## "):
            sections.append((line[3:].strip(), []))
        elif sections:
            sections[-1][1].append(line)
    return [(h, "\n".join(b).strip()) for h, b in sections]


def letter_tiles(table: re.Match[str]) -> str:
    """A one-row table headed by the keys to type, as a grid of letters."""
    cells = {t: re.findall(rf"<{t}[^>]*>(.*?)</{t}>", table[0], re.S) for t in ("th", "td")}
    if len(cells["th"]) != len(cells["td"]):
        return table[0]
    tiles = "".join(
        f'<div><dt>{key}</dt><dd lang="ne">{letter}</dd></div>'
        for key, letter in zip(cells["th"], cells["td"])
    )
    return f'<dl class="letters">{tiles}</dl>'


def render(md: str) -> str:
    out = markdown.markdown(md, extensions=["tables", "fenced_code"])
    # Relative links point into the repo, which only resolves on GitHub.
    out = re.sub(
        r'href="(?!https?:|mailto:|#)([^"]+)"',
        lambda m: f'href="{REPO_URL}/blob/main/{m.group(1)}"',
        out,
    )
    # Links that leave the site open in a new tab; downloads don't.
    out = re.sub(
        r'<a href="(https?:[^"]+)(?<!\.pkg)"',
        r'<a href="\1" target="_blank" rel="noopener"',
        out,
    )
    out = re.sub(
        r"<table>\s*<thead>\s*<tr>\s*<th[^>]*><code>.*?</table>", letter_tiles, out, flags=re.S
    )
    # Wide tables scroll inside their own box instead of the page.
    out = out.replace("<table>", '<div class="table-scroll"><table>')
    return out.replace("</table>", "</table></div>")


def fill(template: str, values: dict[str, str]) -> str:
    page = (SITE_SRC / template).read_text(encoding="utf-8")
    for key, value in values.items():
        token = "{{" + key + "}}"
        if token not in page:
            fail(f"{template} has no {token} placeholder")
        page = page.replace(token, value)
    return page


def minify(path: Path) -> None:
    minifiers = {".css": rcssmin.cssmin, ".js": rjsmin.jsmin}
    if path.suffix in minifiers:
        text = path.read_text(encoding="utf-8")
        path.write_text(minifiers[path.suffix](text), encoding="utf-8")


def versioned(page: str, assets: dict[str, str]) -> str:
    """Add ?v=<hash> to a page's asset links, so browsers and Cloudflare (which
    caches CSS and JavaScript for hours) fetch a file again once it changes.

    The file names stay the same: a page cached from before a deploy would
    otherwise ask for files that the deploy removed.
    """
    def add_version(match: re.Match[str]) -> str:
        before, name = match.groups()
        if name not in assets:
            fail(f"a page uses {name}, which is not in site/")
        return f'{before}{name}?v={assets[name]}"'

    return re.sub(r'(<(?:link|script)\b[^>]*?(?:href|src)="(?:\.\./)?)([^":?]+)"', add_version, page)


def file_hash(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()[:10]


def main() -> None:
    sections = split_readme((ROOT / "README.md").read_text(encoding="utf-8"))
    kept = [(h, b) for h, b in sections if h not in SKIPPED_SECTIONS]
    missing = REQUIRED_SECTIONS - {h for h, _ in kept}
    if missing:
        fail(f"README.md is missing required section(s): {', '.join(sorted(missing))}")

    toc = "\n".join(f'<a href="#{github_slug(h)}">{html.escape(h)}</a>' for h, _ in kept)
    body = "\n".join(
        f'<section class="doc-section" id="{github_slug(h)}" aria-labelledby="{github_slug(h)}-h">\n'
        f'<h2 id="{github_slug(h)}-h">{html.escape(h)}</h2>\n{render(b)}\n</section>'
        for h, b in kept
    )

    download_url, version = latest_download()
    shared = {"repo_url": REPO_URL, "download_url": html.escape(download_url)}

    index = fill("index.template.html", shared | {
        "guide_ids": json.dumps([github_slug(h) for h, _ in kept] + ["guide"]),
        "download_version": f"{html.escape(version)}. " if version else "",
    })
    guide = fill("guide.template.html", shared | {"toc": toc, "sections": body})

    # The README links to the fixed-name latest/download/Sajilo.pkg, which
    # GitHub can't make stale. On the site, point it at the same versioned
    # file as the button so the download names its version.
    if version:
        fixed = f'<a href="{REPO_URL}/releases/latest/download/Sajilo.pkg">Sajilo.pkg</a>'
        latest = f'<a href="{html.escape(download_url)}">{html.escape(download_url.rsplit("/", 1)[1])}</a>'
        if fixed not in guide:
            fail("README.md's download link changed; update the rewrite in build_site.py")
        guide = guide.replace(fixed, latest)

    if OUT.exists():
        shutil.rmtree(OUT)
    shutil.copytree(SITE_SRC, OUT, ignore=shutil.ignore_patterns("*.template.html", ".DS_Store"))
    # .txt, because GitHub Pages compresses it.
    shutil.copyfile(DICTIONARY, OUT / "dictionary.txt")
    for path in OUT.iterdir():
        minify(path)
    # demo.js names the dictionary, so its version goes in before demo.js is hashed.
    demo = OUT / "demo.js"
    text = demo.read_text(encoding="utf-8")
    if text.count('"dictionary.txt"') != 1:
        fail("site/demo.js no longer loads dictionary.txt; update build_site.py")
    demo.write_text(
        text.replace('"dictionary.txt"', f'"dictionary.txt?v={file_hash(OUT / "dictionary.txt")}"'),
        encoding="utf-8",
    )
    assets = {path.name: file_hash(path) for path in OUT.iterdir()}
    index, guide = versioned(index, assets), versioned(guide, assets)

    (OUT / "index.html").write_text(index, encoding="utf-8")
    (OUT / "guide").mkdir()
    (OUT / "guide" / "index.html").write_text(guide, encoding="utf-8")
    print(f"build_site: wrote {OUT.relative_to(ROOT)}/ ({len(kept)} guide sections, "
          f"download {version or 'unversioned'})")


if __name__ == "__main__":
    main()
