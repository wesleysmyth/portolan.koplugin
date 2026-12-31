// Reads the lists that book sites export, and packs a list into a link. Nothing in here talks to a server.
import { kindOf } from "./kinds.js";

export function parseCsv(text) {
  text = text.replace(/^\uFEFF/, "");
  const head = text.slice(0, text.search(/[\r\n]|$/)), count = (c) => head.split(c).length;
  const comma = [",", ";", "\t"].sort((a, b) => count(b) - count(a))[0], rows = [];
  let row = [], field = "", quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) { if (c !== '"') field += c; else if (text[i + 1] === '"') { field += c; i++; } else quoted = false; }
    else if (c === '"' && field === "") quoted = true;
    else if (c === comma) { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") { if (c === "\r" && text[i + 1] === "\n") i++; row.push(field); rows.push(row); row = []; field = ""; }
    else field += c;
  }
  if (field !== "" || row.length) { row.push(field); rows.push(row); }
  return rows.filter((r) => r.some((f) => f.trim() !== ""));
}

// Most sites write UTF-8. A list that was saved again in Excel has the older Windows letters, or UTF-16.
export function textOf(bytes) {
  if (bytes[0] === 0xff && bytes[1] === 0xfe) return new TextDecoder("utf-16le").decode(bytes);
  if (bytes[0] === 123) return new TextDecoder().decode(bytes); // "{": such files are always UTF-8, even with a broken letter in them
  try { return new TextDecoder("utf-8", { fatal: true }).decode(bytes); } catch { return new TextDecoder("windows-1252").decode(bytes); }
}

const COLUMNS = { // the names that book sites and apps give them, best first; underscores count as spaces
  title: ["title", "book title", "book"], author: ["author", "authors", "primary author", "author name", "author(s)", "author text"],
  pages: ["number of pages", "pages", "page count", "num pages", "pagecount"],
  date: ["date read", "last date read", "date finished", "finished", "finished on", "finish date", "end date", "read date", "dates read", "stopped date", "readings"],
  status: ["exclusive shelf", "read status", "status", "shelf", "reading status"], genres: ["genres", "genre"], shelves: ["bookshelves", "tags"], subjects: ["subjects"], added: ["date added", "added"], stopped: ["stopped date"], deleted: ["deleted"],
};
const GAVE_UP = /^(did.?not.?finish(ed)?|dnf|abandoned|gave.?up|given.?up|unfinished|stopped(.?reading)?)$/i; // a whole shelf name: "unfinished-tales" is something else

export function dateOf(text) { // a number that sorts, or 0. Of several dates the last one counts
  let best = 0;
  for (const m of (text || "").matchAll(/(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})|(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})/g))
    best = Math.max(best, m[1] ? m[1] * 10000 + m[2] * 100 + +m[3] : m[6] * 10000 + (m[4] > 12 ? m[5] * 100 + +m[4] : m[4] * 100 + +m[5]));
  return best || (/^\s*\d{4}\s*$/.test(text || "") ? +text * 10000 : 0);
}

export const firstOf = (authors) => authors.split(/,(?! (?:jr|sr|ph))|;/i)[0].replace(/\s+/g, " ").trim();

