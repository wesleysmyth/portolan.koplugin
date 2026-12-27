// usage: node --test test/kobo.mjs     Node's own SQLite writes the databases the way a Kobo does, kobo.js has to find the reading year in them.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { booksFromKobo, isKobo } from "../kobo.js";
import { sheetOf } from "../lists.js";

process.env.TZ = "America/New_York"; // a Kobo writes UTC, a reader's day begins at home
function file(write) { // the bytes of a database
  const folder = mkdtempSync(join(tmpdir(), "kobo-")), path = join(folder, "a.sqlite");
  try { const db = new DatabaseSync(path); write(db); db.close(); return new Uint8Array(readFileSync(path)); } finally { rmSync(folder, { recursive: true }); }
}
const CONTENT = `CREATE TABLE content (ContentID TEXT NOT NULL, ContentType TEXT NOT NULL, MimeType TEXT NOT NULL, BookID TEXT, Title TEXT COLLATE NOCASE, Attribution TEXT COLLATE NOCASE, Description TEXT,
  DateLastRead TEXT, ReadStatus INTEGER, ___PercentRead INTEGER, FavouritesIndex NOT NULL DEFAULT - 1, WishlistedDate TEXT DEFAULT "0000-00-00T00:00:00.000", WordCount INTEGER DEFAULT - 1,
  TimeSpentReading INTEGER, LastTimeFinishedReading TEXT, StorePages INTEGER DEFAULT 0, StoreWordCount INTEGER DEFAULT 0, Duration INTEGER DEFAULT 0, PRIMARY KEY (ContentID))`; // the odd columns are Kobo's
const OLD_CONTENT = `CREATE TABLE content (ContentID TEXT NOT NULL, ContentType TEXT NOT NULL, MimeType TEXT NOT NULL, BookID TEXT, Title TEXT COLLATE NOCASE, Attribution TEXT COLLATE NOCASE,
  DateLastRead TEXT, ReadStatus INTEGER, ___PercentRead INTEGER, WordCount INTEGER DEFAULT -1, PRIMARY KEY (ContentID))`; // before firmware 4
const EVENT = `CREATE TABLE Event (EventType INTEGER NOT NULL, FirstOccurrence TEXT, LastOccurrence TEXT, EventCount INTEGER DEFAULT 0, ContentID TEXT, ExtraData BLOB, Checksum TEXT, PRIMARY KEY (EventType, ContentID))`;
const USER = `CREATE TABLE user (UserID TEXT NOT NULL, UserEmail TEXT, AuthToken TEXT, PRIMARY KEY (UserID))`;

// What Qt makes of a map: a count, then for each entry a name in UTF-16 and a value with its type.
const number = (n) => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; }, words = (t) => { const b = Buffer.from(t, "utf16le").swap16(); return Buffer.concat([number(b.length), b]); };
const typed = (type, ...rest) => Buffer.concat([number(type), Buffer.from([0]), ...rest]);
const list = (values, type = 3) => typed(9, number(values.length), ...values.map((v) => typed(type, number(v))));
const map = (entries) => Buffer.concat([number(entries.length), ...entries.flatMap(([name, value]) => [words(name), value])]);
const turnsOf = (times, seconds) => map([["wordsRead", typed(2, number(9))], ["wordCounts", list(times.map(() => 120), 2)], ["eventTimestamps", list(times)], ["ViewType", typed(10, words("ReadingView"))], ["ExtraDataReadingSeconds", typed(2, number(seconds))]]);

