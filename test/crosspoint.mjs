import assert from "node:assert/strict";
import test from "node:test";
import { booksFromCrossPoint } from "../crosspoint.js";
import { textOf } from "../lists.js";

const NOW = Date.UTC(2027, 0, 20) / 1000, HOUR = 3600, ID = "0123456789abcdef0123456789abcdef";
// A line as ReadingSessionLog.cpp writes it. when: in the time of the reader's own zone, tz: minutes from UTC
const line = (title, when, secs, from, to, { tz = 60, path = `/Books/${title}.epub`, doc = ID, ...more } = {}) => JSON.stringify({ doc, start: Date.parse(when + "Z") / 1000 - tz * 60, secs, tz, from, to, title, ...(path && { path }), ...more });
const read = (...lines) => booksFromCrossPoint(lines.join("\n") + "\n", NOW);
const seen = ({ years }) => Object.fromEntries([...years].map(([year, books]) => [year, books.map((b) => `${b.title}: ${b.status}`)]));
const one = (...lines) => { const all = [...read(...lines).years.values()].flat(); assert.equal(all.length, 1); return all[0]; };

test("a finished book, one put aside and the one read last", () => {
  const got = read(line("Emma", "2026-12-16T21:00", 4 * HOUR, 0, 5000), line("Emma", "2026-12-18T21:00", 4 * HOUR, 5000, 10000), line("Ulysses", "2026-12-19T21:00", 2 * HOUR, 0, 1000), line("Kim", "2026-12-20T21:00", HOUR, 0, 2500));
  assert.deepEqual([...got.years], [["2026", [
    { title: "Emma", author: "", pages: 400, status: "complete", read: 1, on: [20261216, 20261218] },
    { title: "Ulysses", author: "", pages: 1000, status: "paused", read: 0.1, on: [20261219] },
    { title: "Kim", author: "", pages: 200, status: "reading", read: 0.25, on: [20261220] }]]]);
  assert.deepEqual(got.undated, []);
});

test("the land is that of the whole book, also when the history began in its middle", () => {
  assert.equal(one(line("Emma", "2026-12-16T21:00", 2 * HOUR, 7500, 10000)).pages, 400);
});

test("a few minutes at one place don’t make a giant", () => {
  assert.ok(one(line("Emma", "2026-12-16T21:00", 900, 5000, 5000)).pages < 300);
});

test("who stops at the notes has finished the book, who stops before has not", () => {
  assert.deepEqual(seen(read(line("Emma", "2026-12-16T21:00", HOUR, 0, 9000), line("Kim", "2026-12-17T21:00", HOUR, 0, 8999), line("Dracula", "2026-12-18T21:00", HOUR, 0, 100))), { 2026: ["Emma: complete", "Kim: paused", "Dracula: reading"] });
});

test("books stand in the order of finishing, not of beginning, and the lines may be out of order", () => { // a clock that is put right goes back
  const lines = [line("Emma", "2026-12-18T21:00", HOUR, 5000, 9500), line("Kim", "2026-12-17T21:00", HOUR, 0, 10000), line("Emma", "2026-12-16T21:00", HOUR, 0, 5000)];
  assert.deepEqual(read(...lines).years.get("2026").map((b) => [b.title, b.pages, b.read, b.on]), [["Kim", 50, 1, [20261217]], ["Emma", 105, 1, [20261216, 20261218]]]);
});

test("who goes back some chapters in a book has read on that day, too", () => {
  assert.deepEqual(one(line("Emma", "2026-12-16T21:00", 3 * HOUR, 0, 6000), line("Emma", "2026-12-17T21:00", HOUR, 1000, 2500)).on, [20261216, 20261217]);
});

test("the evening belongs to the day where the reader was, wherever this page is opened", () => {
  const before = process.env.TZ;
  try {
    for (const zone of ["Pacific/Auckland", "America/Los_Angeles"]) {
      process.env.TZ = zone;
      assert.deepEqual(one(line("Emma", "2026-12-31T23:30", HOUR, 0, 500, { tz: -300 })).on, [20261231]);
      assert.deepEqual(one(line("Emma", "2027-01-01T00:30", HOUR, 500, 900, { tz: 60 })).on, [20270101]);
    }
  } finally { if (before === undefined) delete process.env.TZ; else process.env.TZ = before; }
});

