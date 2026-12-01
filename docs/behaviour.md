# Behaviour spec

Keep this document in sync with the code.

## Composition keys

| Key                                                                                           | Action                                                                                                            |
| --------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Latin letters                                                                                 | Insert into the buffer at the caret; refresh candidates. The buffer stops accepting letters at 64                 |
| Backspace                                                                                     | Delete the character before the caret (exit composition if the buffer empties; no-op with the caret at the start) |
| Space                                                                                         | Commit the highlighted candidate, then insert a literal space                                                     |
| Return                                                                                        | Commit the highlighted candidate; caret stays at end of word (no newline inserted)                                |
| Shift+Return                                                                                  | Commit the raw Roman buffer as typed (no conversion)                                                              |
| Escape                                                                                        | Cancel composition                                                                                                |
| Tab                                                                                           | Commit candidate #1; with no candidates, commit the raw buffer                                                    |
| Digits 1–9                                                                                    | Commit candidate at that index; a digit beyond the candidate list is ignored                                      |
| Punctuation                                                                                   | Commit the _highlighted_ candidate (not necessarily #1), then insert the punctuation                              |
| Arrow Up/Down                                                                                 | Move candidate selection                                                                                          |
| Arrow Left/Right                                                                              | Move the caret within the Roman buffer (clamped to its ends); never commits                                       |
| Cmd / Ctrl chord                                                                              | Pass through unchanged                                                                                            |
| Any other key (Forward Delete, Home, End, Page Up/Down, function keys, Option+key, dead keys) | Commit the highlighted candidate, then pass the key through                                                       |
| Caps Lock on                                                                                  | English mode, see below                                                                                           |

## Caps Lock: English mode

Devanagari has no case, and retroflex is Shift+letter (on macOS Shift still
gives a capital with Caps Lock on), so Caps Lock is free to mean "type
English", as it does for CJK input methods.

With Caps Lock on:

- Letters pass through as typed; no composition, no candidate window.
  If a word was being composed, the highlighted candidate is committed first
  and the letter is inserted after it.
- In idle, digits stay ASCII, `.` stays a period, and `\` / `*` stay literal.
- A composition started before Caps Lock went on can still be finished:
  Space, Return, Tab, 1–9, arrows, Backspace and Esc behave as usual.

macOS also has a "Use Caps Lock to switch to and from ABC" setting. When it
is on, Caps Lock is expected to switch input sources instead (not yet
verified with Sajilo).

Code: `KeyEventRouter.isEnglishMode` and the idle branch of
`Controller/Composer.swift`.

## Period-to-danda auto-conversion

When the caret is **right after** a Devanagari character — or **at most one
space past it** — typing `.` is converted to `।`. The decision is made by
reading the document directly, so it works for any Devanagari in the editor
(freshly typed, typed earlier, or pasted).

"One space" means exactly one U+0020, so a newline or tab does not count.
Devanagari digits, `।` and `॥` do not count as Devanagari characters for this
rule, so a period typed directly after a Devanagari digit stays a period. Cmd
and Ctrl chords are never converted in idle; they pass through.

- `dilip.` → `दिलिप।` (the mid-composition `.` path also converts)
- `namaste<Space>.` → `नमस्ते ।` (one space — still in range)
- `namaste<Space><Space>.` → `नमस्ते  .` (two spaces — out of range)
- Caret at end of existing `नमस्ते`, type `.` → `नमस्ते।`
- `namaste<Space>hi.` → `नमस्ते hi.` (caret after Latin, period literal)
- `3.14` → `३.१४` (caret after a Devanagari digit, period literal)

A second `.` typed immediately after an auto-danda stays literal (`..` →
`।.`): a danda before the caret counts as already-terminated. Backspacing the
danda and retyping `.` converts again because the rule re-reads the document.

In apps that don't fully implement the IMK text-reading APIs (Electron, some
Java) the IME can't see around the caret, so periods always pass through
literally.

## Devanagari digits

While Sajilo is the active input source, ASCII digits typed in idle
become `०१२३४५६७८९`. For ASCII digits, turn on Caps Lock (English mode).
Cmd and Ctrl chords are never converted in idle; they pass through.

- `123` → `१२३`
- `namaste<Tab>123` → `नमस्ते१२३`
- `123abc 456` → `१२३abc ४५६`

Mid-composition, digits 1–9 keep their candidate-selection role (`namaste1`
commits the first candidate); digit `0` mid-composition converts to `०`.

## Idle `\` and `*`

For words already committed (or pasted), with the caret right after a
Devanagari character in idle, `\` inserts a halant and `*` inserts an
anusvara. Chandrabindu in idle isn't supported (it's a two-keystroke
sequence); type the word from scratch with `**` instead.

Neither converts after a Devanagari digit or a danda (`5*3` → `५*३`). Cmd and
Ctrl chords are never converted in idle; they pass through.

## Rule transliterator: multi-candidate branching

Roman is ambiguous against Devanagari, so the rule layer emits up to 4
alternative parses when the grammar can plausibly read the same letters more
than one way. The default (longest-match) reading ranks first.

- **Single `a` after a consonant before more input** — inherent schwa
  (default) or long-aa matra (alternative):
  - `gai` → गै (ai diphthong, default) | गाइ (ga + i)
  - `gaee` → गई (ga + ī, default) | गाई (gā + ī)
  - `ram` → रम (default) | राम (long-aa) | रां (anusvara)
- **Trailing `n` or `m` at end of buffer after a vowel matra** — consonant
  with inherent schwa (default) or anusvara on the previous syllable:
  - `gain` → गैन (default) | गैं (anusvara)
  - `naam` → नाम (default) | नां (anusvara)
- **`ri`** → ऋ / ृ only at word start or after a consonant. After a vowel
  (e.g. `hari`) it is र + ि → हरि. After a consonant the split reading is
  also offered as an alternative (`pri` → प्रि).
- **`ng`** → ङ by default, keeping the `g` as its own consonant before more
  input (`sangeet` → सङ्गीत, `sangh` → सङ्घ); at word end both letters fold
  into ङ (`rang` → रङ). Plain न is the alternative (सन्गीत).
- **`ny`** → न्य by default (`anya` → अन्य); ञ is the alternative (अञ).

Committing an alternative teaches the learner, so the preferred reading is
top of the list next time.

## Romanization

The user-facing mapping (vowels, consonants, capital-letter retroflex,
`\` `*` `**`, and the rarer `ri` `rri` `rree` `ng` `ny` `om` `yna`) lives in the README's
[Typing guide](../README.md#typing-guide), which is the single source for it.
Keep it in sync with `Engine/RuleTransliterator.swift`. This section only
covers what the README leaves out.

Aliases not in the README: `ii` = `ee` (ई), `uu` = `oo` (ऊ), `c` / `q` = `k`
(क), `z` = `j` (ज). Consonants the README calls "obvious": `k g j t d n p b
m y r l s h` → क ग ज त द न प ब म य र ल स ह.

Capitals follow the ITRANS convention. `T Th D Dh N S Sh` are retroflex and also
emit the dental reading as an alternative, so `Dilip` offers डिलिप then
दिलिप. Other capitals (`K`, `M`, `P`, …) have no retroflex pair: they fall back
to the lowercase reading with no alternatives.

A single final `a` is the inherent schwa, so a final ा needs `aa`. `Tika` →
टिक, `Tikaa` → टिका, `Teekaa` → टीका.

Rule-layer examples (dictionary words rank above these, but at least one rule
reading, two when the input has capitals, always gets a slot):

- `miThaai` → मिठाइ (with मिथाइ also offered).
- `daakTar` → दाक्टर (with दाक्तर alternative).

Word-start specials: `om` → ॐ fires whenever the buffer _starts_ with `om`
(`omkaar` → ॐकार by default, ओम्कार as an alternative). `ri` / `rri` /
`rree` are vocalic only at word start or after a consonant, so `harri` →
हर्रि. `yna` (ञ) is the only token with a split alternative (य्न).

Adjacent consonants automatically get a halant between them (`gar` → गर,
`garchha` → गर्छ). The final consonant keeps its inherent schwa (Nepali
convention — `dilip` → दिलिप, not दिलिप्). Digits and punctuation pass
through unchanged (`dilip3` → दिलिप3).

## Forgiving learner normalization

When you commit a word, the learner stores the literal Roman typed
(`gai*DaakoT`) AND a normalized form (`gaidakot`). Lookups query by the
normalized form, so an easier spelling finds an earlier selection.
Normalization:

- Strip the `\` and `*` sigils.
- Lowercase capital letters (retroflex `T/D/N/S/Th/Dh` collapse to dental keys).
- Collapse repeated identical vowels (`aa→a`, `ee→e`, …).

Type `gai*DaakoT` once and commit गैंडाकोट; next time typing `gaidakot`
surfaces it (ranked alongside dictionary completions rather than in the exact tier, since the literal input differs). The literal `input` column still records exactly what
was typed.

Which commits are recorded is listed under
[Learned selections](dictionaries.md#learned-selections).
