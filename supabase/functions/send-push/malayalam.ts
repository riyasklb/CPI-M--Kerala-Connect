// Malayalam for phone notifications.
//
// The same work as lib/l10n/ml_notices.dart and ml_endings.dart in the app,
// for a phone whose app is in Malayalam. The lists come from those files:
// malayalam_data.ts is written by tools/push_malayalam/build.py. Change the
// rules in both places.

import { D } from "./malayalam_data.ts";

type Dict = Record<string, string>;
const get = (d: Dict, k: string): string | undefined => Object.hasOwn(d, k) ? d[k] : undefined;
const alt = (d: Dict) => Object.keys(d).join("|");
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\\/]/g, "\\$&");

// ------------------------------------------------------------------ endings

function newLetters(s: string): string {
  return s
    .replaceAll("ന്\u200D", "ൻ").replaceAll("ര്\u200D", "ർ").replaceAll("റ്\u200D", "ർ")
    .replaceAll("ല്\u200D", "ൽ").replaceAll("ള്\u200D", "ൾ").replaceAll("ണ്\u200D", "ൺ")
    .replace(/[\u200C\u200D]+$/, "");
}

const re = Object.fromEntries(Object.entries(D.endingRules).map(([k, v]) => [k, new RegExp(v)]));
const manyR = (w: string) => re.manyRe.test(w) && !w.endsWith("കുമാർ") && !w.endsWith("സർക്കാർ");
const softR = (w: string) =>
  manyR(w) || w.endsWith("സർക്കാർ") || (w.endsWith("ൂർ") && !re.personUr.test(w));

export function joinEnding(word: string, ending: string): string {
  const w = newLetters(word.trimEnd());
  const fixed = get(D.fixed, `${w}|${ending}`);
  if (fixed !== undefined) return fixed;
  const date = w.match(new RegExp(`^([\u0D00-\u0D7F]+, )?(\\d{1,2}) (${alt(D.fullMonth)})(?: (\\d{4}))?$`));
  if (date) {
    const year = date[4] === undefined ? "" : `${date[4]} `;
    return `${date[1] ?? ""}${year}${D.fullMonth[date[3]]} ${date[2]}-${ending}`;
  }
  if (!w || !/[\u0D02\u0D05-\u0D39\u0D3E-\u0D4D\u0D7A-\u0D7F]$/.test(w)) return `${w}-${ending}`;
  const last = w.split(/[ .,/\-]+/).at(-1)!;
  if (D.letterNames.includes(last)) return `${w}-${ending}`;
  return join(w, last, ending) ?? `${w}-${ending}`;
}

function join(w: string, last: string, ending: string): string | null {
  const cut = w.slice(0, -1);
  const c = w.slice(-1);
  let end: "m" | "virama" | "n" | "r" | "l" | "u" | "front" | "open";
  let stem: string;
  if (c === "ം") {
    if (/[ിീാ]$/.test(cut)) [end, stem] = ["virama", cut + "മ"];
    else [end, stem] = ["m", cut];
  } else if (c === "്") {
    [end, stem] = ["virama", cut.endsWith("ിത") ? cut + "്ത" : cut];
  } else if (get(D.chillu, c)) {
    end = c === "ൻ" ? "n" : c === "ർ" ? "r" : "l";
    stem = cut + (c === "ർ" && softR(last) ? "ര" : D.chillu[c]);
  } else if ("ുൂൗഉഊ".includes(c)) [end, stem] = ["u", w + "വ"];
  else if ("ിീൈഇഈഐ".includes(c)) [end, stem] = ["front", w + "യ"];
  else [end, stem] = ["open", w + "യ"];

  const many = (end === "r" && manyR(last)) || (end === "l" && re.manyL.test(last));
  const ayi = end === "virama" && stem.endsWith("യ");
  const vowel = end === "front" || end === "open";

  if (ending.startsWith("ന്റെ")) {
    const rest = ending.slice("ന്റെ".length);
    if (many) return stem + "ുടെ" + rest;
    if (ayi) return stem + "ിയുടെ" + rest;
    if (end === "m") return stem + "ത്തിന്റെ" + rest;
    if (end === "n") return cut + "ന്റെ" + rest;
    return stem + (vowel ? "ുടെ" : "ിന്റെ") + rest;
  }
  if (ending.startsWith("നെ")) {
    const rest = ending.slice("നെ".length);
    if (many) return stem + "െ" + rest;
    if (ayi) return stem + "ിയെ" + rest;
    if (end === "m") return stem + "ത്തെ" + rest;
    return stem + (end === "n" || vowel ? "െ" : "ിനെ") + rest;
  }
  if (ending.startsWith("ന")) {
    const rest = ending.slice(1);
    if (many) return w + "ക്ക" + rest;
    if (ayi) return stem + "ിക്ക" + rest;
    if (end === "m") return stem + "ത്തിന" + rest;
    if (end === "n") return cut + "ന" + rest;
    if (end === "front") return w + "ക്ക" + rest;
    if (end === "open") return w + "യ്ക്ക" + rest;
    return stem + "ിന" + rest;
  }
  if (ending.startsWith("ൽ") || ending.startsWith("ല")) {
    const rest = ending.slice(1);
    const short = end === "m" && re.placeM.test(last)
      ? stem + "ത്ത"
      : re.placeT.test(last) && !re.placeTi.test(last)
      ? stem + "്ട"
      : null;
    if (short !== null) {
      if (ending.startsWith("ല")) return short + rest;
      return rest.startsWith(" നിന്ന") ? short + "ു" + rest.trimStart() : short + "്" + rest;
    }
    if (end === "m") return stem + "ത്തി" + ending;
    if (re.placeTi.test(last)) return stem + "്ടി" + ending;
    return stem + "ി" + ending;
  }
  if (ending.startsWith("ഉം")) return stem + (end === "m" ? "വും" : "ും") + ending.slice("ഉം".length);
  if (ending === "മായി") return stem + (end === "m" ? "വുമായി" : "ുമായി");
  return null;
}

