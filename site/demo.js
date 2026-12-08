// The landing page's live parts: the five places to type, and the small demos
// in the feature tiles.
"use strict";

// The demo's suggestions before the dictionary loads. They are what the app
// suggests for each prefix, so refresh them if the dictionary changes a lot.
Sajilo.useDemoWords({
  m: ["म", "मंगलबार", "मंसिर", "मन", "मम"],
  mo: ["मम", "मोबाइल", "मोमो", "मोडल", "मोटो"],
  mom: ["मम", "मोमो", "मोमिला", "मोम", "मों"],
  momo: ["मम", "मोमो"],
  p: ["पचास", "पढ्नु", "पढ्ने", "पन्ध्र", "पर्सि"],
  pa: ["पचास", "पढ्नु", "पढ्ने", "पन्ध्र", "पर्सि"],
  pas: ["पश्चिमाञ्चल", "पश्चिममा", "पश्चात्", "पशुपति", "पश्चिमबाट"],
  pasa: ["पसल", "पसलहरू", "पसलमा", "पसलहरूमा", "पासाको"],
  pasal: ["पसल", "पसलहरू", "पसलमा", "पसलहरूमा", "पसलको"],
  d: ["ढिलो", "दस", "दाइ", "दाल", "दिउसो"],
  du: ["डू", "दुई", "दूध", "दुवै", "दूरसञ्चार"],
  dud: ["दूध", "दुध", "दुधकोशी", "दूधमा", "दुधौली"],
  dudh: ["दूध", "दुध", "दुधकोशी", "दूधमा", "दुधौली"],
  c: ["यस", "क्षमा", "क्षेत्र", "चार", "चालीस"],
  ch: ["क्षमा", "क्षेत्र", "चार", "चालीस", "चिउरा"],
  chi: ["चिउरा", "चिटो", "चितवन", "चिनी", "चिया"],
  chin: ["चीन", "छिन्", "चिनी", "चिनिन्छ", "चिनिने"],
  chini: ["चिनी", "चिनिन्छ", "चिनिने", "चिनिन्थ्यो", "चिनिन्छन्"],
  chiy: ["चिया", "चियाको", "चियाबारी", "चियो", "चियाखेती"],
  chiya: ["चिया", "चियाको", "चियाबारी", "चियाखेती", "चिय"],
  b: ["बस्छ", "बस्छु", "बस्नु", "बहिनी", "बाट"],
  bh: ["भए", "भएन", "भक्तपुर", "भदौ", "भने"],
  bho: ["भोलि", "भोजपुर", "भोट", "भोलिपल्ट", "भोक"],
  bhol: ["भोल", "भोलि", "भोलिपल्ट", "भोल्टेज", "भोल्गा"],
  bholi: ["भोलि", "भोलिपल्ट", "भोलीपल्ट"],
  bhe: ["भेट", "भेट्नु", "भेनेजुएला", "भेट्न", "भेगमा"],
  bhet: ["भेट", "भेट्नु", "भेट्न", "भेटिएको", "भेटिएका"],
  h: ["हजार", "हजुरआमा", "हजुरबा", "हजुरबुवा", "हरियो"],
  ho: ["हो", "होइन", "होइनन्", "होला", "हाउस"],
  hol: ["होला", "होली", "हलिउड", "होलीको", "होम्स"],
  hola: ["होला", "होल"],
  me: ["मेरो", "मिटर", "मीना", "मिडिया", "मेट्नुपर्ने"],
  mer: ["मेरो", "मेरिल", "मर्निङ", "मेरुदण्ड", "मर्च"],
  mero: ["मेरो"],
  de: ["देखि", "देश", "डिसेम्बर", "दिल्ली", "देशको"],
  des: ["देश", "देस", "डेस", "देशको", "देशहरू"],
  desh: ["देश", "देशको", "देशहरू", "देशहरूमा", "देशका"],
  j: ["जनकपुर", "जान", "जानु", "जाने", "जान्छ"],
  ja: ["जनकपुर", "जान", "जानु", "जाने", "जान्छ"],
  jan: ["जनकपुर", "जान", "जानु", "जाने", "जान्छ"],
  janm: ["जन्मिएका", "जन्मेका", "जन्मको", "जन्मिएकी", "जन्मेको"],
  janma: ["जन्मको", "जन्मदिन", "जन्मस्थान", "जन्ममा", "जन्माउने"],
  janmad: ["जन्मदिन", "जन्मदिनको", "जन्मदेखि", "जन्मदाता", "जन्मदिवस"],
  janmadi: ["जन्मदिन", "जन्मदिनको", "जन्मदिवस", "जन्मदिनमा", "जन्मदि"],
  janmadin: ["जन्मदिन", "जन्मदिनको", "जन्मदिनमा", "जन्मदिं", "जन्मादिन"],
});

