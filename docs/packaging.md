# Packaging, install and uninstall

- `install.sh`, `uninstall.sh` and the `.pkg` postinstall stop only the
  installed Sajilo executable. The postinstall also pokes
  `TextInputMenuAgent` so macOS rescans input sources.
- The `.pkg` stages the .app under `Library/Input Methods/` and wraps it
  with `pkgbuild` + `productbuild`; UI screens come from
  `scripts/pkg_resources/`. Output is per-user only (no sudo). It is
  unsigned (see [Known limitations](../AGENTS.md#known-limitations)).
- `uninstall.sh` removes `~/Library/Input Methods/Sajilo.app`, stops the
  installed Sajilo executable, restarts the input agents, and (with
  confirmation) wipes `~/Library/Application Support/Sajilo/` (`user_dict.tsv`,
  `learner.sqlite`). The stale "सजिलो" entry in System
  Settings → Input Sources must then be removed manually with `−`.
- The packaged `.app` includes `system_dict.tsv` (corpus-built, seed already
  merged in with boosted frequencies) and a copy of
  `scripts/corpus/lemma_seed.tsv` under `Contents/Resources/`. The seed file
  is a transparency artifact — not loaded at runtime.
