# AGENTS.md — Sajilo developer & coding-agent guide

Sajilo (सजिलो, "easy") is a macOS InputMethodKit IME that converts Roman
input into Nepali (Devanagari). Users add it in System Settings as the
"सजिलो" (Sajilo) input source. You type `namaste`, the candidate window
shows `नमस्ते`, and Space commits it. The IME learns from selections and
reorders future candidates by frequency + recency. Product vocabulary lives
in `CONTEXT.md`. End-user docs live in `README.md`; this file and `docs/`
hold everything technical.

## Workspace

`.sajilo/` is your dumping ground for context, plans, temp files, and
worktrees. It is gitignored. Put scratch output there, not in the repo root.

## Hard constraint

Keep the input source ID `com.gurungdilip.inputmethod.Sajilo.Nepali` exactly
as it is in `BundleResources/Info.plist` and both `InfoPlist.strings` files
(`en.lproj`, `ne.lproj`). It must never change: existing installs refer to
the input source by that ID. A unit test pins the ID, so changing it fails
`swift test`.

## Read before you change

| Before changing                                                                                                                                             | Read                   |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- |
| `Sources/SajiloCore/Controller/`, `Sources/SajiloCore/Engine/`                                                                                              | `docs/behaviour.md`    |
| `Sources/SajiloCore/Engine/Ranker.swift`, `Engine/SuggestionEngine.swift`, `Persistence/DictionaryManager.swift`                                            | `docs/ranking.md`      |
| `BundleResources/system_dict.tsv`, the user dictionary or learner (`Sources/SajiloCore/Persistence/`, `Controller/LearningPolicy.swift`), `scripts/corpus/` | `docs/dictionaries.md` |
| `scripts/make_icon.swift`, the `.icns` files or icon keys in `BundleResources/`                                                                             | `docs/icons.md`        |
| `scripts/bundle.sh`, `scripts/make_pkg.sh`, `scripts/install.sh`, `scripts/uninstall.sh`, `scripts/pkg_resources/`                                          | `docs/packaging.md`    |
| `site/`, `README.md` headings or tables, `scripts/build_site.py`                                                                                            | `docs/website.md`      |
| `.github/workflows/`, `scripts/next_version.sh`, `scripts/should_release.sh`                                                                                | `docs/releases.md`     |

## Requirements

macOS 14+, Xcode 16+ / Swift 6.0+ toolchain (verified against Swift 6.3.1).
Builds are ad-hoc signed, not notarized.

## Layout

```
Sources/Sajilo/       # Thin executable: IMKServer bootstrap
Sources/SajiloCore/   # Library: all logic, unit-testable
├── Engine/           # Trie, ranker, suggestion engine, rule transliterator
├── Persistence/      # Dictionaries, learner (GRDB), user dictionary watcher
├── Controller/       # InputController (IMK shim), Composer (composition logic), key router
├── UI/               # NSPanel + SwiftUI candidate window
└── Support/          # Logger, paths
Tests/                # XCTest suite
BundleResources/      # Info.plist, system_dict.tsv (generated), icons, lproj strings
scripts/              # Build, install, package, release, corpus and site scripts
                      # pkg_resources/scripts/input_services.sh: shared "stop Sajilo and restart
                      #   the input agents" functions (install.sh, uninstall.sh, postinstall)
site/                 # Landing page template, CSS, demo JS
docs/                 # Developer reference (see Read before you change)
.github/              # CI, Pages deploy, Dependabot
```

## Key design choices

- **Engine is an `actor`**, lookups are `async`. The `IMKInputController` is
  on the main actor (via `MainActor.assumeIsolated` because IMK overrides
  inherit non-isolation regardless of decoration). Each keystroke cancels
  the previous lookup, and a commit that arrives before the lookup returns
  computes the candidates synchronously through
  `SuggestionEngine.candidatesNow`, so it always commits what the finished
  lookup would have shown.
