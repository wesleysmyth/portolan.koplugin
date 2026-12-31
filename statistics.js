// Reads the reading statistics of KOReader. Does the same as logbook.lua and source.lua of the plugin. The one thing missing is the mark "finished" or "on hold", which KOReader keeps beside the books.
import { tablesOf, Told } from "./database.js";

const WORTH_A_MAP = 600, MOST_PAGES = 0.9;
export const tidy = (text) => (text || "").replace(/[ \t]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/^[ \t-\r]+|[ \t-\r]+$/g, "");
export const secondsOf = (text) => Date.parse((text || "").replace(" ", "T").replace(/(Z|[+-]\d\d:?\d\d)?$/, (zone) => zone || "Z")) / 1000; // UTC, though it seldom says so
export function dayOf(seconds) { // 20261231, or 0 for a damaged time
  const d = new Date(seconds * 1000), year = d.getFullYear();
  return year > 0 && year < 10000 ? year * 10000 + d.getMonth() * 100 + 100 + d.getDate() : 0;
}

// Makes the years out of two tables as KOReader has them. Another app may also know how a book ended (status) and when somebody marked it so (ended, in seconds).
export function yearsOf(rows, visits) {
  const byId = new Map(), byName = new Map();
  for (const row of rows) {
    const title = tidy(row.title), author = tidy(row.authors === "N/A" ? "" : row.authors), name = title + "\n" + author;
    if (!byName.has(name)) byName.set(name, { title, author, on: new Set(), seconds: 0, last: -Infinity, entries: [] });
    const book = byName.get(name), entry = { book, row, last: 0 };
    book.entries.push(entry); byId.set(row.id, entry);
  }
  for (const { id_book, start_time, duration } of visits) {
    const entry = byId.get(id_book), day = entry && dayOf(start_time);
    if (!day) continue;
    entry.book.on.add(day); entry.book.seconds += duration;
    entry.last = Math.max(entry.last, start_time); entry.book.last = Math.max(entry.book.last, start_time);
  }
  for (const book of byName.values()) if (book.seconds < WORTH_A_MAP) { book.on.clear(); book.last = Math.max(...book.entries.map((e) => e.row.ended || -Infinity)); } // read elsewhere, or before anybody counted
  const kept = [...byName.values()].filter((b) => dayOf(b.last)).sort((a, b) => a.last - b.last || (a.title < b.title ? -1 : 1)), years = new Map();
  const bookOf = ({ title, author, on, entries }, newest) => {
    const { pages } = entries.reduce((best, e) => (e.last > best.last ? e : best)).row, mark = ["complete", "paused"].find((s) => entries.some((e) => e.row.status === s));
    const share = Math.max(0, ...entries.filter((e) => e.row.pages > 0).map((e) => Math.min(1, e.row.total_read_pages / e.row.pages || 0))), done = mark ? mark === "complete" : share >= MOST_PAGES;
    return { title, author, pages: Math.max(1, pages || 1), status: done ? "complete" : mark || (newest ? "reading" : "paused"), read: done ? 1 : share, ...(on.size && { on: [...on].sort((a, b) => a - b) }) };
  };
  for (const book of kept) {
    const year = String(Math.floor(dayOf(book.last) / 10000));
    if (!years.has(year)) years.set(year, []);
    years.get(year).push(bookOf(book, book === kept.at(-1)));
  }
  return { years, undated: [...byName.values()].filter((b) => !kept.includes(b) && b.entries.some((e) => e.row.status === "complete")).map((b) => bookOf(b)) };
}

function read(bytes) {
  const tables = tablesOf(bytes);
  if (tables.has("book") && tables.has("page_stat") && !tables.has("page_stat_data")) throw new Told("This file is from a very old version of KOReader. Open it once in a newer one, then it can be read here.");
  if (!tables.has("book") || !tables.has("page_stat_data")) throw new Told("This is a database, but not KOReader’s reading statistics. The right file is called statistics.sqlite3, or KoboReader.sqlite on a Kobo without KOReader.");
  return yearsOf(tables.get("book")(), tables.get("page_stat_data")());
}

// Returns { years: Map(year -> books in the order of reading), undated: [] } like booksFrom in lists.js.
export function booksFromStatistics(bytes) {
  try { return read(bytes); } catch (e) { throw e instanceof Told ? e : new Error("This file is damaged or was copied only in part. Copy it again while KOReader is closed."); }
}
