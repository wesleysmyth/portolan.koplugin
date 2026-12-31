// Reads the history that CrossPoint, a free system for pocket readers like the Xteink X4, writes since version 2.1.0: a line for each time somebody read.
// https://github.com/crosspoint-reader/crosspoint-reader/blob/2.1.0/src/sync/ReadingSessionLog.h
import { firstOf } from "./lists.js";
import { dayOf, tidy } from "./statistics.js";

export const WORTH_A_MAP = 600; // seconds
const WORTH_A_DAY = 60, FIRST = Date.UTC(2025) / 1000; // seconds. An older day comes from a clock that nobody had set
const PAGES_AN_HOUR = 50, LEAST_SHARE = 0.05, FAR_ENOUGH = 0.9; // the last tenth is often notes and advertising
export const pagesFor = (secs, share) => Math.round(secs / 3600 * PAGES_AN_HOUR / Math.max(LEAST_SHARE, share)); // of the whole book, if somebody read this share of it in this time
const LONGEST = 80; // bytes of a title. What is longer has lost its end

function sessionsIn(text) { // null if it is another file
  const all = text.split("\n").map((line) => { try { return JSON.parse(line); } catch { return null; } }).filter((s) => /^[0-9a-f]{32}$/i.test(s?.doc)); // an empty battery cuts a line off
  return all.length ? all : null;
}

// The day where the reader was. Where nobody has set a zone it writes 0, then the browser knows better.
const dayIn = ({ start, tz }) => (tz ? +new Date((start + tz * 60) * 1000).toISOString().slice(0, 10).replaceAll("-", "") : dayOf(start));

const nameOf = (path) => tidy(path).split("/").at(-1).replace(/\.\w+$/, "").trim();
const plain = (text) => text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
export const writer = (part) => (!part || /\d|^unknown$|\bedition\b/i.test(part) ? "" : firstOf(part.split(" & ")[0].replace(/^(\S+), ([^,]+)$/, "$2 $1"))); // a part of the name of a file, if it can be an author
function authorIn(path, title) { // from "Title - Author" or "Author - Title"
  const parts = nameOf(path).split(" - "), cut = new TextEncoder().encode(title).length > LONGEST - 4, is = (part) => cut ? plain(part).startsWith(plain(title)) : plain(part) === plain(title);
  for (let i = 1; i < parts.length; i++) {
    const [left, right] = [parts.slice(0, i).join(" - "), parts.slice(i).join(" - ")], rest = is(left) ? right : is(right) ? left : "";
    if (writer(rest)) return writer(rest);
  }
  return "";
}

export const sum = (list) => list.reduce((all, s) => all + s.secs, 0);
export function daysOf(all) { // on which somebody read, and didn't only open the book
  const spent = new Map();
  for (const s of all) spent.set(s.day, (spent.get(s.day) || 0) + s.secs);
  return [...spent.keys()].filter((day) => spent.get(day) >= WORTH_A_DAY);
}
export function bookOf(all) { // from sessions in the order of reading. null if there is not enough of them
  const days = daysOf(all), read = all.filter((s) => days.includes(s.day));
  if (sum(read) < WORTH_A_MAP) return null;
  const far = Math.max(...read.map((s) => s.to)), once = read.slice(0, read.findIndex((s) => s.to === far) + 1), done = far >= FAR_ENOUGH;
  const seen = done && sum(read) <= 1.5 * sum(once) ? once : read; // who looks something up later has not read it again
  const { title } = all.at(-1);
  return { last: seen.at(-1), book: { title, author: all.map((s) => authorIn(s.path, title)).find(Boolean) || "", pages: pagesFor(sum(once), far - Math.min(...once.map((s) => s.from))), status: done ? "complete" : "paused", read: done ? 1 : far, on: [...new Set(seen.map((s) => s.day))] } };
}

// Returns { years: Map(year -> books in the order of reading), undated } like booksFrom in lists.js, or null if this is no history of CrossPoint. now: in seconds
export function booksFromCrossPoint(text, now) {
  const sessions = sessionsIn(text), byName = new Map(), years = new Map();
  if (!sessions) return null;
  for (const { start, secs, tz, from, to, title, path } of sessions.sort((a, b) => a.start - b.start)) {
    const name = tidy(title) || nameOf(path).replaceAll("_", " "), key = name.toLowerCase();
    if (!name || !(start >= FIRST && start < now + 86400 && secs > 0)) continue;
    if (!byName.has(key)) byName.set(key, []);
    byName.get(key).push({ title: name, path, start, secs, from: from / 1e4 || 0, to: to / 1e4 || 0, day: dayIn({ start, tz }) });
  }
  const found = [...byName.values()].map(bookOf).filter(Boolean).sort((a, b) => a.last.start - b.last.start);
  if (found.at(-1)?.book.status === "paused") found.at(-1).book.status = "reading";
  for (const { last, book } of found) { const year = String(Math.floor(last.day / 10000)); if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated: [] };
}