// Returns { years: Map(year -> books in the order of reading), undated: finished books without a day, in the order of adding }
// or throws an Error made for reading. Goodreads loses days that the reader has set, sometimes those of whole years.
export function booksFrom(text, thisYear) {
  const [head, ...rows] = parseCsv(text);
  const names = (head || []).map((h) => h.trim().toLowerCase().replaceAll("_", " ")), at = {};
  for (const [key, known] of Object.entries(COLUMNS)) at[key] = names.indexOf(known.find((k) => names.includes(k)));
  const dates = COLUMNS.date.map((k) => names.indexOf(k)).filter((i) => i >= 0);
  if (at.title < 0) throw new Error("This file has no column called “Title”. Is it the file that your book site or app exports, or statistics.sqlite3 from KOReader?");
  if (at.date < 0 && at.status < 0) throw new Error("This file doesn’t say when the books were read, so they can’t be sorted into years.");
  const years = new Map(), get = (row, key) => (at[key] < 0 ? "" : (row[at[key]] || "").trim());
  const found = [], undated = [];
  for (const row of rows) {
    const title = get(row, "title"), shelf = get(row, "status").toLowerCase(), date = dates.reduce((found, i) => found || dateOf(row[i]), 0);
    if (!title || get(row, "deleted").toLowerCase() === "true") continue;
    const stopped = dateOf(get(row, "stopped")) > 0 && !dateOf(get(row, "date"));
    const status = stopped || [shelf, ...get(row, "shelves").split(",")].some((s) => GAVE_UP.test(s.trim())) ? "abandoned" : /current|reading now|^reading|in.progress/.test(shelf) ? "reading" : /^(to|want|plan|up next|paused|wish)/.test(shelf) ? "" : "complete";
    if (!status) continue;
    const author = names[at.author] === "primary author" ? get(row, "author").replace(/^([^,]+), (.+)$/, "$2 $1") : get(row, "author"); // LibraryThing turns them round
    const lines = (key) => get(row, key).replace(/,|\|{5}/g, "\n"); // each genre, shelf or tag is one keyword. Openreads puts five bars between them
    const kind = kindOf(lines("genres"), lines("shelves"), get(row, "subjects").replaceAll("|", "\n").replaceAll(" > ", " -- ")); // LibraryThing's headings from libraries have commas in them
    const book = { title, author: firstOf(author), pages: Math.min(MOST, parseInt(get(row, "pages").replace(/[ ,.]/g, ""), 10) || 0), status, ...(kind && { kind }) };
    if (status === "reading" || date) found.push({ ...book, date: status === "reading" ? thisYear * 10000 + 9999 : date }); else undated.push({ ...book, date: dateOf(get(row, "added")) });
  }
  for (const list of [found, undated]) list.sort((a, b) => a.date - b.date);
  for (const { date, ...book } of found) { const year = String(Math.floor(date / 10000)); if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated: undated.map(({ date, ...book }) => book) };
}

// The year to show first: the newest one that has more than a start.
export function frontYear(years) {
  const all = [...years.keys()].sort().reverse(), read = (y) => years.get(y).filter((b) => b.on || b.status !== "reading").length;
  return all.find((y) => read(y) >= 3) || all.find((y) => read(y) > 0) || all[0];
}

// Where dates are lost, whole years may be missing. So all from the oldest one on can be chosen, at least five and at most 31.
export function fillYears(years, thisYear) {
  const oldest = Math.min(thisYear - 4, ...[...years.keys()].map(Number).filter((y) => y > 0)), all = new Map(years);
  for (let y = Math.max(oldest, thisYear - 30); y <= thisYear; y++) if (!all.has(String(y))) all.set(String(y), []);
  return all;
}

// The same books with each author's together. Every group lies where its last book was, so the voyage ends at the same book.
function byAuthor(books) {
  const kind = (b) => b.author || b, last = new Map(books.map((b, i) => [kind(b), i]));
  return [...books].sort((a, b) => last.get(kind(a)) - last.get(kind(b))); // books of one author stay in the order of reading
}

// What the drawing wants. Books without a page count get the usual one of the list. From KOReader come also the days a book was read on (`on`) and
// the share read; a chart from a link has only the number of days, for each book and for all together (`total`). With `kinds` the books keep their kind, for the emblems.
// With `flag` it marks the finished books, and a cross the others.
export function sheetOf(year, books, total = null, together = false, route = false, kinds = false, flag = false) {
  const known = books.map((b) => b.pages).filter((p) => p > 0).sort((a, b) => a - b), usual = known[known.length >> 1] || 300;
  const last = books.findLastIndex((b) => b.status === "reading"), on = books.every((b) => b.on) ? [...new Set(books.flatMap((b) => b.on))] : null;
  const list = books.map((b, i) => ({ title: b.title, author: b.author, pages: b.pages || usual, status: b.status === "paused" ? "reading" : b.status,
    read: b.status === "complete" ? 1 : b.read ?? (b.status === "abandoned" ? 0.2 : 0.5), days: b.on ? b.on.length : b.days || 0, current: i === last,
    ...(kinds && b.kind && { kind: b.kind }) }));
  const pages = known.length === books.length ? list.reduce((sum, b) => sum + Math.floor(b.pages * b.read + 0.5), 0) : null, newest = on && Math.floor(Math.max(0, ...on) / 10000);
  return { year, books: together ? byAuthor(list) : list, together, part: 1, parts: 1, pages, days: on ? on.filter((d) => Math.floor(d / 10000) === newest).length : total, ...(route && { route: list }), ...(flag && { flagWhenDone: true }) };
}

