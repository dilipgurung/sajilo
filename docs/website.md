# Website

The landing page at <https://dilipgurung.github.io/sajilo/> is built from
`site/` plus `README.md` by `scripts/build_site.py` and deployed by
`.github/workflows/pages.yml` (Pages source: GitHub Actions). PRs that touch
the site's inputs build it without deploying; merges to `main` deploy.

- **The README is the content.** Its tagline and intro (between `# Sajilo` and
  the first `##`) become the hero; every `##` section except "Building from
  source / contributing", "Credits" and "License" becomes a page section, in
  order. The build fails if the intro or `## Install` is missing. Relative links are
  rewritten to GitHub URLs; section ids match GitHub's anchors.
- The download button links to the latest release's `Sajilo-X.Y.Z.pkg`,
  which `build_site.py` looks up through the GitHub API (using `GH_TOKEN`
  when set). If the lookup fails, as when offline, it warns and links to
  the unversioned `releases/latest/download/Sajilo.pkg` instead. The same
  rewrite applies to the README's `[Sajilo.pkg](…/latest/download/Sajilo.pkg)`
  link on the page; the build fails if that link's form changes.
- `site/index.template.html` holds the hand-written parts: download button,
  unsigned-installer note, the three-line "what it does" strip and the hero
  demo. `site/demo.js` replays typing `namaste` and `sajilo`; its candidate
  lists come from `system_dict.tsv` (refresh them if the dictionary changes
  a lot).
- Design tokens live in `site/tokens.css`; `site/style.css` must use them
  rather than raw colours or font names.
- The favicon is the wordmark's pennant in `--color-accent`. `site/favicon.svg`
  is the source. After editing it, regenerate the PNGs:
  `magick -background none -density 384 site/favicon.svg -resize 32x32 site/favicon-32.png`
  and
  `magick -background '#faf3f3' -density 1200 site/favicon.svg -resize 140x140 -gravity center -extent 180x180 site/apple-touch-icon.png`.

Preview locally:

```bash
python3 -m venv .venv-site && .venv-site/bin/pip install -r scripts/site_requirements.txt
.venv-site/bin/python scripts/build_site.py && python3 -m http.server -d _site 8000
```
