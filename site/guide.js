// The guide's contents list: highlights the section being read, and folds
// away on narrow screens.
"use strict";

const toc = document.querySelector(".toc");
const links = [...toc.querySelectorAll("a")];
const sections = links.map((link) => document.getElementById(link.hash.slice(1)));
const narrow = matchMedia("(max-width: 820px)");

const fold = () => (toc.open = !narrow.matches);
narrow.addEventListener("change", fold);
fold();

toc.addEventListener("click", (event) => {
  if (narrow.matches && event.target.closest("a")) toc.open = false;
});

function highlight() {
  const atEnd = innerHeight + scrollY >= document.documentElement.scrollHeight - 4;
  const passed = sections.filter((section) => section.getBoundingClientRect().top < innerHeight * 0.35);
  const current = atEnd ? sections.length - 1 : Math.max(passed.length - 1, 0);
  links.forEach((link, index) => link.classList.toggle("is-current", index === current));
}
addEventListener("scroll", highlight, { passive: true });
highlight();