// The surfaces the demo types in, and what it types.
const SCRIPT = [
  ["search", "momo pasal "],
  ["note", "dudh, chini, chiya "],
  ["chat", "bholi bhet hola "],
  ["doc", "mero desh "],
  ["calendar", "janmadin "],
];

const $ = (selector) => document.querySelector(selector);
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function make(tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (text != null) element.textContent = text;
  return element;
}

const loadDictionary = () => Sajilo.loadDictionary("dictionary.txt");

// ---- The typing stage ----

const stage = $("#stage");
const input = $("#stage-input");
const panel = $("#suggestions");
const surfaces = [...stage.querySelectorAll(".surface")].map((button) => {
  const line = button.querySelector(".surface-text");
  const sample = `${line.textContent} `;
  return { button, line, room: Number(button.dataset.room), sample, text: sample };
});
let active = 0;
let demoRunning = true;

const composer = new Sajilo.Composer(() => {
  surfaces[active].text = composer.text;
  draw();
});

function draw() {
  surfaces.forEach(({ button, line, room, text }, index) => {
    const isActive = index === active;
    button.classList.toggle("is-active", isActive);
    // Keep the end of the line in view.
    const shown = Sajilo.graphemes(isActive ? text : text.trim()).slice(-room).join("");
    line.replaceChildren(shown);
    if (!isActive) return;
    if (composer.roman) line.append(make("span", "surface-roman", composer.roman));
    line.append(make("span", "caret"));
    if (!demoRunning && !text && !composer.roman) {
      const prompt = make("span", "surface-prompt", "Type namaste");
      prompt.lang = "en";
      line.append(prompt);
    }
  });

  panel.hidden = composer.candidates.length === 0;
  if (panel.hidden) return;
  const first = Math.max(0, composer.selected - 4); // scrolls to the highlight
  panel.replaceChildren(
    ...composer.candidates.slice(first, first + 5).map((word, offset) => {
      const index = first + offset;
      const item = make("li", index === composer.selected ? "is-selected" : "");
      item.dataset.index = index;
      item.append(make("small", "", index + 1), word);
      return item;
    }),
  );
  const { line } = surfaces[active];
  const anchor = (line.querySelector(".surface-roman") ?? line).getBoundingClientRect();
  const box = stage.getBoundingClientRect();
  const x = Math.max(0, Math.min(anchor.left - box.left, box.width - panel.offsetWidth));
  panel.style.transform = `translate(${x}px, ${anchor.bottom - box.top + 10}px)`;
}

function writeIn(index) {
  surfaces[active].text ||= surfaces[active].sample; // left empty
  active = index;
  surfaces[index].text = "";
  composer.start("");
  draw();
}

// Not after every key: refreshing moves the highlight back to the first word.
addEventListener("dictionaryload", () => composer.roman && composer.refresh());

/** The visitor takes over: stop the demo and clear the place they type in. */
function takeOver() {
  loadDictionary();
  if (!demoRunning) return;
  demoRunning = false;
  writeIn(active);
}

surfaces.forEach(({ button }, index) =>
  button.addEventListener("click", () => {
    takeOver();
    writeIn(index);
    input.focus({ preventScroll: true });
  }),
);

// Clicking a suggestion picks it, also one that the demo is showing.
panel.addEventListener("mousedown", (event) => event.preventDefault()); // keep the focus
panel.addEventListener("click", (event) => {
  const item = event.target.closest("li");
  if (!item) return;
  demoRunning = false;
  composer.commit(Number(item.dataset.index), " ");
  input.focus({ preventScroll: true });
});