// ------------------------------------------------------------------ notices

const unitWords = alt(D.units);
const SLOT = /\{([a-z#]\d?)\}/g;

function shape(slot: string): string {
  switch (slot[0]) {
    case "#": return "(\\d[\\d,]*)";
    case "m": return `(${alt(D.months)})`;
    case "d": return `(\\d{1,2} (?:${alt(D.shortMonths)}))`;
    case "u": return `((?:[A-Z][^ ,:]* ){0,6}(?:${unitWords}))`;
    case "n": return "([^:]+?)";
    default: return "([\\s\\S]+)";
  }
}

const patterns = Object.entries(D.patterns).map(([key, target]) => {
  const slots = [...key.matchAll(SLOT)].map((m) => m[1]);
  let source = "", from = 0;
  for (const m of key.matchAll(SLOT)) {
    source += escape(key.slice(from, m.index)) + shape(m[1]);
    from = m.index! + m[0].length;
  }
  return { regex: new RegExp(`^${source + escape(key.slice(from))}$`), slots, target };
});

/** One line of a notification, its title or its text, in Malayalam. */
export function noticeInMalayalam(s: string): string {
  const exact = get(D.exact, s);
  if (exact !== undefined) return exact;
  for (const p of patterns) {
    const m = s.match(p.regex);
    if (!m) continue;
    const values: Dict = {};
    p.slots.forEach((slot, i) => values[slot] = value(slot, m[i + 1]));
    return p.target.replace(
      /\{([a-z#]\d?)\}(?:-((?:ൽ നിന്ന)?[\u0D00-\u0D7F]+))?/g,
      (_, slot, ending) => ending ? joinEnding(values[slot], ending) : values[slot],
    );
  }
  for (const dot of [" · ", " — "]) {
    if (s.includes(dot)) return s.split(dot).map(noticeInMalayalam).join(dot);
  }
  return when(s) ?? names(s) ?? s;
}

function value(slot: string, v: string): string {
  switch (slot[0]) {
    case "t": return get(D.exact, v) ?? v;
    case "x": return noticeInMalayalam(v);
    case "m": return D.months[v];
    case "d": return day(v);
    case "u":
    case "n": return names(v) ?? v;
    default: return v;
  }
}

function day(v: string): string {
  const [d, m] = v.split(" ");
  return `${parseInt(d, 10)} ${D.shortMonths[m]}`;
}

const whenRe = new RegExp(
  `^(now )?(?:(${alt(D.days)}) (\\d{1,2} (?:${alt(D.shortMonths)})), )?(\\d{2}):(\\d{2}) (AM|PM)$`,
);

function when(s: string): string | null {
  const m = s.match(whenRe);
  if (!m) return null;
  const hour = parseInt(m[4], 10);
  const h = hour % 12 + (m[6] === "PM" ? 12 : 0);
  const part = h < 4 ? "രാത്രി" : h < 12 ? "രാവിലെ" : h < 16 ? "ഉച്ചയ്ക്ക്" : h < 19 ? "വൈകിട്ട്" : "രാത്രി";
  const on = m[2] === undefined ? "" : `${D.days[m[2]]}, ${day(m[3])}, `;
  return `${m[1] === undefined ? "" : "പുതിയ സമയം: "}${on}${part} ${hour}:${m[5]}`;
}

const unitRe = new RegExp(`^(?:(DYFI|SFI) )?(?:((?:[A-Z][^ ,:]*)(?: [A-Z][^ ,:]*){0,4}) )?(${unitWords})$`);

function names(s: string): string | null {
  if (s.includes(", ")) {
    const parts = s.split(", ").map(names);
    return parts.includes(null) ? null : parts.join(", ");
  }
  if (s === "Kerala State Committee") return "കേരള സംസ്ഥാന കമ്മിറ്റി";
  const u = s.match(unitRe);
  if (u) {
    const place = u[2] === undefined ? undefined : u[2] === "Kerala" ? "കേരള" : words(u[2]) ?? u[2];
    return [u[1], place, D.units[u[3]]].filter((x) => x !== undefined).join(" ");
  }
  return words(s);
}

function words(s: string): string | null {
  const all = s.split(" ");
  const out: string[] = [];
  for (const w of all) {
    let t = get(D.words, w);
    if (t === undefined && all.length > 1 && w.length === 1) t = get(D.words, `${w}.`)?.slice(0, -1);
    if (t === undefined) return null;
    out.push(t);
  }
  return out.join(" ");
}
