const maxResults = 8;
const contextBefore = 60;
const contextAfter = 120;
const steps = { ArrowDown: 1, ArrowUp: -1 };

function prepare(entries) {
  return entries.map((entry) => ({
    ...entry,
    label: [entry.title, entry.heading].join(" ").toLowerCase(),
    haystack: [entry.title, entry.heading, entry.text].join(" ").toLowerCase(),
  }));
}

function termsOf(query) {
  return query.toLowerCase().split(/\s+/u).filter(Boolean);
}

function labelHits(entry, terms) {
  return terms.filter((term) => entry.label.includes(term)).length;
}

function find(entries, terms) {
  return entries
    .filter((entry) => terms.every((term) => entry.haystack.includes(term)))
    .toSorted((left, right) => labelHits(right, terms) - labelHits(left, terms));
}

function snippet(text, terms) {
  const lower = text.toLowerCase();
  const at = terms.map((term) => lower.indexOf(term)).find((index) => index >= 0) ?? 0;
  const start = Math.max(0, at - contextBefore);
  const end = Math.min(text.length, at + contextAfter);
  const lead = start > 0 ? "…" : "";
  const tail = end < text.length ? "…" : "";
  return `${lead}${text.slice(start, end).trim()}${tail}`;
}

function statusOf(entries, found) {
  if (!entries) {
    return "Search is unavailable";
  }
  if (found.length === 0) {
    return "No results";
  }
  return found.length === 1 ? "1 result" : `${found.length} results`;
}

function element(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

function labels(entry) {
  if (entry.heading) {
    return [
      element("small", { textContent: entry.title }),
      element("b", { textContent: entry.heading }),
    ];
  }
  return [element("b", { textContent: entry.title })];
}

function resultItem(entry, terms) {
  const text = element("span", { textContent: snippet(entry.text, terms) });
  return element("li", {}, element("a", { href: entry.url }, ...labels(entry), text));
}

function notice(text) {
  return element("li", { className: "search-none", textContent: text });
}

function searchBox({ root, loadEntries }) {
  const input = root.querySelector("input");
  const status = root.querySelector(".search-status");
  const results = root.querySelector(".search-results");
  let loaded = null;

  function loadIndex() {
    loaded ??= loadEntries()
      .then((entries) => entries && prepare(entries))
      .catch(() => null);
    return loaded;
  }

  function close() {
    results.hidden = true;
    results.replaceChildren();
    status.textContent = "";
  }

  async function show() {
    const entries = await loadIndex();
    const terms = termsOf(input.value);
    if (terms.length === 0 || !root.contains(document.activeElement)) {
      close();
      return;
    }

    const found = entries ? find(entries, terms) : [];
    const message = statusOf(entries, found);
    const items =
      found.length > 0
        ? found.slice(0, maxResults).map((entry) => resultItem(entry, terms))
        : [notice(message)];
    results.replaceChildren(...items);
    status.textContent = message;
    results.hidden = false;
  }

  function links() {
    return [...results.querySelectorAll("a")];
  }

  function move(step) {
    const all = links();
    const next = all.indexOf(document.activeElement) + step;
    const target = next < 0 ? input : all[Math.min(next, all.length - 1)];
    target?.focus();
  }

  function onKeydown(event) {
    const step = steps[event.key];
    if (step) {
      event.preventDefault();
      move(step);
    } else if (event.key === "Escape") {
      close();
      input.focus();
    } else if (event.key === "Enter" && event.target === input) {
      links().at(0)?.click();
    }
  }

  root.addEventListener("keydown", onKeydown);
  // Keeps focus in the box on a click, so focusout doesn't close the results before the click lands.
  results.addEventListener("mousedown", (event) => event.preventDefault());
  results.addEventListener("click", (event) => {
    if (event.target.closest("a")) {
      close();
    }
  });
  root.addEventListener("focusout", (event) => {
    if (!root.contains(event.relatedTarget)) {
      close();
    }
  });
  input.addEventListener("input", show);
}

async function fetchEntries(url) {
  const response = await fetch(url);
  return response.ok ? response.json() : null;
}

const box = document.querySelector(".search");
searchBox({ root: box, loadEntries: () => fetchEntries(box.dataset.index) });
box.hidden = false;
