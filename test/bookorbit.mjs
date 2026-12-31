import assert from "node:assert/strict";
import test from "node:test";
import { booksFromBookOrbit, fileOfBookOrbit } from "../bookorbit.js";
import { textOf } from "../lists.js";

const HISTORY = "finished_on,started_on,title,authors,read_number,outcome,format,pages,minutes_read,sessions,rating,where,highlights,journal_entries,book_id,removed_from_library";
const TIMELINE = "day,started_at,ended_at,duration_seconds,title,authors,library,medium,format,device,end_progress,book_id,session_id";
const cell = (v) => (v == null ? "" : /[",\n]/.test(v) ? `"${String(v).replaceAll('"', '""')}"` : v), file = (head, rows) => [head, ...rows.map((r) => r.map(cell).join(","))].join("\n") + "\n";
let number = 0;
// Lines as BookOrbit 3.14.0 writes them: one for a read that came to an end, one for each time somebody read or listened
const ended = (title, start, end, { by = "Jane Austen", pages = 400, outcome = "completed", id = 1 } = {}) => [end, start, title, by, outcome === "completed" ? 1 : null, outcome, "epub", pages, 60, 3, 4.5, "Web; KOReader", 0, 0, id, ""];
const sat = (title, day, minutes, to, { by = "Jane Austen", medium = "reading", id = 1, at = "20:00", session = ++number } = {}) => [day, `${day}T${at}:00.000Z`, `${day}T23:59:00.000Z`, minutes * 60, title, by, "Novels", medium, "epub", "kobo", to, id, session];
const history = (...rows) => file(HISTORY, rows), timeline = (...rows) => file(TIMELINE, rows);
const read = (files) => { const { years, undated } = booksFromBookOrbit(files); return { ...Object.fromEntries(years), ...(undated.length && { undated }) }; };
const one = (files) => { const all = Object.values(read(files)).flat(); assert.equal(all.length, 1); return all[0]; };

test("it knows its two files, and no others", () => {
  assert.equal(fileOfBookOrbit(history()), "history");
  assert.equal(fileOfBookOrbit("\uFEFF" + timeline()), "timeline");
  assert.equal(fileOfBookOrbit(history().replace("\n", ",cawpile_score,cawpile_kind,cawpile_c\n")), "history"); // who rates that way gets more columns
  for (const other of ["Title,Author,Date Read\nEmma,Jane Austen,2026-03-02\n", "", "title,finished_on\n" + HISTORY, "session_id,day\n"]) assert.equal(fileOfBookOrbit(other), null);
});

test("the history alone: what was given up is no finished book, and a skimmed one is neither", () => {
  const got = read({ history: history(ended("Emma", "2026-02-20", "2026-03-02"), ended("Ulysses", "2026-01-01", "2026-01-20", { by: "James Joyce", pages: 783, outcome: "abandoned" }), ended("Walden", null, "2026-02-01", { by: "Henry David Thoreau", pages: null, outcome: "skimmed" }), ended("Kim", "2025-12-01", "2025-12-30", { by: "Rudyard Kipling", pages: 200 })) });
  assert.deepEqual(got, {
    2025: [{ title: "Kim", author: "Rudyard Kipling", pages: 200, status: "complete" }],
    2026: [{ title: "Ulysses", author: "James Joyce", pages: 783, status: "abandoned" }, { title: "Walden", author: "Henry David Thoreau", pages: 0, status: "paused" }, { title: "Emma", author: "Jane Austen", pages: 400, status: "complete" }] });
});

test("both together: pages from the history, days from the timeline, and what is being read now comes last", () => {
  const files = { history: history(ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(sat("Kim", "2026-03-05", 120, 50, { by: "Rudyard Kipling", id: 2 }), sat("Emma", "2026-03-02", 40, 100), sat("Emma", "2026-02-20", 40, 30), sat("Emma", "2026-02-20", 40, 45, { at: "22:00" })) };
  assert.deepEqual(read(files), { 2026: [
    { title: "Emma", author: "Jane Austen", pages: 400, status: "complete", on: [20260220, 20260302] },
    { title: "Kim", author: "Rudyard Kipling", pages: 200, status: "reading", read: 0.5, on: [20260305] }] });
});

test("the timeline alone: the land comes from the hours, and nine tenths make a finished book", () => {
  const got = read({ timeline: timeline(sat("Emma", "2026-02-20", 240, 50), sat("Emma", "2026-02-22", 240, 97), sat("Ulysses", "2026-02-25", 60, 10, { by: "James Joyce", id: 2 }), sat("Kim", "2026-02-26", 60, 89, { by: "Rudyard Kipling", id: 3 })) });
  assert.deepEqual(got[2026].map((b) => [b.title, b.pages, b.status, b.read]), [["Emma", 412, "complete", 1], ["Ulysses", 500, "paused", 0.1], ["Kim", 56, "reading", 0.89]]);
});

test("ten hours of listening are a smaller book than ten hours of reading", () => {
  const pages = (medium) => one({ timeline: timeline(sat("Emma", "2026-02-20", 600, 100, { medium })) }).pages;
  assert.equal(pages("reading"), 500);
  assert.equal(pages("listening"), 300);
});

test("a novel and its audiobook are one island, though they have two numbers", () => {
  const files = { history: history(ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(sat("Emma", "2026-02-20", 40, 30), sat("Emma", "2026-02-24", 40, 60, { medium: "listening", id: 9 }), sat("Emma", "2026-03-02", 40, 100)) };
  assert.deepEqual(one(files).on, [20260220, 20260224, 20260302]);
});

test("a novel and its audiobook that were both finished are one island, too", () => {
  const days = [sat("Emma", "2026-02-20", 40, 30), sat("Emma", "2026-03-04", 40, 100, { medium: "listening", id: 9 })];
  for (const [start, end] of [["2026-02-22", "2026-03-04"], [null, "2026-03-02"], ["2026-02-22", "2026-03-02"]]) {
    const { pages, status, on } = one({ history: history(ended("Emma", start, end, { pages: null, id: 9 }), ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(...days.slice(0, end > "2026-03-02" ? 2 : 1)) });
    assert.deepEqual([pages, status, on], [400, "complete", end > "2026-03-02" ? [20260220, 20260304] : [20260220]]);
  }
  assert.equal(one({ history: history(ended("Emma", null, "2026-03-02", { id: 9 }), ended("Emma", null, "2026-03-02")) }).pages, 400);
  assert.equal(one({ history: history(ended("Emma", "2026-02-20", "2026-03-02"), ended("Emma", "2026-02-21", "2026-03-04", { outcome: "abandoned", id: 9 })) }).status, "complete");
});

test("who begins a book again on the day of its end reads it twice", () => {
  assert.equal(read({ history: history(ended("Emma", "2026-02-20", "2026-03-02"), ended("Emma", "2026-03-02", "2026-03-09")) })[2026].length, 2);
});

test("a finished book that is being read again has a second island", () => {
  const files = { history: history(ended("Emma", "2026-01-20", "2026-02-01")), timeline: timeline(sat("Emma", "2026-01-20", 40, 100), sat("Emma", "2026-06-01", 40, 20), sat("Emma", "2026-06-02", 40, 40)) };
  assert.deepEqual(read(files)[2026].map((b) => [b.status, b.read, b.on]), [["complete", undefined, [20260120]], ["reading", 0.4, [20260601, 20260602]]]);
});

test("who reads a book twice has two islands, each with its own days", () => {
  const files = { history: history(ended("Emma", "2026-11-01", "2026-11-03"), ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(...["2026-02-20", "2026-03-02", "2026-11-01", "2026-11-03"].map((day) => sat("Emma", day, 40, 50))) };
  assert.deepEqual(read(files)[2026].map((b) => b.on), [[20260220, 20260302], [20261101, 20261103]]);
});

test("reads without a first day share the days all the same, and one without any date gets what is left", () => {
  const days = ["2026-02-20", "2026-03-02", "2026-11-01", "2026-12-03"].map((day) => sat("Emma", day, 40, 50));
  assert.deepEqual(read({ history: history(ended("Emma", null, "2026-11-01"), ended("Emma", null, "2026-03-02")), timeline: timeline(...days) })[2026].map((b) => b.on), [[20260220, 20260302], [20261101]]);
  assert.deepEqual(read({ history: history(ended("Emma", null, null), ended("Emma", null, "2026-03-02")), timeline: timeline(...days) })[2026].map((b) => b.on), [[20260220, 20260302], [20261101, 20261203]]);
});

test("a finished book that comes last is not being read any more", () => {
  assert.equal(one({ timeline: timeline(sat("Emma", "2026-02-20", 240, 97)) }).status, "complete");
});

test("a wreck lies where the reader gave up", () => {
  const files = { history: history(ended("Ulysses", "2026-01-01", "2026-01-20", { outcome: "abandoned" })), timeline: timeline(sat("Ulysses", "2026-01-01", 40, 8), sat("Ulysses", "2026-01-20", 40, 31)) };
  assert.deepEqual([one(files).status, one(files).read, one(files).on], ["abandoned", 0.31, [20260101, 20260120]]);
  assert.equal("read" in one({ history: files.history }), false);
});

test("leafing through it before or after is no reading day, and doesn’t make a second island", () => {
  const files = { history: history(ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(sat("Emma", "2026-01-05", 40, 1), sat("Emma", "2026-02-20", 40, 100), sat("Emma", "2026-02-27", 0.5, 100), sat("Emma", "2026-06-01", 40, 12)) };
  assert.deepEqual(one(files).on, [20260220]);
});

test("a history of 2026 with a timeline of all years: the books of 2025 count, too", () => {
  const files = { history: history(ended("Emma", "2026-02-20", "2026-03-02")), timeline: timeline(sat("Kim", "2025-05-05", 240, 100, { id: 2 }), sat("Emma", "2026-02-20", 40, 100)) };
  assert.deepEqual(Object.entries(read(files)).map(([year, books]) => [year, books.map((b) => b.title + " " + b.status)]), [["2025", ["Kim complete"]], ["2026", ["Emma complete"]]]);
});

test("a read without a date goes to its last reading day, or waits for a year if there is none", () => {
  const undated = history(ended("Emma", null, null), ended("Kim", null, null, { by: "Rudyard Kipling", pages: 200, id: 2 }));
  assert.deepEqual(read({ history: undated, timeline: timeline(sat("Emma", "2026-02-20", 40, 100)) }), {
    2026: [{ title: "Emma", author: "Jane Austen", pages: 400, status: "complete", on: [20260220] }], undated: [{ title: "Kim", author: "Rudyard Kipling", pages: 200, status: "complete" }] });
});

test("a book that is not mentioned in the timeline, like a printed one, has no days, but its place", () => {
  const got = read({ history: history(ended("Emma", "2026-02-20", "2026-03-02"), ended("Kim", null, "2026-02-25", { id: 2 })), timeline: timeline(sat("Emma", "2026-02-20", 40, 100)) });
  assert.deepEqual(got[2026].map((b) => [b.title, b.on]), [["Kim", undefined], ["Emma", [20260220]]]);
});

test("where no position was written down the hours still make no giant", () => {
  const book = one({ timeline: timeline(sat("Emma", "2026-02-20", 120, null)) });
  assert.deepEqual([book.pages, book.status, "read" in book], [100, "reading", false]);
});

test("two books ended on one day lie in the order in which they were read", () => {
  const files = (...rows) => ({ history: history(ended("Kim", "2026-03-02", "2026-03-02", { id: 2 }), ended("Emma", "2026-03-02", "2026-03-02")), timeline: timeline(...rows) });
  assert.deepEqual(read(files(sat("Emma", "2026-03-02", 40, 100, { at: "08:00" }), sat("Kim", "2026-03-02", 40, 100, { id: 2, at: "20:00" })))[2026].map((b) => b.title), ["Emma", "Kim"]);
  assert.deepEqual(read(files(sat("Emma", "2026-03-02", 40, 100, { at: "20:00" }), sat("Kim", "2026-03-02", 40, 100, { id: 2, at: "08:00" })))[2026].map((b) => b.title), ["Kim", "Emma"]);
});

test("a skimmed book that comes last is not the one being read now", () => {
  assert.equal(one({ history: history(ended("Walden", null, "2026-02-01", { outcome: "skimmed" })) }).status, "paused");
});

test("ten minutes make a book, less doesn’t, and a line without a title is none", () => {
  assert.deepEqual(read({ timeline: timeline(sat("Emma", "2026-02-20", 9, 5), sat(null, "2026-02-20", 90, 5)) }), {});
  assert.equal(one({ timeline: timeline(sat("Emma", "2026-02-20", 10, 5)) }).title, "Emma");
});

test("the first author counts, commas and quotes stay whole, also after Excel in Europe", () => {
  const files = { history: history(ended('Good, "Omens"', "2026-02-20", "2026-03-02", { by: "Terry Pratchett; Neil Gaiman" })) };
  assert.deepEqual([one(files).title, one(files).author], ['Good, "Omens"', "Terry Pratchett"]);
  assert.equal(one({ history: history(ended("Why We Can’t Wait", null, "2026-03-02", { by: "Martin Luther King, Jr." })) }).author, "Martin Luther King, Jr.");
  const excel = textOf(new TextEncoder().encode(history(ended("Emma", "20.02.2026", "02.03.2026", { by: "Jane Austen" })).replaceAll(",", ";")));
  assert.equal(fileOfBookOrbit(excel), "history");
  assert.deepEqual(read({ history: excel }), { 2026: [{ title: "Emma", author: "Jane Austen", pages: 400, status: "complete" }] });
});
