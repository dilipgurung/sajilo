// Sajilo's suggestions, ported from Sources/SajiloCore/Engine so visitors can
// type on the page. The full dictionary is large, so it loads on first use;
// until then only the demo's own words and the rule readings are available.
"use strict";

const Sajilo = (() => {
  // [independent letter, vowel sign]
  const VOWELS = {
    rree: ["ॠ", "ॄ"], rri: ["ऋ", "ृ"], aa: ["आ", "ा"], ee: ["ई", "ी"],
    ii: ["ई", "ी"], oo: ["ऊ", "ू"], uu: ["ऊ", "ू"], ai: ["ऐ", "ै"],
    au: ["औ", "ौ"], ri: ["ऋ", "ृ"], a: ["अ", ""], i: ["इ", "ि"],
    u: ["उ", "ु"], e: ["ए", "े"], o: ["ओ", "ो"],
  };
  const MARKS = { "**": "ँ", "\\": "्", "*": "ं" };
  const CONSONANTS = {
    ksh: "क्ष", shr: "श्र", chh: "छ", yna: "ञ", Th: "ठ", Dh: "ढ", Sh: "ष",
    kh: "ख", gh: "घ", ch: "च", jh: "झ", th: "थ", dh: "ध", ph: "फ", bh: "भ",
    sh: "श", gy: "ज्ञ", T: "ट", D: "ड", N: "ण", S: "ष", k: "क", g: "ग",
    j: "ज", t: "त", d: "द", n: "न", p: "प", f: "फ", b: "ब", m: "म", y: "य",
    r: "र", l: "ल", v: "व", w: "व", s: "स", h: "ह", c: "क", q: "क",
    x: "क्स", z: "ज",
  };
  const HALANT = "्";
  const has = Object.hasOwn;

  // RuleTransliterator.swift
  function transliterate(roman, max = 4) {
    if (!roman || roman.length > 60) return [];
    const readings = [];
    const cap = Math.max(max * 8, 32);

    const parse = (pos, out, last, afterVowel) => {
      if (readings.length >= cap) return;
      if (pos >= roman.length) return void readings.push(out);
      if (pos === 0 && roman.slice(0, 2).toLowerCase() === "om") parse(2, "ॐ", null, false);

      let token = null;
      for (let len = 4; len >= 1 && !token; len--) {
        if (pos + len > roman.length) continue;
        const key = roman.slice(pos, pos + len);
        const lower = key.toLowerCase();
        const vocalicR = lower[0] === "r" && ((pos > 0 && !last) || last === "r");
        if (has(MARKS, lower)) token = { kind: "mark", len, glyph: MARKS[lower] };
        else if (has(VOWELS, lower) && !vocalicR) token = { kind: "vowel", len, key: lower };
        else if (has(CONSONANTS, key)) token = { kind: "consonant", len, key };
        else if (has(CONSONANTS, lower)) token = { kind: "consonant", len, key: lower };
      }

      if (!token) return parse(pos + 1, out + roman[pos], null, false);
      const next = pos + token.len;
      if (token.kind === "mark") return parse(next, out + token.glyph, null, false);

      const join = last ? HALANT : "";
      if (token.kind === "vowel") {
        const [letter, sign] = VOWELS[token.key];
        if (last) parse(next, out + sign, null, sign !== "");
        else parse(next, out + letter, null, true);
        if (last && roman[pos] === "a" && pos + 1 < roman.length) parse(pos + 1, out + "ा", null, true);
        if (token.key[0] === "r") parse(pos + 1, out + join + "र", "r", false);
        return;
      }

      const { key } = token;
      const lower = key.toLowerCase();
      if (key === "n" && roman[next] === "g") {
        const ends = next + 1 >= roman.length;
        parse(next + (ends ? 1 : 0), out + join + "ङ", ends ? "ng" : "n", false);
      }
      parse(next, out + join + CONSONANTS[key], key, false);
      if (lower !== key && CONSONANTS[lower] !== CONSONANTS[key]) {
        parse(next, out + join + CONSONANTS[lower], lower, false);
      }
      if ((key === "n" || key === "m") && next >= roman.length && afterVowel) parse(next, out + "ं", null, false);
      if (key === "n" && roman[next] === "y") parse(next + 1, out + join + "ञ", "ny", false);
      if (key === "yna") parse(pos + 1, out + join + "य", "y", false);
    };

    parse(0, "", null, false);
    return [...new Set(readings)].slice(0, max);
  }

  let dictionary = null; // [[roman, word, frequency]], sorted by roman
  let loading = null;
  let demoWords = {};
  const picks = {}; // roman -> word -> times picked

  const loadDictionary = (url) =>
    (loading ??= fetch(url)
      .then((response) => {
        if (!response.ok) throw new Error(`dictionary: ${response.status}`);
        return response.text();
      })
      .then((text) => {
        dictionary = text
          .split("\n")
          .filter((line) => line && line[0] !== "#")
          .map((line) => line.split("\t"))
          .map(([roman, word, frequency]) => [roman, word, Number(frequency)])
          .sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
        dispatchEvent(new Event("dictionaryload"));
      })
      .catch(() => {
        loading = null; // offline: try again on the next use
      }));

  // Trie.swift: exact matches, then the most frequent completions.
  function lookup(prefix) {
    let low = 0;
    let high = dictionary.length;
    while (low < high) {
      const mid = (low + high) >> 1;
      if (dictionary[mid][0] < prefix) low = mid + 1;
      else high = mid;
    }
    const exact = [];
    const completions = [];
    for (; low < dictionary.length && dictionary[low][0].startsWith(prefix); low++) {
      (dictionary[low][0] === prefix ? exact : completions).push(dictionary[low]);
    }
    completions.sort((a, b) => b[2] - a[2] || (a[1] < b[1] ? -1 : 1));
    return exact.concat(completions.slice(0, 32));
  }

  // SuggestionEngine.swift and Ranker.swift
  function candidates(roman, limit = 9) {
    if (!roman) return [];
    if (!dictionary && has(demoWords, roman)) return demoWords[roman];
    const key = roman.toLowerCase();
    const picked = picks[roman] ?? {};
    const best = new Map();
    const add = (word, frequency, isExact) => {
      const uses = picked[word] ?? 0;
      const score = frequency + 100000 * uses;
      const seen = best.get(word);
      best.set(word, {
        word,
        score: Math.max(score, seen?.score ?? 0),
        exact: isExact || uses > 0 || Boolean(seen?.exact),
      });
    };
    if (dictionary) for (const [r, word, frequency] of lookup(key)) add(word, frequency, r === key);
    for (const word of Object.keys(picked)) if (!best.has(word)) add(word, 0, false);

    const ranked = [...best.values()].sort(
      (a, b) => b.exact - a.exact || b.score - a.score || (a.word < b.word ? -1 : 1),
    );
    const rules = transliterate(roman).filter((word) => word !== roman && !best.has(word));
    const reserve = Math.min(rules.length, roman !== key ? 2 : 1);
    const exactCount = ranked.filter((entry) => entry.exact).length;
    const keep = Math.max(Math.min(exactCount, limit), limit - reserve);
    return ranked.slice(0, keep).map((entry) => entry.word).concat(rules).slice(0, limit);
  }

  const DIGITS = "०१२३४५६७८९";
  const graphemes = (text) =>
    Array.from(new Intl.Segmenter("ne", { granularity: "grapheme" }).segment(text), (s) => s.segment);

  // A simplified Composer.swift: committed text plus the word being typed.
  class Composer {
    constructor(onChange) {
      this.onChange = onChange;
      this.start("");
    }

    start(text) {
      this.text = text;
      this.endWord();
    }

    endWord() {
      this.roman = "";
      this.candidates = [];
      this.selected = 0;
    }

    refresh() {
      this.candidates = candidates(this.roman);
      this.selected = 0;
      this.onChange(this);
    }

    type(text) {
      this.text += text;
      this.onChange(this);
    }

    commit(index = this.selected, tail = "") {
      const word = this.candidates[index] ?? this.roman;
      if (this.candidates.length) {
        const picked = (picks[this.roman] ??= {});
        picked[word] = (picked[word] ?? 0) + 1;
      }
      this.endWord();
      this.type(word + tail);
    }

    /** Handles one key. Returns false when the key means nothing here. */
    key(key, shift = false) {
      return this.roman ? this.keyInWord(key, shift) : this.keyBetweenWords(key);
    }

    keyInWord(key, shift) {
      const count = this.candidates.length;
      if (key === " ") this.commit(this.selected, " ");
      else if (key === "Tab") this.commit(0);
      else if (key === "Enter") {
        if (shift) this.candidates = [];
        this.commit();
      } else if (key === "Escape") {
        this.endWord();
        this.onChange(this);
      } else if (key === "ArrowDown" || key === "ArrowUp") {
        if (count) this.selected = (this.selected + (key === "ArrowDown" ? 1 : count - 1)) % count;
        this.onChange(this);
      } else if (key === "Backspace") {
        this.roman = this.roman.slice(0, -1);
        this.refresh();
      } else if (/^[1-9]$/.test(key)) {
        if (Number(key) <= count) this.commit(Number(key) - 1);
      } else if (/^[a-zA-Z\\*]$/.test(key)) {
        this.roman += key;
        this.refresh();
      } else if (key.length === 1) {
        this.commit();
        return this.keyBetweenWords(key);
      } else return false;
      return true;
    }

    keyBetweenWords(key) {
      if (key === "Backspace") {
        this.text = graphemes(this.text).slice(0, -1).join("");
        this.onChange(this);
      } else if (/^[a-zA-Z]$/.test(key)) {
        this.roman = key;
        this.refresh();
      } else if (/^[0-9]$/.test(key)) this.type(DIGITS[key]);
      else if (key === "." || key === "|") {
        this.text = this.text.trimEnd();
        this.type(key === "." && /[०-९]$/.test(this.text) ? "." : "।");
      } else if (key === " ") {
        if (this.text && !this.text.endsWith(" ")) this.type(" ");
      } else if (key.length === 1) this.type(key);
      else return false;
      return true;
    }

    /** English mode: what Caps Lock does. */
    keyInEnglish(key) {
      if (this.roman) this.commit();
      this.type(key);
    }
  }

  return {
    candidates,
    graphemes,
    loadDictionary,
    Composer,
    useDemoWords: (words) => (demoWords = words),
  };
})();
