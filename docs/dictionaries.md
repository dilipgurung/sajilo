# Dictionaries

## System dictionary (bundled, read-only, generated)

`BundleResources/system_dict.tsv`:

```
roman_input<TAB>devanagari_output<TAB>frequency
```

- Lines starting with `#` are comments.
- The frequency column is optional; defaults to `1`.
- Multiple Roman spellings can map to the same output (`namaste`, `namastey`,
  `nmste` → `नमस्ते`). The Ranker dedupes by output.
- Outputs are NFC-normalised at load time.

This file is **generated** by the corpus pipeline — do not hand-edit it.

## User dictionary (live-editable)

`~/Library/Application Support/Sajilo/user_dict.tsv`, same format. Edits
are picked up automatically by a `DispatchSource` file watcher (no restart).
When the frequency column is omitted the default is **200,000**, above any
system entry, so user entries outrank system suggestions. Open it from the
IME menu: **Open User Dictionary…**.

The file may be UTF-8 with or without a BOM, or UTF-16 with a BOM, with LF,
CRLF or CR line endings. Rows containing a control character are skipped. A
file that cannot be read or decoded loads as an empty user dictionary and the
error is logged; it never stops Sajilo from starting.

The watcher picks the file up again after it is deleted, replaced or renamed,
however long it was missing. While the file is missing it watches the parent
directory; if that is missing too, it checks every 2 seconds.

Ways to add a word the IME doesn't know:

| Scope           | Where                               | Reload                         | Use when                                                                   |
| --------------- | ----------------------------------- | ------------------------------ | -------------------------------------------------------------------------- |
| Just-typed word | nothing — commit the rule candidate | Instant (learner)              | Rule output is correct; occasional word                                    |
| Your machine    | `user_dict.tsv`                     | Live (file watcher)            | Reused words; fixing wrong rule output (e.g. `nepal` → नेपल should be नेपाल) |
| Every install   | `scripts/corpus/lemma_seed.tsv`     | `build_dict.py` + `install.sh` | Words that should ship in the bundle                                       |

## Learned selections

SQLite at `~/Library/Application Support/Sajilo/learner.sqlite`. Schema:
`(input, normalized_input, output, frequency, last_used, source)` per unique
pair; each recorded commit increments `frequency` and refreshes `last_used`.

A selection is recorded whenever a key press commits a candidate: Space,
Return, Tab, a digit, punctuation, a letter typed with Caps Lock on, or any
other key that commits the word (Forward Delete, Home, Option+key and so on).
Shift+Return commits the raw Roman letters, which are not a candidate, so it
records nothing. The only commit of a candidate that is not recorded is the
one the app triggers by ending composition (switching apps, clicking
elsewhere). Separately, nothing at all is recorded while "Pause Learning" is
on (UserDefaults key `learningPaused`) or while macOS secure input is
enabled.
`Controller/LearningPolicy.swift` is the single place that decides.

The input menu has "Pause Learning" and "Clear Learned Words ▸ Clear Now".
Clearing deletes every selection and vacuums the file. To reset learning, use
that menu item; deleting the file is the fallback.

A `learner.sqlite` that SQLite reports as not a database or as corrupt is
renamed to `learner.corrupt-<unix timestamp>.sqlite` and a fresh one is
created. Any other failure to open it leaves the file alone, and learning is
kept in memory for that session only.

## Corpus pipeline

`scripts/corpus/` regenerates `system_dict.tsv` from three sources:

1. **AI4Bharat Aksharantar** (~2.4M Nepali pairs, CC0 + CC-BY) —
   romanizations for inflected/conjugated forms.
2. **Nepali Wikipedia frequency list** (CC-BY-SA) — ranks which Devanagari
   headwords ship.
3. **`scripts/corpus/lemma_seed.tsv`** (hand-curated, ~670 entries) —
   backfills bare lemmas (नेपाल, छ, हो, verb conjugations, numbers,
   days/months, greetings, common ट/ठ/ड/ढ/ण words) that Aksharantar lacks.

```bash
./scripts/corpus/run_all.sh              # one-shot: venv + all 4 steps + eval (~10 min, ~700MB cache)
./scripts/install.sh                     # then rebuild + reinstall
```

Each run prints the SHA-256 of the Wikipedia dump and the Aksharantar
dataset commit, and `fetch_aksharantar.py --revision <commit>` rebuilds from
an earlier commit.

Expected end state: `system_dict.tsv` ≈ 30k rows across ~29k unique
headwords; eval reports 68/68. Individual steps (idempotent, cached under
`work/corpus/`):

```bash
.venv-corpus/bin/python scripts/corpus/fetch_wiki_freq.py    # → work/corpus/frequencies.tsv
.venv-corpus/bin/python scripts/corpus/fetch_aksharantar.py  # → work/corpus/aksharantar_nep.tsv
.venv-corpus/bin/python scripts/corpus/build_dict.py         # → BundleResources/system_dict.tsv
.venv-corpus/bin/python scripts/corpus/eval.py               # regression check
```

Extending the seed: add `roman<TAB>devanagari<TAB>optional_frequency` rows to
`lemma_seed.tsv` (default frequency 100,000, above Wikipedia's top ~38,000, so
seeded lemmas outrank corpus-mined variants; the seed wins on collision and
gets a boost). Then re-run `build_dict.py` and `install.sh`. For multiple
valid Devanagari spellings in `eval_pairs.tsv`, use `|`-separated
alternatives (`buba<TAB>बुवा|बुबा`). `lemma_seed.tsv` is also copied into the
bundle as a transparency artifact.

Full details (sources, licensing, troubleshooting, optional IndicXlit
gap-fill): [`scripts/corpus/README.md`](../scripts/corpus/README.md).
