// Reads the books of a Kobo without KOReader, from the database of Kobo's own reading app. Kobo has never described it. What is known comes from
// people who looked: https://github.com/beaufour/kobosync/blob/main/docs/kobo-database.md, https://github.com/timchurchard/kobo-readstat/blob/main/docs/Kobo.md
// and https://github.com/karlicoss/kobuddy. Only the tables content and Event are opened. The login of the owner is in another one.
import { tablesOf, Told } from "./database.js";
import { firstOf } from "./lists.js";
import { dayOf, secondsOf, tidy } from "./statistics.js";

const FINISHED = 5, FINISHED_TOO = 80, PAGES_TURNED = [3, 46], SESSIONS = [1020, 1021]; // kinds of events
const FIRST_KOBO = Date.UTC(2010) / 1000; // a clock that lost its time writes older ones
const WORTH_A_MAP = 600, FAR_ENOUGH = 5; // seconds of reading, or per cent where nobody measured the time
const WORDS_A_PAGE = 300, WORDS_A_SECOND = 2.6; // the second is for somebody who reads aloud
const COLUMNS = ["ContentID", "ContentType", "MimeType", "BookID", "Title", "Attribution", "DateLastRead", "ReadStatus", "___PercentRead", "WordCount", "TimeSpentReading", "LastTimeFinishedReading", "StorePages", "StoreWordCount", "Duration"];

const real = (seconds) => (seconds >= FIRST_KOBO ? seconds : 0);
const timeOf = (text) => real(secondsOf(text));

// The numbers under a name in a map that Qt has written: a count, then for each entry a name in UTF-16, the type of the value, a mark for "nothing", the value.
function numbersIn(bytes, name) {
  const found = [], start = new TextDecoder("latin1").decode(bytes || new Uint8Array()).indexOf([...name].map((c) => "\0" + c).join(""));
  if (start < 0) return found;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let at = start + 2 * name.length;
  const one = () => {
    const type = view.getUint32(at); at += 5;
    if (type === 9) { at += 4; for (let left = view.getUint32(at - 4); left > 0; left--) one(); }
    else if (type === 2 || type === 3) { found.push(view.getUint32(at)); at += 4; }
    else if (type === 4 || type === 5) { found.push(Number(view.getBigUint64(at))); at += 8; }
    else throw new Error("not a number");
  };
  try { one(); } catch { /* cut off: what came before it still counts */ }
  return found;
}

function eventsOf(tables) { // Map(book -> when it was finished and read)
  const events = new Map();
  for (const { EventType: kind, LastOccurrence, ContentID, ExtraData } of tables.get("Event")?.(["EventType", "LastOccurrence", "ContentID", "ExtraData"], "ExtraData") || []) {
    if (!events.has(ContentID)) events.set(ContentID, { finished: 0, finishedToo: 0, seconds: 0, turns: [], sessions: [] });
    const book = events.get(ContentID), times = () => numbersIn(ExtraData, "eventTimestamps").map((t) => real(t > 1e11 ? t / 1000 : t)).filter(Boolean);
    if (kind === FINISHED) book.finished = timeOf(LastOccurrence);
    else if (kind === FINISHED_TOO) book.finishedToo = timeOf(LastOccurrence);
    else if (SESSIONS.includes(kind)) book.sessions.push(...times());
    else if (PAGES_TURNED.includes(kind)) { book.turns.push(...times()); book.seconds = Math.max(book.seconds, ...numbersIn(ExtraData, "ExtraDataReadingSeconds")); }
  }
  return events;
}

function read(bytes) {
  const tables = tablesOf(bytes), rows = [], words = new Map(), byName = new Map(), years = new Map();
  if (!tables.has("content")) throw new Told("This database is not from a Kobo. The right file is called KoboReader.sqlite.");
  for (const row of tables.get("content")(COLUMNS)) {
    if (+row.ContentType === 9 && row.WordCount > 0) words.set(row.BookID, (words.get(row.BookID) || 0) + row.WordCount); // a chapter
    if (+row.ContentType === 6 && row.ReadStatus > 0 && !/^image|html|nebo/.test(row.MimeType) && tidy(row.Title)) rows.push(row); // no pictures, articles or notebooks
  }
  const events = eventsOf(tables), undated = new Map();
  for (const row of rows) {
    const { finished = 0, finishedToo = 0, seconds = 0, turns = [], sessions = [] } = events.get(row.ContentID) || {}, times = turns.length ? turns : sessions, done = row.ReadStatus === 2;
    const spent = Math.max(seconds, row.TimeSpentReading || 0), share = Math.max(0, Math.min(1, row.___PercentRead / 100)) || 0;
    if (!done && (spent ? spent < WORTH_A_MAP : share < FAR_ENOUGH / 100)) continue;
    const last = done ? Math.max(finished, timeOf(row.LastTimeFinishedReading)) || finishedToo || timeOf(row.DateLastRead) : Math.max(timeOf(row.DateLastRead), ...times);
    const pages = row.StorePages > 0 ? row.StorePages : Math.round((words.get(row.ContentID) || Math.max(0, row.StoreWordCount || 0, row.WordCount || 0, (row.Duration || 0) * WORDS_A_SECOND)) / WORDS_A_PAGE);
    const book = { title: tidy(row.Title), author: firstOf(tidy(row.Attribution)), pages, done, share, last, on: new Set(times.map(dayOf)) }, name = book.title + "\n" + book.author, twin = byName.get(name);
    if (!last) { if (done) undated.set(name, { title: book.title, author: book.author, pages, status: "complete" }); continue; }
    if (twin) { // bought and copied, or an old file and a new one
      const [best, other] = (book.done - twin.done || book.last - twin.last) > 0 ? [book, twin] : [twin, book];
      byName.set(name, { ...best, pages: best.pages || other.pages, on: new Set([...best.on, ...other.on]) });
    } else byName.set(name, book);
  }
  [...byName.values()].sort((a, b) => a.last - b.last || (a.title < b.title ? -1 : 1)).forEach(({ title, author, pages, done, share, last, on }, i, all) => {
    const day = dayOf(last), year = String(Math.floor(day / 10000)), days = [...on].filter((d) => d <= day).sort((a, b) => a - b);
    if (!years.has(year)) years.set(year, []);
    years.get(year).push({ title, author, pages, status: done ? "complete" : i === all.length - 1 ? "reading" : "paused", read: done ? 1 : share, ...(days.length && { on: days }) });
  });
  return { years, undated: [...undated].filter(([name]) => !byName.get(name)?.done).map(([, book]) => book) };
}

export function isKobo(bytes) { try { return tablesOf(bytes).has("content"); } catch { return false; } }

// Returns { years: Map(year -> books in the order of reading), undated } like booksFrom in lists.js.
export function booksFromKobo(bytes) {
  try { return read(bytes); } catch (e) { throw e instanceof Told ? e : new Error("This file is damaged or was copied only in part. Copy it from the Kobo again."); }
}
