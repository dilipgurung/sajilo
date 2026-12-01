# Releases

Every merge to `main` publishes a GitHub release: the `release` job in
`.github/workflows/ci.yml` runs after `test` passes and attaches
`Sajilo-<version>.pkg`, `Sajilo-<version>.app.zip` and
`SHA256SUMS.txt`, with notes generated from the merged PRs.

- **Version:** `scripts/next_version.sh` takes `CFBundleShortVersionString`
  from `Info.plist` (X.Y.Z). If tag `vX.Y.Z` doesn't exist it releases that;
  otherwise it bumps the patch of the highest `vX.Y.*` tag. So merges go
  `0.1.0`, `0.1.1`, `0.1.2`, …; to start `0.2.x` or `1.0.x`, change the
  version in `Info.plist` in a PR.
- Each release also carries the `.pkg` under the fixed name `Sajilo.pkg`, so
  `releases/latest/download/Sajilo.pkg` (the README's download link)
  always resolves to the newest version. The website links to the versioned
  `Sajilo-X.Y.Z.pkg` instead, so the downloaded file names its version; the
  release job redeploys the site (`gh workflow run pages.yml`) after each
  release to update that link.
- The installer window title (`distribution.xml`) and the first line of the
  input menu show the version.
- CI stamps the version into the bundled `Info.plist` and the `.pkg` via
  `SAJILO_VERSION` (and `CFBundleVersion` via `SAJILO_BUILD`, the
  workflow run number); the committed `Info.plist` keeps only the base.
- **Docs-only merges don't release.** `scripts/should_release.sh` compares
  HEAD with the last release tag. If only `README.md` (at any level),
  `AGENTS.md`, `CLAUDE.md` or the website (`site/`, `scripts/build_site.py`,
  `scripts/site_requirements.txt`, `.github/workflows/pages.yml`) changed,
  the release is skipped. Tests still run.
  The next shipping merge releases everything since that tag, docs included.
- Releases are queued (concurrency group `release`), and re-running the job
  on an already-released commit is a no-op.