const at = (time) => Date.parse(time + "Z") / 1000, evening = (day) => at(day + "T23:30:00"); // half past six in New York
// books: { title, author, id, mime, status, percent, last, ...columns, words: [a chapter each], events: [[type, last, bytes]] }
const kobo = (books, { content = CONTENT, event = EVENT, asText = true } = {}) => file((db) => {
  db.exec(content); if (event) db.exec(event); db.exec(USER); db.exec("INSERT INTO user VALUES ('1', 'someone@example.org', 'secret')"); db.exec("BEGIN");
  const row = (table, values) => db.prepare(`INSERT INTO ${table} (${Object.keys(values)}) VALUES (${Object.keys(values).map(() => "?")})`).run(...Object.values(values));
  books.forEach(({ title, author = "A. Writer", id = "file:///mnt/onboard/" + title + ".kepub.epub", mime = "application/x-kobo-epub+zip", status = 2, percent = status === 2 ? 100 : 0, last = null, words = [], events = [], ...columns }) => {
    row("content", { ContentID: id, ContentType: "6", MimeType: mime, Title: title, Attribution: author, ReadStatus: status, ___PercentRead: percent, DateLastRead: last, ...columns });
    words.forEach((n, i) => { row("content", { ContentID: `${id}!!${i}`, ContentType: "9", MimeType: mime, BookID: id, Title: "x.html", WordCount: n }); row("content", { ContentID: `${id}!!${i}-1`, ContentType: "899", MimeType: mime, BookID: id, Title: "Chapter", WordCount: 7 * n }); });
    for (const [type, when, bytes] of events) db.prepare(`INSERT INTO Event (EventType, LastOccurrence, ContentID, ExtraData) VALUES (?, ?, ?, ${asText && bytes ? `CAST(X'${bytes.toString("hex")}' AS TEXT)` : "?"})`).run(...[type, when, id, bytes || null].slice(0, asText && bytes ? 3 : 4));
  });
  db.exec("COMMIT");
});
const all = (bytes) => [...booksFromKobo(bytes).years].flatMap(([year, books]) => books.map((b) => ({ year, ...b })));