test("where nobody has set a zone the reader writes 0, then the zone of the browser counts", () => {
  const before = process.env.TZ;
  try { process.env.TZ = "America/Los_Angeles"; assert.deepEqual(one(line("Emma", "2026-12-17T04:00", HOUR, 0, 500, { tz: 0 })).on, [20261216]); }
  finally { if (before === undefined) delete process.env.TZ; else process.env.TZ = before; }
});

test("looking something up in January doesn’t carry a finished book into the new year", () => {
  const done = [line("Emma", "2026-12-16T21:00", 4 * HOUR, 0, 6000), line("Emma", "2026-12-20T21:00", 3 * HOUR, 6000, 10000)];
  assert.deepEqual(one(...done, line("Emma", "2027-01-03T21:00", 600, 2000, 2050)).on, [20261216, 20261220]);
  const again = one(...done, line("Emma", "2027-01-03T21:00", 5 * HOUR, 0, 8000)); // read a second time
  assert.deepEqual([again.on, again.pages, again.status], [[20261216, 20261220, 20270103], 350, "complete"]);
});

test("a book opened by mistake is no island, a short look no day", () => {
  assert.deepEqual(seen(read(line("Emma", "2026-12-16T21:00", 599, 0, 200))), {});
  assert.deepEqual(one(line("Emma", "2026-12-16T21:00", HOUR, 0, 200), line("Emma", "2026-12-17T21:00", 59, 200, 200)).on, [20261216]);
  assert.deepEqual(one(line("Emma", "2026-12-16T21:00", HOUR, 0, 200), line("Emma", "2026-12-17T21:00", 40, 200, 210), line("Emma", "2026-12-17T22:00", 40, 210, 220)).on, [20261216, 20261217]);
});

test("a clock that was wrong makes no days", () => {
  assert.deepEqual(one(line("Emma", "2001-01-01T21:00", HOUR, 0, 200), line("Emma", "2026-12-16T21:00", HOUR, 200, 400), line("Emma", "2031-12-16T21:00", HOUR, 400, 600)).on, [20261216]);
});

test("a line cut off by an empty battery is left out, the others count", () => {
  assert.deepEqual(one(line("Emma", "2026-12-16T21:00", HOUR, 0, 200).slice(0, -20), "", line("Emma", "2026-12-17T21:00", HOUR, 200, 400), '{"doc":"' + ID + '","start":"x"}', "null", `{"doc":"${ID}","start":${Date.UTC(2026, 11, 17, 12) / 1000},"tz":60,"title":"Emma"}`, line("Emma", "2026-12-18T21:00", HOUR, 400, 600).slice(0, -1)).on, [20261217]);
});

test("a line cut off inside a letter spoils no other title", () => { // an É has two bytes
  const bytes = (text) => new TextEncoder().encode(text), half = bytes(line("É", "2026-12-16T21:00", HOUR, 0, 200)), cut = half.slice(0, half.indexOf(0xc3) + 1);
  const file = new Uint8Array([...cut, 10, ...bytes(line("Les Misérables", "2026-12-17T21:00", HOUR, 0, 200))]);
  assert.deepEqual(seen(booksFromCrossPoint(textOf(file), NOW)), { 2026: ["Les Misérables: reading"] });
});

test("a book is one island also after its file or its number has changed", () => { // the number depends on a setting of the sync
  const got = one(line("Emma", "2026-12-16T21:00", HOUR, 0, 5000), line("EMMA", "2026-12-17T21:00", HOUR, 5000, 10000, { doc: "f".repeat(32), path: "/Read/Emma - Jane Austen.epub" }));
  assert.deepEqual([got.author, got.on], ["Jane Austen", [20261216, 20261217]]);
});