function handleKey(event) {
  if (event.metaKey || event.ctrlKey || event.altKey || event.isComposing) return;
  // Phone keyboards don't say which key was pressed; the input event does.
  if (event.key === "Unidentified" || event.key === "Process") return;
  if (event.key === "Tab" && (event.shiftKey || !composer.roman)) return;
  if (event.key.length > 1 && !/^(Tab|Enter|Escape|Backspace|Arrow(Up|Down))$/.test(event.key)) return;
  takeOver();
  if (event.key.length === 1 && event.getModifierState("CapsLock")) {
    composer.keyInEnglish(event.key);
    event.preventDefault();
  } else if (composer.key(event.key, event.shiftKey) || event.key === "Enter") event.preventDefault();
}

// A character always sits in the field, so a phone's delete key has something
// to delete and fires an input event.
const FILLER = "​";
input.value = FILLER;
input.addEventListener("keydown", handleKey);
input.addEventListener("focus", takeOver);
input.addEventListener("input", () => {
  const typed = input.value;
  input.value = FILLER;
  if (typed === "") composer.key("Backspace");
  for (const key of typed.replace(FILLER, "")) composer.key(key === "\n" ? "Enter" : key);
});

// Typing anywhere while the stage is on screen types in it.
addEventListener("keydown", (event) => {
  if (event.target !== document.body || !/^[a-zA-Z]$/.test(event.key)) return;
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  const { top, bottom } = stage.getBoundingClientRect();
  if (bottom < 0 || top > innerHeight) return;
  input.focus({ preventScroll: true });
  handleKey(event);
});

// Pause the demo while the pointer is over it (WCAG 2.2.2) or it is off screen.
let hovered = false;
stage.addEventListener("pointerenter", () => (hovered = true));
stage.addEventListener("pointerleave", () => (hovered = false));
const paused = () => hovered || document.hidden || stage.getBoundingClientRect().bottom < 0;

/** Waits, then returns false if the visitor took over meanwhile. */
async function beat(ms) {
  await sleep(ms);
  while (demoRunning && paused()) await sleep(200);
  return demoRunning;
}

async function playDemo() {
  if (!(await beat(1400))) return;
  for (let round = 0; round < 3; round++) {
    for (const [place, words] of SCRIPT) {
      const index = surfaces.findIndex(({ button }) => button.classList.contains(`surface-${place}`));
      if (!surfaces[index].button.offsetParent) continue; // hidden on phones
      writeIn(index);
      if (!(await beat(500))) return;
      for (const key of words) {
        if (key === " " && !(await beat(380))) return;
        composer.key(key);
        if (!(await beat(165))) return;
      }
      if (!(await beat(900))) return;
    }
  }
  demoRunning = false;
}

composer.start(surfaces[active].text);
draw();
if (!calm) playDemo();

// ---- Feature tiles ----

const picks = [...document.querySelectorAll(".picks button")];
picks.forEach((chosen) =>
  chosen.addEventListener("click", () =>
    picks.forEach((button) => {
      const first = button === chosen;
      button.classList.toggle("is-first", first);
      button.querySelector("small").textContent = first ? 1 : 2;
      button.querySelector("em").textContent = first ? "First from now on" : "";
    }),
  ),
);

const nameInput = $("#name-input");
const writeName = () => {
  $("#name-output").textContent = nameInput.value
    .split(/\s+/)
    .filter(Boolean)
    .map((word) => Sajilo.candidates(word)[0] ?? word)
    .join(" ");
};
nameInput.addEventListener("focus", () => {
  nameInput.select();
  loadDictionary();
});
nameInput.addEventListener("input", () => {
  writeName();
  loadDictionary().then(writeName);
});

const capsLock = $("#caps-lock");
capsLock.addEventListener("click", () => {
  const on = capsLock.getAttribute("aria-pressed") !== "true";
  capsLock.setAttribute("aria-pressed", on);
  $("#caps-output").textContent = on ? "भोलि meeting छ।" : "भोलि भेट छ।";
});