const STATUS = ["complete", "reading", "abandoned", "paused"], MOST = 99999; // links depend on this order
const KIND = ["crime", "space", "magic", "horror", "love", "adventure", "history", "war", "travel", "western",
  "children", "humour", "poetry", "lives", "art", "nature", "science", "technology", "thought", "society"]; // links depend on this order, too: new kinds go to the end
export async function through(bytes, stream) { return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(stream)).arrayBuffer()); }
export async function pack(year, books, together = false, route = false, kinds = false, flag = false) {
  const { days, books: drawn } = sheetOf(year, books); // which days those were stays here
  const list = books.map((b, i) => {
    const entry = [b.title, b.author, b.pages, STATUS.indexOf(b.status)], kind = kinds ? KIND.indexOf(b.kind) : -1;
    if (b.on || b.read != null || kind >= 0) entry.push(b.on ? drawn[i].days : null, b.read ?? null);
    if (kind >= 0) entry.push(kind);
    return entry;
  });
  const head = flag ? [year, days, +together, +route, +kinds, 1] : kinds ? [year, days, +together, +route, 1] : route ? [year, days, +together, 1] : together ? [year, days, 1] : days === null ? year : [year, days];
  const bytes = await through(new TextEncoder().encode(JSON.stringify([head, ...list])), new CompressionStream("deflate-raw"));
  let text = "";
  for (const b of bytes) text += String.fromCharCode(b);
  return btoa(text).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}
export async function unpack(text) { // from a link, so anything may be in it
  if (text.length > 60000) throw new Error("too long"); // 400 books need less than half of that
  const bytes = Uint8Array.from(atob(text.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0));
  const [head, ...books] = JSON.parse(new TextDecoder().decode(await through(bytes, new DecompressionStream("deflate-raw")))), [year, days, together, route, kinds, flag] = [head].flat();
  const chart = clean(year, books.map(([title, author, pages, status, days, read, kind]) => ({ title, author, pages, status: STATUS[status], days, read, kind: KIND[kind] })));
  return { ...chart, ...(days != null && { days: whole(days) }), ...(together && { together: true }), ...(route && { route: true }), ...(kinds && { kinds: true }), ...(flag && { flag: true }) };
}
const whole = (v) => Math.max(0, Math.min(MOST, Math.floor(+v) || 0));
export function clean(year, books, most = 400) { // lists from links and from an older version of this page
  const words = (v, most) => String(v ?? "").slice(0, most);
  return { year: words(year, 14), books: books.slice(-most).map((b) => ({ title: words(b.title, 300), author: words(b.author, 120), pages: whole(b.pages), status: STATUS.includes(b.status) ? b.status : "complete",
    ...(b.on ? { on: [b.on].flat().filter((d) => Number.isInteger(d) && d > 0 && d < 1e8) } : b.days != null && { days: whole(b.days) }), ...(b.read != null && { read: Math.max(0, Math.min(1, +b.read || 0)) }), ...(KIND.includes(b.kind) && { kind: b.kind }) })).filter((b) => b.title) };
}
// Puts the years that a reader knows into a list that is already there. Both are { years: Map(year -> books), undated }, `sent` holds the years as this reader gave them last time.
// Returns the same with `clash`: the years in which something would be lost that was made by hand or came from somewhere else
const inside = (books) => clean("", books || [], 5000).books.map((b) => JSON.stringify(b)).sort().join("\n");
export const same = (some, others) => inside(some) === inside(others);
export function join(mine, found, sent = new Map()) {
  const cut = (a, b) => a.title.startsWith(b.title) || b.title.startsWith(a.title); // the app does that when a year gets too long for its code
  const older = (old, now) => old.every((b) => now.some((n) => n.on?.[0] === b.on?.[0] && cut(n, b))); // a reader forgets no book and no first day, so one that is missing means another reader
  const clash = [...found.years].filter(([year, now]) => { const old = mine.years.get(year); return !same(old, []) && !same(old, now) && !(same(old, sent.get(year)) && older(old, now)); }).map(([year]) => year);
  const known = new Set(found.undated.map((b) => b.title + "\n" + b.author));
  return { clash, years: new Map([...mine.years, ...found.years]), undated: [...mine.undated.filter((b) => !known.has(b.title + "\n" + b.author)), ...found.undated] };
}
