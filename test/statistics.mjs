// usage: node --test test/statistics.mjs     Node's own SQLite writes the databases, statistics.js has to read the same out of them.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { isDatabase, tablesOf } from "../database.js";
import { booksFromStatistics } from "../statistics.js";
import { clean, frontYear, pack, sheetOf, unpack } from "../lists.js";

function file(write) { // the bytes of a database
  const folder = mkdtempSync(join(tmpdir(), "statistics-")), path = join(folder, "a.sqlite3");
  try { const db = new DatabaseSync(path); write(db); db.close(); return new Uint8Array(readFileSync(path)); } finally { rmSync(folder, { recursive: true }); }
}
const BOOK = `CREATE TABLE IF NOT EXISTS book (
  id integer PRIMARY KEY autoincrement, title text, authors text, notes integer, last_open integer, highlights integer, pages integer,
  series text, language text, md5 text, total_read_time integer, total_read_pages integer)`; // as KOReader makes them
const PAGES = `CREATE TABLE IF NOT EXISTS page_stat_data (
  id_book integer, page integer NOT NULL DEFAULT 0, start_time integer NOT NULL DEFAULT 0, duration integer NOT NULL DEFAULT 0, total_pages integer NOT NULL DEFAULT 0,
  UNIQUE (id_book, page, start_time), FOREIGN KEY(id_book) REFERENCES book(id))`;
const noon = (day) => new Date(day + "T12:00:00").getTime() / 1000;
// books: [title, authors, pages, pages read, [days], seconds a day]
const library = (books) => file((db) => {
  db.exec(BOOK); db.exec(PAGES); db.exec("CREATE INDEX page_stat_data_start_time ON page_stat_data(start_time); BEGIN");
  const book = db.prepare("INSERT INTO book (title, authors, pages, total_read_pages, md5) VALUES (?, ?, ?, ?, ?)"), page = db.prepare("INSERT INTO page_stat_data VALUES (?, ?, ?, ?, ?)");
  books.forEach(([title, authors, pages, read, days, seconds = 1200], i) => { book.run(title, authors, pages, read, "md5-" + i); days.forEach((day, n) => page.run(i + 1, n + 1, noon(day), seconds, pages)); });
  db.exec("COMMIT");
});
const all = (bytes) => [...booksFromStatistics(bytes).years].flatMap(([year, books]) => books.map((b) => ({ year, ...b })));

for (const size of [512, 1024, 4096, 65536]) test(`every row of a table comes back, pages of ${size} bytes`, () => {
  const rows = Array.from({ length: 3000 }, (_, i) => [i % 7 ? "Война и мир ".repeat(i % 400 === 5 ? 3000 : i % 9) + i : null, [0, 1, -1, 127, -129, 40000, -8388609, 2 ** 31, -(2 ** 40), 2 ** 52][i % 10], i % 3 ? i / 7 : null, new Uint8Array(i % 5)]);
  const bytes = file((db) => {
    db.exec(`PRAGMA page_size=${size}; CREATE TABLE other (x); CREATE TABLE "odd, name" (id INTEGER PRIMARY KEY, "a ""b""" text DEFAULT 'x', [c d] int, real real, bin blob, CHECK (id > 0)); BEGIN`);
    const add = db.prepare(`INSERT INTO "odd, name" VALUES (?, ?, ?, ?, ?)`);
    rows.forEach((r, i) => add.run(i * 3 + 1, ...r));
    db.exec(`COMMIT; DELETE FROM "odd, name" WHERE id % 5 = 0`);
  });
  const got = [...tablesOf(bytes).get("odd, name")()], want = rows.map((r, i) => ({ id: i * 3 + 1, 'a "b"': r[0], "c d": r[1], real: r[2], bin: r[3] })).filter((r) => r.id % 5);
  assert.deepEqual(got.map((r) => ({ ...r, bin: new Uint8Array(r.bin) })), want);
});
test("UTF-16 texts, a column added later, and the last changes of a WAL database", () => {
  const bytes = file((db) => { db.exec("PRAGMA encoding='UTF-16le'; PRAGMA journal_mode=WAL; CREATE TABLE t (a); INSERT INTO t VALUES ('Brontë'); ALTER TABLE t ADD COLUMN b text; INSERT INTO t VALUES ('夏目', 'b')"); });
  assert.deepEqual([...tablesOf(bytes).get("t")()], [{ a: "Brontë", b: null }, { a: "夏目", b: "b" }]);
});

