// Reads the two files that BookOrbit, a library on a server of one's own, exports: the history has a line for each read that came to an end, the timeline one for
// each time somebody read or listened, on whatever device. Only the history knows the pages, only the timeline the days.
// https://github.com/bookorbit/bookorbit/blob/v3.14.0/client/src/features/reading-history/lib/history-export.ts
// https://github.com/bookorbit/bookorbit/blob/v3.14.0/client/src/features/reading-timeline/lib/timeline-export.ts
import { bookOf, daysOf, pagesFor, sum } from "./crosspoint.js";
import { dateOf, parseCsv } from "./lists.js";
import { tidy } from "./statistics.js";

const FILES = { history: ["finished_on", "read_number", "outcome"], timeline: ["duration_seconds", "end_progress", "session_id"] };
export const HEARD = 0.6; // 150 words a minute, and 250 for who reads
const WORTH_A_REREAD = 3600; // seconds. Who only looks something up in a finished book is done sooner
const STATUS = { abandoned: "abandoned", skimmed: "paused" }; // BookOrbit counts neither as a finished book

export function fileOfBookOrbit(text) { // "history", "timeline", or null if it is another file
  const [head = []] = parseCsv(text.slice(0, text.search(/[\r\n]|$/)));
  return Object.keys(FILES).find((kind) => FILES[kind].every((column) => head.includes(column))) || null;
}

function rowsOf(text) {
  const [head = [], ...rows] = parseCsv(text);
  return rows.map((r) => Object.fromEntries(head.map((column, i) => [column, r[i] || ""])));
}

// A novel and its audiobook, read side by side, come to an end twice. Nobody begins a book again before its end, so reads that overlap are one.
function apart(reads) {
  const all = [];
  for (const read of reads.sort((a, b) => (a.end || Infinity) - (b.end || Infinity))) {
    const { start, end, pages, status } = all.at(-1) || {};
    if (end && (end === read.end || (read.start && read.start < end && read.end))) all[all.length - 1] = { start: Math.min(start, read.start), end: read.end, pages: Math.max(pages, read.pages), status: status === "complete" ? status : read.status };
    else all.push(read);
  }
  return all;
}

// Returns { years: Map(year -> books in the order of reading), undated } like booksFrom in lists.js. One of the two files is enough.
export function booksFromBookOrbit({ history = "", timeline = "" }) {
  const byName = new Map(), found = [], undated = [], years = new Map();
  const named = (row) => { // a novel and its audiobook have numbers of their own, so the name decides
    const title = tidy(row.title), author = tidy(row.authors.split(";")[0]), name = `${title}\n${author}`.toLowerCase();
    if (!byName.has(name)) byName.set(name, { title, author, reads: [], sessions: [] });
    return byName.get(name);
  };
  for (const row of rowsOf(history)) named(row).reads.push({ start: dateOf(row.started_on), end: dateOf(row.finished_on), pages: Math.min(99999, parseInt(row.pages, 10) || 0), status: STATUS[row.outcome] || "complete" });
  for (const row of rowsOf(timeline)) named(row).sessions.push({ day: dateOf(row.day), at: row.started_at, secs: row.duration_seconds * (row.medium === "listening" ? HEARD : 1) || 0, from: 0, to: row.end_progress / 100 || 0 });
  for (const { title, author, reads, sessions } of byName.values()) {
    if (!title) continue;
    let rest = sessions.filter((s) => s.day).sort((a, b) => a.day - b.day || (a.at < b.at ? -1 : 1));
    for (const { start, end, pages, status } of apart(reads)) {
      const until = end || Infinity, mine = rest.filter((s) => s.day >= start && s.day <= until), on = daysOf(mine), day = end || on.at(-1);
      rest = rest.filter((s) => s.day > until);
      const far = Math.min(1, Math.max(0, ...mine.map((s) => s.to))), book = { title, author, pages, status, ...(on.length && { on }), ...(status !== "complete" && far && { read: far }) };
      if (day) found.push({ day, at: mine.at(-1)?.at || "", book }); else undated.push(book);
    }
    const open = (!reads.length || sum(rest) >= WORTH_A_REREAD) && bookOf(rest.map((s) => ({ ...s, title })));
    if (!open) continue;
    const book = { ...open.book, author };
    if (!rest.some((s) => s.to)) { book.pages = pagesFor(sum(rest), 1); delete book.read; } // no position was written down
    found.push({ day: open.last.day, at: open.last.at, book, open: book.status === "paused" });
  }
  found.sort((a, b) => a.day - b.day || (a.at < b.at ? -1 : a.at > b.at ? 1 : 0));
  if (found.at(-1)?.open) found.at(-1).book.status = "reading";
  for (const { day, book } of found) { const year = String(Math.floor(day / 10000)); if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated };
}
