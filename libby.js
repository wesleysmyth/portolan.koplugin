// Reads the timeline that the library app Libby exports, as a spreadsheet or as data. Libby knows what was borrowed, not what was read.
import { firstOf, parseCsv } from "./lists.js";

const DAY = 864e5, MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], words = (v) => (typeof v === "string" ? v.trim() : "");

function entriesOf(text) { // null if it is another file
  if (/^\s*\{/.test(text)) {
    let list;
    try { list = JSON.parse(text).timeline; } catch { return null; }
    return Array.isArray(list) ? list.map((e) => ({ title: words(e?.title?.text), author: words(e?.author), when: e?.timestamp, activity: e?.activity, details: words(e?.details), format: e?.cover?.format })) : null;
  }
  const [head = [], ...rows] = parseCsv(text), names = head.map((h) => h.trim().toLowerCase());
  const [title, author, when, activity, details] = ["title", "author", "timestamp", "activity", "details"].map((n) => names.indexOf(n));
  if (title < 0 || when < 0 || activity < 0) return null;
  return rows.map((r) => ({ title: words(r[title]), author: words(r[author]), when: words(r[when]), activity: words(r[activity]), details: words(r[details]) }));
}

// Libby writes "March 01, 2024 18:22" and says no time zone, Excel makes "03/01/24 18:22" of it, the data export has milliseconds.
function timeOf(when) {
  if (typeof when === "number") return when;
  const m = /^([a-z]{3})[a-z]* (\d{1,2}), (\d{4})/i.exec(when), n = /^(\d{1,2})\/(\d{1,2})\/(\d{4}|\d\d)\b/.exec(when), [, hour = 12, minute = 0] = / (\d{1,2}):(\d\d)/.exec(when) || [];
  if (m && MONTHS.includes(m[1].toLowerCase())) return new Date(+m[3], MONTHS.indexOf(m[1].toLowerCase()), +m[2], +hour, +minute).getTime();
  if (n) return new Date(n[3] % 100 + 2000, (n[1] > 12 ? n[2] : n[1]) - 1, +(n[1] > 12 ? n[1] : n[2]), +hour, +minute).getTime();
  return /^\d{4}-/.test(when) ? Date.parse(when.replace(" ", "T").replace(/T(\d):/, "T0$1:")) : NaN;
}

// Returns { years: Map(year -> books in the order of reading), undated }, or null if this is no timeline of Libby.
export function booksFromLibby(text, now) {
  const entries = entriesOf(text), loans = new Map(), years = new Map();
  if (!entries) return null;
  const events = entries.filter((e) => e.title && e.format !== "magazine" && ["Borrowed", "Renewed", "Returned"].includes(e.activity))
    .map((e) => ({ ...e, author: firstOf(e.author), at: timeOf(e.when) })).map((e) => ({ ...e, key: `${e.title}\n${e.author}`.toLowerCase() }));
  const dated = events.filter((e) => e.at > 0).sort((a, b) => a.at - b.at || (a.activity === "Returned") - (b.activity === "Returned"));
  for (const { key, title, author, at, activity, details } of dated) {
    if (!loans.has(key)) loans.set(key, { title, author, end: 0 });
    // Without a "Returned" the loan ended by itself when its days were over. A renewal counts from the day of renewing.
    loans.get(key).end = at + (activity === "Returned" ? 0 : parseInt(details, 10) || 0) * DAY;
  }
  for (const { title, author, end } of [...loans.values()].sort((a, b) => a.end - b.end)) {
    const year = String(new Date(Math.min(end, now)).getFullYear());
    if (!years.has(year)) years.set(year, []);
    years.get(year).push({ title, author, pages: 0, status: end > now ? "reading" : "complete" });
  }
  const undated = new Map(events.filter((e) => !loans.has(e.key)).map(({ key, title, author }) => [key, { title, author, pages: 0, status: "complete" }]));
  return { years, undated: [...undated.values()] };
}
