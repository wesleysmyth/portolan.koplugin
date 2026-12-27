import assert from "node:assert/strict";
import test from "node:test";
import { booksFromLibby } from "../libby.js";

const NOW = new Date(2026, 11, 27, 12).getTime(), HEAD = "cover,title,author,publisher,isbn,timestamp,activity,details,library";
const line = (title, author, when, activity, details = "") => `https://img.example/1.jpg,"${title}",${author},Invented House,9780000000017,"${when}",${activity},${details},Invented County Library`;
const sheet = (...lines) => booksFromLibby([HEAD, ...lines].join("\r\n") + "\r\n", NOW);
const seen = ({ years }) => Object.fromEntries([...years].map(([year, books]) => [year, books.map((b) => `${b.title}: ${b.status}`)]));

test("a returned loan is a book of the year it went back in, in the order of returning", () => {
  const got = sheet(line("Emma", "Jane Austen", "March 20, 2026 9:05", "Returned"), line("Dracula", "Bram Stoker", "January 03, 2026 18:22", "Returned"),
    line("Emma", "Jane Austen", "March 01, 2026 18:22", "Borrowed", "21 days"), line("Dracula", "Bram Stoker", "December 20, 2025 18:22", "Borrowed", "21 days"));
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete", "Emma: complete"] });
  assert.deepEqual(got.years.get("2026")[0], { title: "Dracula", author: "Bram Stoker", pages: 0, status: "complete" });
  assert.deepEqual(got.undated, []);
});

test("a loan without a return ended when its days were over", () => { // nobody could tell us whether Libby writes a line then, and an export of loans alone has none
  const got = sheet(line("Emma", "Jane Austen", "December 20, 2025 18:22", "Borrowed", "21 days"), line("Dracula", "Bram Stoker", "December 01, 2025 18:22", "Borrowed", " 14 days "));
  assert.deepEqual(seen(got), { 2025: ["Dracula: complete"], 2026: ["Emma: complete"] });
});

test("a loan that still runs is being read, and a renewal counts from the day of renewing", () => { // help.overdrive.com/0260.html
  const got = sheet(line("Emma", "Jane Austen", "December 15, 2026 10:00", "Borrowed", "21 days"), line("Dracula", "Bram Stoker", "December 01, 2026 10:00", "Borrowed", "14 days"),
    line("Dracula", "Bram Stoker", "December 14, 2026 10:00", "Renewed", "14 days"), line("Middlemarch", "George Eliot", "December 01, 2026 11:00", "Borrowed", "14 days"), line("Middlemarch", "George Eliot", "December 12, 2026 11:00", "Renewed", "14 days"), line("Kidnapped", "Robert Louis Stevenson", "December 01, 2026 10:00", "Borrowed", "14 days"));
  assert.deepEqual(seen(got), { 2026: ["Kidnapped: complete", "Middlemarch: complete", "Dracula: reading", "Emma: reading"] });
});

test("early next year a loan that runs belongs to the new year", () => {
  const got = booksFromLibby([HEAD, line("Emma", "Jane Austen", "December 30, 2026 10:00", "Borrowed", "21 days")].join("\n"), new Date(2027, 0, 2).getTime());
  assert.deepEqual(seen(got), { 2027: ["Emma: reading"] });
});

test("a hold alone is no book", () => {
  const got = sheet(line("Emma", "Jane Austen", "March 20, 2026 9:05", "Placed on hold"), line("Dracula", "Bram Stoker", "March 20, 2026 9:05", "Returned"));
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete"] });
});

test("a book borrowed twice, or read and heard, is one island at its last day", () => {
  const got = sheet(line("Emma", "Jane Austen", "March 01, 2026 9:05", "Returned"), line("Dracula", "Bram Stoker", "April 01, 2026 9:05", "Returned"), line("EMMA", "Jane Austen", "May 01, 2026 9:05", "Returned"));
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete", "Emma: complete"] });
});

test("borrowed and given back in the same minute is given back, however the lines are sorted", () => {
  const lines = [line("Emma", "Jane Austen", "December 20, 2026 9:05", "Returned"), line("Emma", "Jane Austen", "December 20, 2026 9:05", "Borrowed", "21 days")];
  for (const some of [lines, lines.toReversed()]) assert.deepEqual(seen(sheet(...some)), { 2026: ["Emma: complete"] });
});

