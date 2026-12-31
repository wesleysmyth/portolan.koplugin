import assert from "node:assert/strict";
import test from "node:test";
import { booksFromKindle } from "../kindle.js";
import { booksFromReadest } from "../readest.js";
import { filesIn } from "../zip.js";
import { zip } from "./zipped.mjs";

process.env.TZ = "America/New_York";

const at = (day, clock = "20:00") => Date.parse(`${day}T${clock}:00-05:00`);
// A book in library.json. The number of a book is its title here.
const kept = (title, more = {}) => ({ hash: title, format: "EPUB", title, author: "Jane Austen", createdAt: 1, updatedAt: at("2026-12-01"), progress: [100, 400], ...more });
const finished = (day) => ({ readingStatus: "finished", readingStatusUpdatedAt: at(day), progress: [400, 400] });
// An evening with a book: as many minutes, a page for each.
const evening = (bookMd5, day, minutes = 30, page = 1, totalPages = 400) => Array.from({ length: minutes }, (_, i) => ({ bookMd5, page: page + i, startTime: at(day) / 1000 + i * 60, duration: 60, totalPages }));
const stats = (...evenings) => { const events = evenings.flat().sort((a, b) => a.startTime - b.startTime); return { books: [...new Set(events.map((e) => e.bookMd5))].map((bookMd5) => ({ bookMd5, title: bookMd5, authors: "Jane Austen" })), events }; };
const backup = (library, statistics, more = {}) => new Blob([zip({ "library.json": JSON.stringify(library, null, 2), "settings.json": "{}", ...(statistics && { "statistics.json": JSON.stringify(statistics) }), ...more })]);
const read = async (...of) => { const { years } = await booksFromReadest(backup(...of)); return Object.fromEntries(years); };
const one = async (...of) => { const all = Object.values(await read(...of)).flat(); assert.equal(all.length, 1); return all[0]; };

test("a year from a backup: pages, days, how far, and the ship for the book read last", async () => {
  const library = [kept("Emma", finished("2026-02-03")), kept("Persuasion", { readingStatus: "abandoned", progress: [60, 240] }), kept("Lady Susan", { progress: [50, 100] })];
  assert.deepEqual(await read(library, stats(evening("Emma", "2026-02-01"), evening("Emma", "2026-02-03"), evening("Persuasion", "2026-03-01"), evening("Lady Susan", "2026-04-01"))), { 2026: [
    { title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1, on: [20260201, 20260203] },
    { title: "Persuasion", author: "Jane Austen", pages: 240, status: "paused", read: 0.25, on: [20260301] },
    { title: "Lady Susan", author: "Jane Austen", pages: 100, status: "reading", read: 0.5, on: [20260401] }] });
});

test("what Readest calls On hold is no wreck, and stays put aside even if it was read last", async () => {
  assert.equal((await one([kept("Emma", { readingStatus: "abandoned" })], stats(evening("Emma", "2026-02-01")))).status, "paused");
});

test("a book on its last pages is finished without a mark, one marked as unread goes by the pages, too", async () => {
  const status = async (more) => (await one([kept("Emma", more)], stats(evening("Emma", "2026-02-01")))).status;
  assert.equal(await status({ progress: [360, 400] }), "complete");
  assert.equal(await status({ progress: [359, 400] }), "reading");
  assert.equal(await status({ readingStatus: "unread", progress: [390, 400] }), "complete");
  assert.equal((await one([kept("Emma", { ...finished("2026-02-01"), progress: [10, 400] })], stats(evening("Emma", "2026-02-01")))).status, "complete", "marked by hand");
});

test("a finished book without reading days stands where it was marked", async () => {
  const library = [kept("Emma", finished("2025-12-31")), kept("Persuasion", finished("2026-01-01")), kept("Lady Susan")];
  assert.deepEqual(await read(library), { 2025: [{ title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1 }], 2026: [{ title: "Persuasion", author: "Jane Austen", pages: 400, status: "complete", read: 1 }] });
  assert.deepEqual(Object.keys(await read(library.slice(0, 1), stats(evening("Emma", "2026-05-01", 2)))), ["2025"], "who looks something up later has not read it again");
  assert.equal((await one(library.slice(0, 1), stats(evening("Emma", "2026-05-01", 2)))).on, undefined);
  assert.equal((await one([kept("Emma", finished("2026-03-01"))], stats(evening("Emma", "2026-02-01", 9)))).on, undefined, "a glance is no day of reading");
  assert.deepEqual(await read([kept("Emma")], stats(evening("Emma", "2026-02-01", 9))), {}, "and no book");
  assert.deepEqual(await read([kept("Emma", { readingStatus: "abandoned", readingStatusUpdatedAt: at("2026-02-01") })]), {}, "On hold is no end");
});