for (const asText of [true, false]) test(`a year from a Kobo, its events kept as ${asText ? "text, as new devices do" : "bytes, as old devices did"}`, () => {
  const books = all(kobo([
    { title: "Kindred ", author: "Octavia E. Butler, Someone Else", words: [30000, 60000, -1], last: "2026-03-04T02:00:00Z", events: [[46, "2026-03-04T02:00:00.000", turnsOf([evening("2026-03-01"), evening("2026-03-01") + 60, evening("2026-03-03")], 9000)], [5, "2026-03-04T01:59:00.000", null]] },
    { title: "Circe", author: "Madeline Miller", StorePages: 393, words: [1000], status: 1, percent: 40, last: "2026-05-06T20:00:00Z", events: [[1020, "2026-05-06T19:00:00.000", map([["eventTimestamps", list([evening("2026-05-05"), evening("2026-05-06")])]])]] },
  ], { asText }));
  assert.deepEqual(books, [
    { year: "2026", title: "Kindred", author: "Octavia E. Butler", pages: 300, status: "complete", read: 1, on: [20260301, 20260303] },
    { year: "2026", title: "Circe", author: "Madeline Miller", pages: 393, status: "reading", read: 0.4, on: [20260505, 20260506] }]);
  assert.deepEqual(sheetOf("2026", books).books.map((b) => [b.days, b.current]), [[2, false], [2, true]]);
});
test("an event as a real Kobo wrote it", () => { // from firmware 3, only the times are changed
  const bytes = Buffer.from("000000010000001e006500760065006e007400540069006d0065007300740061006d00700073000000090000000003000000030069a4c2a800000003" + "0069a4c2e40000000300" + "69a765a8", "hex");
  assert.deepEqual(all(kobo([{ title: "Emma", events: [[3, "2026-03-03T22:50:16.000", bytes], [5, "2026-03-04T00:00:00.000", null]] }]))[0].on, [20260301, 20260303]);
});
test("a finished book stays in the year it was finished in, however often it is opened later", () => {
  const events = [[46, "2026-02-01T12:00:00.000", turnsOf([evening("2025-06-01"), evening("2025-06-02"), evening("2026-02-01")], 9000)], [5, "2025-06-02T23:40:00.000", null]];
  const [book] = all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z", events }]));
  assert.equal(book.year, "2025"); assert.deepEqual(book.on, [20250601, 20250602]);
  assert.equal(all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z", LastTimeFinishedReading: "2025-06-02T23:40:00Z" }]))[0].year, "2025", "read on another device");
  assert.equal(all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z" }]))[0].year, "2026", "the last day is better than none");
});
test("the second kind of finish counts where the first is missing, but never against it", () => {
  const book = (...events) => all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z", events }]))[0].year;
  assert.equal(book([80, "2025-06-02T23:40:00.000", null]), "2025");
  assert.equal(book([5, "2024-06-02T23:40:00.000", null], [80, "2025-06-02T23:40:00.000", null]), "2024", "it also comes when a finished book is looked at again");
});
test("times in milliseconds, as long numbers", () => {
  const long = (t) => { const b = Buffer.alloc(8); b.writeBigInt64BE(BigInt(t)); return b; }, times = [evening("2026-01-30"), evening("2026-01-31")];
  const bytes = map([["eventTimestamps", typed(9, number(2), ...times.map((t) => typed(4, long(t * 1000))))]]);
  assert.deepEqual(all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z", events: [[46, "2026-01-31T23:30:00.000", bytes]] }]))[0].on, [20260130, 20260131]);
});
test("New Year's Eve at home is still the old year, though the Kobo's clock says January", () => {
  assert.equal(all(kobo([{ title: "Emma", events: [[5, "2026-01-01T03:00:00.000", null]] }]))[0].year, "2025");
  assert.equal(all(kobo([{ title: "Emma", last: "2026-01-01T03:00:00Z" }]))[0].year, "2025");
});
test("only books that were read become islands", () => {
  const last = "2026-05-06T20:00:00Z", titles = all(kobo([
    { title: "Never opened", status: 0, last }, { title: "Opened for a minute", status: 1, percent: 30, TimeSpentReading: 60, last }, { title: "First page, no time known", status: 1, percent: 1, last },
    { title: "An article", mime: "application/x-kobo-html+pocket", last }, { title: "A picture", mime: "image/png", last }, { title: "A notebook", mime: "application/x-kobo-nebo", last }, { title: " ", last },
    { title: "Begun", status: 1, percent: 3, TimeSpentReading: 700, last }, { title: "Begun elsewhere", status: 1, percent: 20, last }, { title: "Heard", mime: "application/octet-stream", Duration: 36000, last },
  ])).map((b) => b.title);
  assert.deepEqual(titles.sort(), ["Begun", "Begun elsewhere", "Heard"]);
});
test("the size of an island: pages of the shop, else words, else the length of the recording, else nothing", () => {
  const last = "2026-05-06T20:00:00Z", pages = Object.fromEntries(all(kobo([{ title: "shop", StorePages: 412, words: [90000], last }, { title: "words", words: [90000, 60000], last }, { title: "words of the shop", StoreWordCount: 60000, last },
    { title: "heard", mime: "application/octet-stream", Duration: 36000, last }, { title: "unknown", last }])).map((b) => [b.title, b.pages]));
  assert.deepEqual(pages, { shop: 412, words: 500, "words of the shop": 200, heard: 312, unknown: 0 });
});
test("a book bought and copied is one island", () => {
  const [book, ...more] = all(kobo([
    { title: "Emma", author: "Jane Austen", id: "a1b2", status: 1, percent: 50, TimeSpentReading: 5000, StorePages: 474, last: "2026-04-01T12:00:00Z", events: [[46, "2026-04-01T12:00:00.000", turnsOf([evening("2026-03-31")], 5000)]] },
    { title: "Emma", author: "Jane Austen", last: "2026-02-01T12:00:00Z", events: [[46, "2026-02-01T12:00:00.000", turnsOf([evening("2026-01-31")], 5000)], [5, "2026-02-01T23:30:00.000", null]] }]));
  assert.equal(more.length, 0);
  assert.deepEqual(book, { year: "2026", title: "Emma", author: "Jane Austen", pages: 474, status: "complete", read: 1, on: [20260131] });
});
test("a clock that was reset doesn't move a book to the year 2000", () => {
  const [book] = all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z", events: [[46, "2000-01-01T00:10:00.000", turnsOf([at("2000-01-01T00:10:00"), evening("2026-01-31")], 5000)], [5, "2000-01-01T00:20:00.000", null]] }]));
  assert.equal(book.year, "2026"); assert.deepEqual(book.on, [20260131]);
});
test("old firmware has fewer columns, and some files have no events", () => {
  assert.deepEqual(all(kobo([{ title: "Emma", words: [90000], last: "2026-02-01T12:00:00Z" }], { content: OLD_CONTENT, event: "" })), [{ year: "2026", title: "Emma", author: "A. Writer", pages: 300, status: "complete", read: 1 }]);
  assert.equal(all(kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z" }], { content: OLD_CONTENT, event: "" }))[0].pages, 0, "no words either: the page gives it the usual size");
});
test("a finished book without any date is in no year, but it is not lost", () => {
  const { years, undated } = booksFromKobo(kobo([{ title: "Emma" }, { title: "Kim", last: "0000-00-00T00:00:00.000" }, { title: "Begun", status: 1, percent: 50 }]));
  assert.equal(years.size, 0);
  assert.deepEqual(undated, [{ title: "Emma", author: "A. Writer", pages: 0, status: "complete" }, { title: "Kim", author: "A. Writer", pages: 0, status: "complete" }]);
});
test("a book bought and copied is not offered again when one of the two has a date", () => {
  const { years, undated } = booksFromKobo(kobo([{ title: "Emma" }, { title: "Emma", id: "bought", last: "2026-02-01T12:00:00Z" }, { title: "Kim" }, { title: "Kim", id: "bought-too" }]));
  assert.deepEqual(years.get("2026").map((b) => b.title), ["Emma"]);
  assert.deepEqual(undated.map((b) => b.title), ["Kim"]);
  assert.deepEqual(booksFromKobo(kobo([{ title: "Emma" }, { title: "Emma", id: "bought", status: 1, percent: 50, last: "2026-02-01T12:00:00Z" }])).undated.map((b) => b.title), ["Emma"], "the other copy says only that it was begun");
});
test("the table with the owner's login stays closed", () => {
  const bytes = kobo([{ title: "Emma", last: "2026-02-01T12:00:00Z" }]), text = Buffer.from(bytes.buffer), size = new DataView(bytes.buffer).getUint16(16), page = Math.floor(text.indexOf("someone@example.org") / size);
  bytes.fill(255, page * size, page * size + size); // whoever opens it falls over it
  assert.equal(all(bytes).length, 1);
});
test("what is no Kobo database says so, and a broken one never hangs", () => {
  assert.equal(isKobo(file((db) => db.exec("CREATE TABLE book (id)"))), false);
  assert.equal(isKobo(new TextEncoder().encode("SQLite format 3\0 and then nothing")), false);
  const good = kobo(Array.from({ length: 40 }, (_, i) => ({ title: "Book " + i, words: [9000, 9000], last: "2026-02-01T12:00:00Z", events: [[46, "2026-02-01T12:00:00.000", turnsOf(Array.from({ length: 60 }, (_, k) => evening("2026-01-31") + k), 5000)]] })));
  assert.equal(isKobo(good), true); assert.equal(all(good).length, 40);
  let roll = 7;
  const next = (n) => (roll = (roll * 48271) % 2147483647) % n;
  for (let i = 0; i < 300; i++) {
    const bad = good.slice(0, i % 4 ? good.length : 100 + next(good.length));
    for (let k = 0; k < 1 + i % 30; k++) bad[i % 2 ? next(bad.length) : 16 + next(200)] = next(256);
    try { all(bad); } catch (e) { assert.match(e.message, /damaged|not from a Kobo/, e.stack); }
  }
});