- **`InputController` is a thin shim** over the IMK overrides. All
  composition state and logic live in `Controller/Composer.swift`, which
  talks to the text field and the candidate panel through small protocols and
  is unit tested with fakes. The idle rules (`|` to danda, `\` and `*`,
  Devanagari digits) are pure functions in the same file. The dot key
  builds a dot run, a composition state of its own (see
  [Behaviour](docs/behaviour.md#dot-key-and-danda)).
- **Three ranked sources**: bundled system dict, user dict, learned
  selections (see [Ranking](docs/ranking.md)).
- **Rule transliterator fallback**: a rule-based Roman → Devanagari layer
  adds candidates for novel words not in the dictionary (`dilip` → दिलिप).
- **In-memory Trie** for the bundled dict, parsed from the TSV on first
  activation (~130 ms in release). There is deliberately no on-disk cache:
  decoding a serialized trie measured ~4× slower than parsing the TSV.
- **GRDB** wraps SQLite for the learner. Writes go through a single
  `DatabaseQueue` inside the `UserLearner` actor.
- **Custom `NSPanel`** (non-activating, hit-testing disabled) hosting a
  SwiftUI candidate list. `IMKCandidates` was rejected as too restrictive.
- While typing, the marked text in the editor stays as the raw Roman
  characters; the Devanagari renderings appear in the candidate window
  (dictionary matches first, rule-transliterated fallback when there's room).

## Build, test, install, package

`make help` lists shortcuts for these and for the website, dictionary,
icons and logs. The `Makefile` only wraps the scripts below.

```bash
swift test                          # run the unit-test suite
./scripts/install.sh                # build, bundle, install to ~/Library/Input Methods/, restart input agents
./scripts/bundle.sh                 # bundle only → dist/Sajilo.app
./scripts/make_pkg.sh               # → dist/Sajilo.pkg (unsigned, per-user, no sudo)
./scripts/uninstall.sh              # interactive — asks before deleting user data
./scripts/uninstall.sh --keep-data  # remove the .app, preserve user dict + learner DB
./scripts/uninstall.sh --all        # remove everything without prompting
```

- `bundle.sh` builds a **universal binary (arm64 + x86_64)**.
- `install.sh`, `uninstall.sh` and the `.pkg` postinstall **stop only the
  installed Sajilo executable**. On install, this lets the new binary be
  picked up.
- After the first install, enable the input source: System Settings →
  Keyboard → Text Input → Edit → + → "Nepali" → सजिलो.
- `bundle.sh` (which `make_pkg.sh` invokes) **refuses to ship a bundle whose
  `system_dict.tsv` has < 5,000 data rows** (i.e. looks like a starter dict).
  Set `SAJILO_ALLOW_STARTER=1` to deliberately build a starter-only
  bundle for testing.
- User data is in `~/Library/Application Support/Sajilo/` (`user_dict.tsv`,
  `learner.sqlite`). `uninstall.sh --all` deletes it without asking. After
  uninstalling, remove the stale "सजिलो" entry in System Settings → Input
  Sources by hand with `−`.
- For a redistributable package with a refreshed dictionary, run
  `./scripts/corpus/run_all.sh`, then `./scripts/make_pkg.sh`.

## Debugging

Open Console.app and filter by subsystem
`com.gurungdilip.inputmethod.Sajilo`. Categories: `controller`, `learner`,
`dict`, `lifecycle`. You generally cannot attach a debugger to an IME
process — the system spawns it — so `os_log` is the primary diagnostic
channel.

## Conventions for coding agents

- Run `swift test` before committing. CI (`.github/workflows/ci.yml`) runs
  `swift test --only-use-versions-from-resolved-file` and
  `./scripts/bundle.sh` (which builds with the same flag) on every PR, so a
  `Package.swift` change must come with a regenerated `Package.resolved`.
- Every merge to `main` that changes more than docs publishes a release (see
  [Releases](docs/releases.md)). Anything merged ships, so keep `main`
  releasable.
- Add a test for any behaviour change. Composition logic is unit tested
  through `Composer`; the IMK shim (`InputController`, `IMKTextField`) and
  the NSPanel are not, so verify those manually in TextEdit.
- Keep [docs/behaviour.md](docs/behaviour.md),
  [docs/ranking.md](docs/ranking.md), and the README's Basic keys and Typing
  guide, in sync with the code.
- When changing the README's headings or tables, build the site
  (see [docs/website.md](docs/website.md)) to check it still renders.
- Never commit `work/`, `dist/`, `.venv-corpus/`, `_site/`, `.venv-site/` or
  `__pycache__`.
- Dependabot (`.github/dependabot.yml`) opens weekly PRs for GitHub Actions
  (grouped) and Swift packages. Review them like any PR: a major bump (e.g.
  GRDB 6 → 7) may need code changes, and merging ships a release.
- When adding a dependency, data source or font, credit it in the README's
  Credits section, and add its license to `THIRD_PARTY_NOTICES.md` if it
  ships in the app.
- `system_dict.tsv` is generated by the corpus pipeline. To add words, edit
  `scripts/corpus/lemma_seed.tsv` and re-run `build_dict.py` instead of
  hand-editing it.

## Known limitations

- The `.pkg` installer is **unsigned** — works for anyone willing to
  right-click → Open it once, but Gatekeeper blocks plain double-clicks on
  macOS 10.15+. Notarized builds need an Apple Developer Program membership
  ($99/yr) and Developer ID certs; not yet wired up.
- The Ctrl+Space input-source switcher and the menu-bar tray share a single
  icon (`tsInputModeMenuIconFileKey`); per-surface variations are not honoured
  by macOS for third-party IMEs. We ship the colored flag for both. If macOS
  shows a generic blue circle in the switcher, the `.icns` failed to load —
  see [Icons](docs/icons.md).
- Caret-rect positioning relies on
  `IMKTextInput.attributes(forCharacterIndex:lineHeightRectangle:)`, which a
  few client apps (Electron, some Java) implement poorly. The panel may
  appear at the wrong position, and the idle `\` and `*` rules don't work
  there.
- No Preferences window yet (view paths).