test("the author comes from the name of the file, where that is title and author", () => {
  const by = (title, path) => { const { author } = one(line(title, "2026-12-16T21:00", HOUR, 0, 5000, { path })); return author; };
  assert.equal(by("Dracula", "/Books/Dracula - Bram Stoker.epub"), "Bram Stoker");
  assert.equal(by("Dracula", "/Bram Stoker - Dracula.epub"), "Bram Stoker");
  assert.equal(by("Dracula", "/Stoker, Bram - Dracula.epub"), "Bram Stoker");
  assert.equal(by("Good Omens", "/Good Omens - Neil Gaiman & Terry Pratchett.epub"), "Neil Gaiman");
  assert.equal(by("Good Omens", "/Good Omens - Neil Gaiman, Terry Pratchett.epub"), "Neil Gaiman");
  assert.equal(by("Emma: A Novel", "/Austen/Emma_ A Novel - Jane Austen.epub"), "Jane Austen"); // calibre writes _ for a sign that a file name can’t have
  assert.equal(by("Catch - 22", "/Catch - 22 - Joseph Heller.epub"), "Joseph Heller");
  for (const path of ["/Dracula.epub", "/Dracula - 2.epub", "/Dracula - Unknown.epub", "/Books - Dracula by Bram Stoker.epub", "/Dracula - Bram Stoker/book.epub", "/Dracula - .epub", "/Dracula - Deluxe Edition.epub", null]) assert.equal(by("Dracula", path), "", path);
});

test("the author is found also where the reader has cut a long title", () => { // after 80 bytes, a Japanese letter has three
  const long = "吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ";
  for (const [title, name] of [[long.slice(0, 26), `${long} - 夏目漱石`], ["The Life and Strange Surprizing Adventures of Robinson Crusoe, of York, Mariner: ", "Daniel Defoe - The Life and Strange Surprizing Adventures of Robinson Crusoe, of York, Mariner_ Who Lived Eight and Twenty Years"]])
    assert.match(one(line(title, "2026-12-16T21:00", HOUR, 0, 5000, { path: `/${name}.epub` })).author, /^(夏目漱石|Daniel Defoe)$/);
  assert.equal(one(line("Emma", "2026-12-16T21:00", HOUR, 0, 5000, { path: "/Emma Brown - Clare Boylan.epub" })).author, ""); // a short title was not cut
});

test("a book without a title is called like its file", () => {
  assert.equal(one(line("", "2026-12-16T21:00", HOUR, 0, 5000, { path: "/Books/notes_on_whales.txt" })).title, "notes on whales");
  assert.deepEqual(seen(read(line("", "2026-12-16T21:00", HOUR, 0, 5000, { path: null }))), {});
});

test("the lines that CrossPoint 2.1.0 wrote itself, on two evenings in an emulated X3", () => { // all others here are made after its source code
  const text = `{"doc":"3aace9e9635f97b0ace91bbcb976b3ff","start":1798317016,"secs":333,"tz":0,"from":0,"to":5000,"title":"The Lamp","path":"/The Lamp - Ada Keeper.epub","clk":1}
{"doc":"3aace9e9635f97b0ace91bbcb976b3ff","start":1798404315,"secs":288,"tz":0,"from":0,"to":5000,"title":"The Lamp","path":"/The Lamp - Ada Keeper.epub","clk":1}
`, before = process.env.TZ;
  try { process.env.TZ = "UTC"; assert.deepEqual([...booksFromCrossPoint(text, NOW).years], [["2026", [{ title: "The Lamp", author: "Ada Keeper", pages: 9, status: "reading", read: 0.5, on: [20261226, 20261227] }]]]); }
  finally { if (before === undefined) delete process.env.TZ; else process.env.TZ = before; }
});

test("other files are left to the others", () => {
  for (const text of ["", "Title,Author\nEmma,Jane Austen\n", '{"timeline":[]}', '{"doc":"short","start":1}\n', "[1]\n{}\n"]) assert.equal(booksFromCrossPoint(text, NOW), null);
  assert.equal(booksFromCrossPoint(line("Emma", "2001-12-16T21:00", HOUR, 0, 5000), NOW).years.size, 0); // the right file, but nothing in it
});