test("a finished book of which nobody knows when waits for a year", async () => {
  const { years, undated } = await booksFromReadest(backup([kept("Emma", { readingStatus: "finished" }), kept("Persuasion"), kept("Lady Susan", { readingStatus: "abandoned" })], stats()));
  assert.equal(years.size, 0);
  assert.deepEqual(undated, [{ title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1 }]);
});

test("an audiobook has hours, not thousands of pages", async () => {
  for (const format of ["ABS", "M4B", "OPDSAUDIO", "BOOKORBIT"]) {
    const { pages, status } = await one([kept("Emma", { ...finished("2026-02-01"), format, duration: 36000, progress: [36000, 36000] })]);
    assert.deepEqual([pages, status], [300, "complete"], format);
  }
  assert.equal((await one([kept("Emma", { ...finished("2026-02-01"), format: "M4B", progress: [35000, 36000] })])).pages, 300, "without its length");
  assert.deepEqual((await booksFromReadest(backup([kept("Emma", { format: "ABS", progress: [35000, 36000] }), kept("Persuasion", { format: "ABS", progress: [3500, 36000] }), kept("Lady Susan", { format: "ABS", progress: [0, 0] })]))).undated.map((b) => [b.title, b.pages]), [["Emma", 300]], "heard to the end, but nobody knows when");
  assert.equal((await one([kept("Emma", { hash: "a1", format: "M4B", progress: [2000, 36000] }), kept("Emma")], stats(evening("Emma", "2026-02-01")))).read, 0.25, "its seconds say nothing about the pages of the novel");
});

test("an ebook from Audiobookshelf has pages", async () => {
  for (const kind of [{ absMediaType: "ebook" }, { metadata: { absMediaType: "ebook" } }]) { // it stands in either place
    const { pages, status, read: far } = await one([kept("Emma", { format: "ABS", ...kind })], stats(evening("Emma", "2026-02-01")));
    assert.deepEqual([pages, status, far], [400, "reading", 0.25]);
  }
});

test("who looks something up in January doesn't take the book along into the new year", async () => {
  const library = [kept("Emma", finished("2026-12-20"))], first = evening("Emma", "2026-12-20", 30).map((e) => ({ ...e, startTime: e.startTime - 3600 }));
  assert.deepEqual(await read(library, stats(first, evening("Emma", "2027-01-02", 9))), { 2026: [{ title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1, on: [20261220] }] });
  assert.deepEqual((await read(library, stats(first, evening("Emma", "2027-01-02", 10))))[2027][0].on, [20261220, 20270102], "read again");
});

test("the library knows the title better than the statistics, which also know books that are gone", async () => {
  const statistics = stats(evening("a1", "2026-02-01", 30, 200, 300), evening("b2", "2026-03-01", 30, 271, 300));
  statistics.books[1].title = "Persuasion";
  assert.deepEqual((await read([kept("Emma", { hash: "a1", deletedAt: 5 })], statistics))[2026].map((b) => [b.title, b.pages, b.status, b.read]), [["Emma", 400, "paused", 0.25], ["Persuasion", 300, "complete", 1]]);
  assert.equal((await one([kept("Emma", { progress: null, pageCount: 380 })], stats(evening("Emma", "2026-02-01", 30, 100, 400)))).read, 129 / 400, "the last page that was open");
  assert.equal((await one([kept("Emma", { ...finished("2026-02-01"), progress: null, pageCount: 380 })])).pages, 380);
});

test("two files of the same book are one island", async () => {
  const library = [kept("Emma", { hash: "a1", format: "PDF", progress: [30, 500] }), kept("Emma", { hash: "b2", ...finished("2026-03-01") })];
  const { pages, status, on } = await one(library, stats(evening("a1", "2026-02-01"), evening("b2", "2026-03-01")));
  assert.deepEqual([pages, status, on], [400, "complete", [20260201, 20260301]]);
  library[0].readingStatus = "abandoned";
  assert.equal((await one(library, stats(evening("a1", "2026-02-01"), evening("b2", "2026-03-01")))).status, "complete");
});

