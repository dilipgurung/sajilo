# Website

The website at <https://sajilotypingformac.com/> has two pages, a landing page
and a guide at `/guide/`. `scripts/build_site.py` builds them from `site/`,
`README.md` and the bundled dictionary, and `.github/workflows/pages.yml`
deploys them (Pages source: GitHub Actions). PRs that touch the site's inputs
build it without deploying; merges to `main` deploy.

- **The README is the guide.** Every `##` section except "Building from
  source / contributing", "Credits" and "License" becomes a section of the
  guide, in order. The build fails if a section the landing page links to
  (`REQUIRED_SECTIONS`) is missing. Relative links are rewritten to GitHub
  URLs; section ids match GitHub's anchors. A one-row table whose headings
  are keys (`aa`, `chh`) becomes a grid of letters.
- **The landing page is hand-written** in `site/index.template.html`. Keep its
  install steps and keys in step with the README. The guide used to be part of
  this page, so links such as `/#typing-guide` forward to `/guide/`.
- Links that leave the site open in a new tab, except downloads.
- The download button links to the latest release's `Sajilo-X.Y.Z.pkg`,
  which `build_site.py` looks up through the GitHub API (using `GH_TOKEN`
  when set). If the lookup fails, as when offline, it warns and links to
  the unversioned `releases/latest/download/Sajilo.pkg` instead. The same
  rewrite applies to the README's `[Sajilo.pkg](…/latest/download/Sajilo.pkg)`
  link in the guide; the build fails if that link's form changes.
- **The typing demo is live.** `site/engine.js` ports the app's rules and
  ranking (`Sources/SajiloCore/Engine`), so change it when those change.
  `site/demo.js` plays the demo until the visitor types. The dictionary
  (about 350 KB compressed) is copied to `_site/dictionary.txt` and loads only
  when someone uses the demo; the suggestions the demo itself shows are listed
  in `demo.js` (refresh them if the dictionary changes a lot).
- **Assets are minified and versioned at build time.** `_site/` gets minified
  CSS and JavaScript, and links such as `style.css?v=<hash>`, where the hash
  comes from the file's contents. Cloudflare caches CSS and JavaScript for
  hours, so without the hash visitors would see a new page with old styles.
  Files keep their names so that a page cached from before a deploy still
  finds them.
- Design tokens live in `site/tokens.css`; `site/style.css` must use them
  rather than raw colours or font names. The fonts are the system's own.
- The favicon is the logo's pennant. `site/favicon.svg`
  is the source. After editing it, regenerate the PNGs:
  `magick -background none -density 384 site/favicon.svg -resize 32x32 site/favicon-32.png`
  and
  `magick -background '#faf3f3' -density 1200 site/favicon.svg -resize 140x140 -gravity center -extent 180x180 site/apple-touch-icon.png`.

Preview locally:

```bash
python3 -m venv .venv-site && .venv-site/bin/pip install -r scripts/site_requirements.txt
.venv-site/bin/python scripts/build_site.py && python3 -m http.server -d _site 8000
```
