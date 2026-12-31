// Reads the history that Amazon sends to people who ask for the data of their Kindle: a zip file with some seventy tables, of which only those about books are
// opened. Amazon hardly describes them. What is known comes from people who looked: https://github.com/vchatela-org/takeback/blob/main/app/importers/amazon.py,
// https://github.com/eugeneoshepkov/kindle-stats/blob/main/AGENTS.md and https://github.com/smorrel9/reading-log/blob/main/UPDATING.md
import { Told } from "./database.js";
import { firstOf, parseCsv, textOf } from "./lists.js";
import { dayOf, secondsOf, tidy } from "./statistics.js";
import { filesIn } from "./zip.js";

const named = (name) => new RegExp(`(^|/)Kindle\\.${name}[^/]*\\.csv$`, "i"); // newer files have other endings than older ones
const SESSIONS = named("reading-insights-sessions"), FINISHED = named("UserUniqueTitlesCompleted"), LIBRARY = named("UnifiedLibraryIndex\\.CustomerAuthorNameRelationship"), DOCUMENTS = named("KindleDocs\\.DocumentMetadata");
const WORTH_A_DAY = 60, WORTH_A_MAP = 600; // seconds. A Kindle writes down every touch
const PAGES_AN_HOUR = 50; // 250 words a minute, 300 words a page

function rowsOf(text) {
  const [head = [], ...rows] = parseCsv(text), names = head.map((h) => h.trim().toLowerCase());
  return rows.map((r) => Object.fromEntries(names.map((name, i) => [name, tidy(r[i]).normalize("NFC").replace(/^not (available|applicable)$/i, "")])));
}

// The library has "Le Guin, Ursula K.". With documents that were sent to the Kindle, "Neil Gaiman, Terry Pratchett" are two people.
function personOf(names, inLibrary) {
  const [first] = names.split(";");
  return /@|^unknown$/i.test(first) ? "" : firstOf(inLibrary || /^\S+,/.test(first) ? first.replace(/^([^,]+), ([^,]+)$/, "$2 $1") : first);
}

// When the books were marked as finished, by number and by title: a document that was sent again has a new number. The mark has only a day, which in the
// east of the world may be the one before, so the day after still belongs to it.
function marksIn(finished) {
  const marks = new Map();
  let since = Infinity; // the first day on which a Kindle did this by itself
  for (const row of finished) {
    const [, asin, year, month, day, how] = /^(.*)_(\d{4})-(\d\d)-(\d\d)_(\w+)$/.exec(row.asin_date_and_content_type) || [];
    if (!year) continue;
    if (how === "AUTOMATIC") since = Math.min(since, year + month + day);
    const until = dayOf(new Date(year, month - 1, +day + 1) / 1000);
    for (const key of [row.personal_document_id || asin, row.product_name]) marks.set(key, Math.max(until, marks.get(key) || 0));
  }
  return { marks, since };
}

function booksOf(sessions, finished = [], library = [], documents = []) {
  const { marks, since } = marksIn(finished), titles = new Map(), authors = new Map(), byName = new Map(), found = [], years = new Map();
  for (const row of documents) { titles.set(row.documentid, row.title); authors.set(row.documentid, personOf(row.documentprovider)); }
  for (const row of library) if (!authors.has(row.asin)) authors.set(row.asin, personOf(row["author name"], true));
  for (const row of sessions) {
    const id = row.asin || row.personal_document_id, title = row.product_name || titles.get(id), author = authors.get(id) || "", name = `${title}\n${author}`.toLowerCase();
    const start = secondsOf(row.start_time), seconds = row.total_reading_milliseconds / 1000;
    if (!title || !dayOf(start) || !(seconds > 0)) continue;
    if (!byName.has(name)) byName.set(name, { title, author, mark: 0, sessions: new Map() });
    const book = byName.get(name);
    book.mark = Math.max(book.mark, marks.get(id) || 0, marks.get(title) || 0);
    book.sessions.set(start, Math.max(seconds, book.sessions.get(start) || 0)); // some are listed twice
  }
  for (const { title, author, mark, sessions } of byName.values()) {
    const days = new Map(), sum = (list) => list.reduce((all, d) => all + d.seconds, 0);
    for (const [start, seconds] of sessions) {
      const day = dayOf(start), { seconds: before = 0, last = 0 } = days.get(day) || {};
      days.set(day, { day, seconds: before + seconds, last: Math.max(last, start) });
    }
    const all = [...days.values()].filter((d) => d.seconds >= WORTH_A_DAY).sort((a, b) => a.day - b.day), until = all.filter((d) => d.day <= mark);
    // With much reading after the mark, the book was read again, or somebody had looked at its end first. A title is marked only once.
    const read = sum(all) > 1.5 * sum(until) ? all : until, seconds = sum(read);
    if (seconds < WORTH_A_MAP) continue;
    const { day, last } = read.at(-1);
    found.push({ year: String(Math.floor(day / 10000)), last, book: { title, author, pages: Math.round(seconds / 3600 * PAGES_AN_HOUR), status: mark || day < since ? "complete" : "paused", on: read.map((d) => d.day) } });
  }
  found.sort((a, b) => a.last - b.last);
  if (found.at(-1)?.book.status === "paused") found.at(-1).book.status = "reading";
  for (const { year, book } of found) { if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated: [] };
}

// Both return { years: Map(year -> books in the order of reading), undated } like booksFrom in lists.js.
export async function booksFromKindle(file) {
  try {
    const files = [...await filesIn(file)], tables = async (kind) => (await Promise.all(files.filter(([name]) => kind.test(name)).map(async ([, unpack]) => rowsOf(textOf(await unpack()))))).flat();
    if (!files.some(([name]) => SESSIONS.test(name))) throw new Told("There is no reading history of a Kindle in this zip file. Amazon sends it when you choose “Kindle” in the request for your data. An Excel file has to be saved as CSV first.");
    return booksOf(...await Promise.all([SESSIONS, FINISHED, LIBRARY, DOCUMENTS].map(tables)));
  } catch (e) { throw e instanceof Told ? e : new Error("This zip file is damaged or was downloaded only in part. If it came from Amazon and you can unpack it, open the table Kindle.reading-insights-sessions_with_adjustments.csv in it instead."); }
}
export function booksFromSessions(text) { // the one table that has to be there. null if it is another file
  return /^[^\r\n]*\btotal_reading_milliseconds\b/.test(text) ? booksOf(rowsOf(text)) : null;
}