test("the first author, in the usual order", async () => {
  for (const [author, want] of [["Le Guin, Ursula K.", "Ursula K. Le Guin"], ["Martin Luther King, Jr.", "Martin Luther King, Jr."], ["Austen, Jane", "Jane Austen"], ["Neil Gaiman, Terry Pratchett", "Neil Gaiman"], ["Neil Gaiman\nTerry Pratchett", "Neil Gaiman"], ["Ann Leckie, Bo Li, and Cy Twombly", "Ann Leckie"], ["Neil Gaiman and Terry Pratchett", "Neil Gaiman and Terry Pratchett"], ["Unknown", ""], [undefined, ""]])
    assert.equal((await one([kept("Emma", { ...finished("2026-02-01"), author })])).author, want);
});

test("says whether the backup has reading days", async () => {
  assert.equal((await booksFromReadest(backup([], stats()))).days, true);
  assert.equal((await booksFromReadest(backup([]))).days, false);
});

test("other zip files, settings alone, and damage", async () => {
  assert.equal(await booksFromReadest(new Blob([zip({ "xl/workbook.xml": "<a/>" })])), null);
  assert.equal(await booksFromReadest(new Blob([zip({ "library.json": "[]" }).subarray(0, 40)])), null);
  await assert.rejects(booksFromReadest(new Blob([zip({ "settings.json": "{}" })])), /only the settings.*Library/);
  await assert.rejects(booksFromReadest(new Blob([zip({ "library.json": "[{" })])), /damaged/);
});

test("no book file is read, however large the backup is", async () => {
  const file = backup([kept("Emma", finished("2026-02-01"))], stats(evening("Emma", "2026-02-01")), { "Emma/Emma.epub": "x".repeat(3e6) }), asked = [];
  const large = new Blob([zip({ "library.json": JSON.stringify([kept("Emma", finished("2026-02-01"))]), "Emma/Emma.epub": "x".repeat(3e6), "Emma/cover.png": "y".repeat(3e6) }, { method: 0 })]);
  const spy = { size: large.size, slice: (from, to) => { asked.push(to - from); return large.slice(from, to); } };
  assert.equal((await booksFromReadest(spy)).years.get("2026").length, 1);
  assert.ok(asked.reduce((a, b) => a + b, 0) < 7e4, `${asked}`);
  assert.equal((await booksFromReadest(file)).years.get("2026").length, 1);
});

test("a backup of more than 4 GB says elsewhere where its list is", async () => {
  const small = zip({ "library.json": JSON.stringify([kept("Emma", finished("2026-02-01"))]) }), end = small.length - 22, view = new DataView(small.buffer, small.byteOffset), GAP = 5 * 2 ** 30; // so many bytes of books that nobody may ask for
  const size = view.getUint32(end + 12, true), from = view.getUint32(end + 16, true), record = new DataView(new ArrayBuffer(56 + 20));
  record.setUint32(0, 0x06064b50, true); record.setBigUint64(32, 1n, true); record.setBigUint64(40, BigInt(size), true); record.setBigUint64(48, BigInt(from + GAP), true);
  record.setUint32(56, 0x07064b50, true); record.setBigUint64(64, BigInt(end + GAP), true);
  const last = small.slice(end); new DataView(last.buffer).setUint32(16, 0xffffffff, true);
  const head = new Blob([small.slice(0, from)]), tail = new Blob([small.slice(from, end), record, last]);
  const file = { size: from + GAP + tail.size, slice: (a, b) => { if (b <= from) return head.slice(a, b); if (a >= from + GAP) return tail.slice(a - from - GAP, b - from - GAP); const lead = from + GAP - a; assert.ok(a >= from && lead < 1e5, "asked for a book"); return new Blob([new Uint8Array(lead), tail.slice(0, b - from - GAP)]); } };
  assert.deepEqual([...(await filesIn(file)).keys()], ["library.json"]);
  assert.equal((await booksFromReadest(file)).years.get("2026")[0].title, "Emma");
});

test("the history of a Kindle is no backup of Readest", async () => {
  await assert.rejects(booksFromKindle(backup([])), /no reading history of a Kindle/);
});