test("given back in the morning and borrowed again five minutes later is still being read", () => {
  for (const [back, again] of [["December 20, 2026 9:05", "December 20, 2026 9:10"], ["12/20/26 9:05", "12/20/26 9:10"]])
    assert.deepEqual(seen(sheet(line("Emma", "Jane Austen", again, "Borrowed", "21 days"), line("Emma", "Jane Austen", back, "Returned"))), { 2026: ["Emma: reading"] });
});

test("the old history of OverDrive has no loan period, so the day of borrowing counts", () => {
  assert.deepEqual(seen(sheet(line("Emma", "Jane Austen", "October 14, 2017 0:34", "Borrowed"))), { 2017: ["Emma: complete"] });
});

test("dates also come as Excel writes them back, and as in other exports", () => {
  for (const when of ["10/14/25 0:34", "10/14/2025 0:34", "14/10/2025 0:34", "2025-10-14T12:34:00Z", "2025-10-14 0:34", "Oct 14, 2025 0:34"]) assert.deepEqual(seen(sheet(line("Emma", "Jane Austen", when, "Returned"))), { 2025: ["Emma: complete"] }, when);
});

test("a book without a readable date is counted, once", () => {
  const got = sheet(line("Emma", "Jane Austen", "", "Returned"), line("Emma", "Jane Austen", "soon", "Borrowed", "21 days"), line("Dracula", "Bram Stoker", "", "Borrowed", "21 days"), line("Dracula", "Bram Stoker", "March 20, 2026 9:05", "Returned"));
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete"] });
  assert.deepEqual(got.undated, [{ title: "Emma", author: "Jane Austen", pages: 0, status: "complete" }]);
});

test("lines without a date don't mix up the others", () => {
  const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October"], lines = months.flatMap((m, i) => [line(`Book ${i}`, "Somebody", `${m} 05, 2026 9:05`, "Returned"), line(`Lost ${i}`, "Somebody", "", "Returned")]);
  const got = sheet(...lines.toReversed()); // Libby writes the newest line first
  assert.deepEqual(seen(got), { 2026: months.map((_, i) => `Book ${i}: complete`) });
  assert.equal(got.undated.length, 10);
});

test("a month in another language is no January", () => {
  const got = sheet(line("Emma", "Jane Austen", "Mai 05, 2026 9:05", "Returned"));
  assert.deepEqual([seen(got), got.undated.map((b) => b.title)], [{}, ["Emma"]]);
});

test("the data export says the same, and which loans were magazines", () => {
  const entry = (text, author, when, activity, details, format = "ebook") => ({ cover: { contentType: "image/jpeg", url: "https://img.example/1.jpg", title: text, format }, title: { text, url: "https://share.example/title/1", titleId: "1" },
    author, publisher: "Invented House", timestamp: new Date(...when).getTime(), activity, ...(details && { details }), library: { text: "Invented County Library", key: "invented" } });
  const got = booksFromLibby(JSON.stringify({ version: 1, timeline: [entry("Emma", "Jane Austen", [2026, 11, 20, 9], "Borrowed", " 21 days "), entry("Dracula", "Bram Stoker", [2026, 2, 20, 9], "Returned", "", "audiobook"), entry("Invented Weekly", "", [2026, 2, 21, 9], "Returned", "", "magazine")] }), NOW);
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete", "Emma: reading"] });
});

test("columns are found by name, in any order and however they are written", () => {
  const got = booksFromLibby("Activity;Timestamp;Title;Author\nReturned;March 20, 2026 9:05;Emma;Jane Austen\n", NOW);
  assert.deepEqual(seen(got), { 2026: ["Emma: complete"] });
});

test("only the first author gives an island its land", () => {
  assert.equal(sheet(line("Good Omens", '"Terry Pratchett, Neil Gaiman"', "March 20, 2026 9:05", "Returned")).years.get("2026")[0].author, "Terry Pratchett");
});

test("other files are none of its business", () => {
  for (const text of ["Title,Author,Date Read\nEmma,Jane Austen,2026-03-02\n", "", "{", '{"books":[]}', "null", "[]", '{"timeline":5}']) assert.equal(booksFromLibby(text, NOW), null, text);
});

test("damaged entries don't stop it", () => {
  const got = booksFromLibby('{"timeline":[null,5,{},{"title":null,"timestamp":1},{"title":{"text":"Emma"},"timestamp":1774000000000,"activity":"Returned"},{"title":{"text":7},"author":9,"timestamp":{},"activity":[]}]}', NOW);
  assert.deepEqual(seen(got), { 2026: ["Emma: complete"] });
});
