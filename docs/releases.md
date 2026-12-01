# Releases

Every merge to `main` publishes a GitHub release: the release jobs in
`.github/workflows/ci.yml` run after `test` passes and attach
`Sajilo-<version>.pkg`, `Sajilo-<version>.app.zip` and
`SHA256SUMS.txt`, with notes generated from the merged PRs.

The release path is three jobs:

1. **`build`** checks out the repo, decides whether to release, picks the
   version, builds and checksums, and uploads the files as a workflow
   artifact. It has a read-only token.
2. **`attest`** downloads the artifact and records build-provenance
   attestations for the `.pkg` files and the `.app.zip`.
3. **`publish`** downloads the artifact, creates the GitHub release and
   dispatches `pages.yml`. It is the only job with `contents: write`; it
   checks out nothing and runs no repository code.

- **Version:** `scripts/next_version.sh` takes `CFBundleShortVersionString`
  from `Info.plist` (X.Y.Z). If tag `vX.Y.Z` doesn't exist it releases that;
  otherwise it bumps the patch of the highest `vX.Y.*` tag. So merges go
  `0.1.0`, `0.1.1`, `0.1.2`, …; to start `0.2.x` or `1.0.x`, change the
  version in `Info.plist` in a PR.
- Each release also carries the `.pkg` under the fixed name `Sajilo.pkg`, so
  `releases/latest/download/Sajilo.pkg` (the README's download link)
  always resolves to the newest version. The website links to the versioned
  `Sajilo-X.Y.Z.pkg` instead, so the downloaded file names its version; the
  `publish` job redeploys the site (`gh workflow run pages.yml`) after each
  release to update that link.
- The installer window title (`distribution.xml`) and the first line of the
  input menu show the version.
- CI stamps the version into the bundled `Info.plist` and the `.pkg` via
  `SAJILO_VERSION` (and `CFBundleVersion` via `SAJILO_BUILD`, the
  workflow run number); the committed `Info.plist` keeps only the base.
- **Docs-only merges don't release.** `scripts/should_release.sh` compares
  HEAD with the last release tag. If only `README.md` (at any level),
  `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md`, the repo-root `.gitignore` or
  `Makefile`, the top-level `docs/` directory or the website (`site/`,
  `scripts/build_site.py`, `scripts/site_requirements.txt`,
  `.github/workflows/pages.yml`) changed, the release is skipped. Tests still
  run.
  The next shipping merge releases everything since that tag, docs included.
- Pushes to `main` share one workflow-level concurrency group named
  `release`, so whole runs execute one at a time and a run's version pick and
  publish happen as a unit. At most one run waits; a newer push replaces the
  waiting run, and the newer run releases everything since the last tag.
- Re-running the workflow on an already released commit publishes nothing,
  because `should_release.sh` reports it as released.
- Actions are pinned to commit SHAs with the release tag in a trailing
  comment, and Dependabot keeps them updated.
- CI runs `swift test --only-use-versions-from-resolved-file` and
  `scripts/bundle.sh` builds with the same flag, so a `Package.swift` change
  must come with a regenerated `Package.resolved`.
