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
| `.`                                                                                           | Commit the highlighted candidate, then start a dot run (see [Dot key and danda](#dot-key-and-danda))              |
| `\|`                                                                                          | Commit the highlighted candidate, then insert `।`                                                                 |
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
- In idle, digits stay ASCII, `.` and `|` stay literal, and `\` / `*` stay
  literal. No dot run starts.
- Mid-composition, `0`, `.` and `|` commit the highlighted candidate and then
  stay literal. A `.` pressed during a dot run commits the run and then stays
  literal.
- A composition started before Caps Lock went on can still be finished:
  Space, Return, Tab, 1–9, arrows, Backspace and Esc behave as usual.

macOS also has a "Use Caps Lock to switch to and from ABC" setting. When it
is on, Caps Lock is expected to switch input sources instead (not yet
verified with Sajilo).

Code: `KeyEventRouter.isEnglishMode` and the idle branch of
`Controller/Composer.swift`.

## Dot key and danda

This follows Google Input Tools, which many users know: `.` after a word is a
danda, and `.` after a number is a decimal point.

Consecutive `.` presses form a **dot run**. The run is marked text (underlined,
like a word being composed), so it looks the same in every app. The candidate
window does not open. Each press recomputes the run's text.

The character right before the run's first `.` fixes the run's context:

- **Number context**: that character is a digit (`0`–`9` or `०`–`९`).
- **Word context**: anything else. This includes a Devanagari letter, a space,
  Latin text, a danda, the start of the field, or an unknown character.

| Presses   | Word context            | Number context          |
| --------- | ----------------------- | ----------------------- |
| 1         | `।`                     | `.`                     |
| 2         | `।।`                    | `।`                     |
| 3 or more | that many `.` (`...`)   | that many `.` (`...`)   |

To find the character before the run, Sajilo first uses the last character it
inserted itself. It forgets that character when the app handles a key, when
the app commits or cancels the composition (focus change, click), and on
deactivation. Without it, Sajilo reads the character before the caret from the
document. If neither is available, the context is word.

Keys during a dot run:

- `.` adds a press. A run stops growing at 64 presses.
- Backspace removes a press. Removing the last press ends the run.
- Escape discards the run.
- A Cmd or Ctrl chord passes through and leaves the run in place.
- Any other key commits the run's text, then acts as it does in idle. Space
  inserts a space, Return a newline, a letter starts a word, a digit becomes a
  Devanagari digit, and `|` inserts `।`.
- When the app ends composition (focus change, click), the run is committed.

Mid-composition, `.` commits the highlighted candidate as any punctuation does,
then starts a dot run. Its context comes from the committed word, so it is
normally word context.

`|` always types `।`. Mid-composition, it commits the highlighted candidate
first. During a dot run, it commits the run first.

The learner never records a dot run.

- `namaste.` → `नमस्ते।`
- `namaste..` → `नमस्ते।।`
- `3.14` → `३.१४`
- `500..` → `५००।`
- `...` → `...`
- `|.` → `।।` (`.` after a danda is word context)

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
