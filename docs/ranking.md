# Ranking

Candidates are sorted in **tiers**:

1. **Exact** — the dictionary key equals the typed input (case-insensitive),
   OR the user picked this output for this _literal_ input (case-insensitive)
   recently: decayed uses ≥ 0.5, i.e. one pick stays exact for 21 days, two
   picks for 42, and so on.
2. **Everything else** — prefix completions, stale picks, and picks that only
   matched through the learner's normalized key (a pick for `maa` still
   boosts मा when typing `ma`, but never above the exact match म).

Within a tier, candidates are ordered by

```
score = baseFrequency + α · uses · exp(−λ · ageDays)
```

with `α = 100,000` (≈ the top system frequency, so one recent pick promotes a
word to the top) and `λ = ln2/21d` (half-life 21 days). Ties break on output
so ordering is deterministic. The learner is always consulted. It reads at
most the 50 most recently used rows for each normalized input.

Dictionary keys are stored and queried lowercase (capitals only matter to the
rule layer). Prefix lookups return all exact matches plus the top 32
completions by frequency per dictionary.

Rule-transliterated candidates come after the ranked list. When the window
(9) is full, the rule layer still gets one slot — two if the input contains
capitals, which ask for a retroflex reading — displacing prefix completions
but never exact matches.

The asynchronous and synchronous lookup paths share one ranking function.

Code: `Engine/Ranker.swift`, `Engine/SuggestionEngine.swift`,
`Persistence/DictionaryManager.swift`.