test("a year from KOReader: days, share read, and the ship only for the book read last", () => {
  const books = all(library([
    ["Emma", "Jane Austen", 474, 470, ["2026-01-05", "2026-01-06", "2026-01-08"]],
    ["Ulysses", "James Joyce", 800, 200, ["2026-02-01", "2026-02-02"]],
    ["Looked inside", "N/A", 300, 1, ["2026-02-03"], 599],
    ["Kim", "N/A", 300, 90, ["2026-02-05"]],
    ["Persuasion", "Jane Austen", 249, 249, ["2025-12-30", "2025-12-31"]],
  ]));
  assert.deepEqual(books, [
    { year: "2025", title: "Persuasion", author: "Jane Austen", pages: 249, status: "complete", read: 1, on: [20251230, 20251231] },
    { year: "2026", title: "Emma", author: "Jane Austen", pages: 474, status: "complete", read: 1, on: [20260105, 20260106, 20260108] },
    { year: "2026", title: "Ulysses", author: "James Joyce", pages: 800, status: "paused", read: 0.25, on: [20260201, 20260202] },
    { year: "2026", title: "Kim", author: "", pages: 300, status: "reading", read: 0.3, on: [20260205] }]);
  const sheet = sheetOf("2026", books.slice(1));
  assert.deepEqual(sheet.books.map((b) => [b.status, b.read, b.days, b.current]), [["complete", 1, 3, false], ["reading", 0.25, 2, false], ["reading", 0.3, 1, true]]);
  assert.equal(sheet.pages, 474 + 200 + 90); assert.equal(sheet.days, 6);
});
test("a replaced file is still one book, and a book over New Year belongs to the year it ended in", () => {
  const [book, ...more] = all(library([["Emma ", "Jane  Austen", 400, 200, ["2025-12-30", "2025-12-31"]], ["Emma", "Jane Austen", 480, 470, ["2025-12-31", "2026-01-02"]]]));
  assert.equal(more.length, 0);
  assert.deepEqual(book, { year: "2026", title: "Emma", author: "Jane Austen", pages: 480, status: "complete", read: 1, on: [20251230, 20251231, 20260102] });
  const sheet = sheetOf("2026", [book]);
  assert.equal(sheet.books[0].days, 3, "a tent for every day"); assert.equal(sheet.days, 1, "but only the days of this year in the title");
  assert.equal(sheetOf("my winter", [book]).days, 1, "whatever the chart is called");
});
test("the third book brings a new year to the front, finished or not", () => {
  const some = (year, n) => Array.from({ length: n }, (_, i) => [`${year} ${i}`, "A", 300, 30, [`${year}-01-0${i + 1}`]]);
  assert.equal(frontYear(booksFromStatistics(library([...some(2025, 4), ...some(2026, 2)])).years), "2025");
  assert.equal(frontYear(booksFromStatistics(library([...some(2025, 4), ...some(2026, 3)])).years), "2026");
});
test("a book added by hand has no days, so the title doesn't count any", () => {
  const sheet = sheetOf("2026", [...all(library([["Emma", "Jane Austen", 474, 470, ["2026-01-05"]]])), { title: "Kim", author: "", pages: 300, status: "complete" }]);
  assert.equal(sheet.days, null); assert.deepEqual(sheet.books.map((b) => b.days), [1, 0]);
});
test("a link carries how many days, not which ones", async () => {
  const books = all(library([["Emma", "A\nB", 474, 470, ["2026-01-05", "2026-01-06"]], ["Kim", "C", 300, 100, ["2026-01-06"]]])).map(({ year, ...b }) => b);
  const got = await unpack(await pack("2026", books));
  assert.deepEqual(got, { year: "2026", days: 2, books: [{ title: "Emma", author: "A\nB", pages: 474, status: "complete", days: 2, read: 1 }, { title: "Kim", author: "C", pages: 300, status: "reading", days: 1, read: 1 / 3 }] });
  assert.deepEqual(sheetOf("2026", got.books, got.days), sheetOf("2026", books));
});
test("what the browser keeps comes back whole, and rubbish does not", () => {
  const books = all(library([["Emma", "A", 474, 470, ["2026-01-05"]], ["Kim", "C", 300, 100, ["2026-01-06"]]])).map(({ year, ...b }) => b);
  assert.deepEqual(clean("2026", JSON.parse(JSON.stringify(books))).books, books);
  assert.deepEqual(clean("2026", [{ title: "x", status: "paused", on: ["a", 1e99, 20260101.5, -1], read: "7", days: 1e9 }]).books, [{ title: "x", author: "", pages: 0, status: "paused", on: [], read: 1 }]);
  assert.deepEqual(clean("2026", [{ title: "x", days: "-5", read: null }]).books, [{ title: "x", author: "", pages: 0, status: "complete", days: 0 }]);
});
test("a wrong or broken file says so, and never hangs", () => {
  assert.equal(isDatabase(new TextEncoder().encode("Title,Author\n")), false);
  assert.throws(() => booksFromStatistics(file((db) => db.exec("CREATE TABLE a (b)"))), /not KOReader’s reading statistics/);
  assert.throws(() => booksFromStatistics(file((db) => { db.exec(BOOK); db.exec("CREATE TABLE page_stat (id_book integer, page integer, start_time integer, period integer)"); })), /very old version/);
  const good = library(Array.from({ length: 300 }, (_, i) => ["Book " + i, "A", 300, 300, ["2026-01-05", "2026-01-06", "2026-01-07"]]));
  assert.equal(all(good).length, 300);
  let roll = 7;
  const next = (n) => (roll = (roll * 48271) % 2147483647) % n;
  for (let i = 0; i < 400; i++) {
    const bad = good.slice(0, i % 4 ? good.length : 100 + next(good.length));
    for (let k = 0; k < 1 + i % 30; k++) bad[i % 2 ? next(bad.length) : 16 + next(200)] = next(256);
    try { all(bad); } catch (e) { assert.match(e.message, /damaged|not KOReader|very old/, e.stack); }
  }
});
