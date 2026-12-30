import assert from "node:assert/strict";
import test from "node:test";
import { booksFromLicorice } from "../licorice.js";

const NOW = Date.UTC(2027, 0, 20) / 1000;
// title~author~f or percent~minutes~first day and then a letter for each next one: A is the day after, B two days later
const read = (...books) => booksFromLicorice("https://example.org/#licorice=" + books.map((b) => "/" + b).join(""), NOW);
const one = (book) => { const all = [...read(book).years.values()].flat(); assert.equal(all.length, 1); return all[0]; };

test("a finished book, one put aside and the one read last", () => {
  const got = read("Kim~Rudyard+Kipling~25~60~261220", "Emma~Jane+Austen~f~480~261216B", "Ulysses~~10~120~261219");
  assert.deepEqual([...got.years], [["2026", [
    { title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1, on: [20261216, 20261218] },
    { title: "Ulysses", author: "", pages: 1000, status: "paused", read: 0.1, on: [20261219] },
    { title: "Kim", author: "Rudyard Kipling", pages: 200, status: "reading", read: 0.25, on: [20261220] }]]]);
  assert.deepEqual(got.undated, []);
});

test("a book belongs to the year in which it was read last", () => {
  assert.deepEqual([...read("Emma~~f~480~251230ABA", "Kim~~f~60~251102").years].map(([year, books]) => [year, books.map((b) => b.title)]), [["2025", ["Kim"]], ["2026", ["Emma"]]]);
  assert.deepEqual(one("Emma~~f~480~251230ABA").on, [20251230, 20251231, 20260102, 20260103]);
});

test("a long pause is written with dashes, 52 days each", () => {
  assert.deepEqual(one("Emma~~f~480~260101-A--z").on, [20260101, 20260223, 20260729]);
});

test("the code of an old year doesn't take a book that was put aside for the one being read now", () => {
  assert.equal(one("Kim~~30~60~251202").status, "paused"); assert.equal(one("Kim~~30~60~261202").status, "reading");
});

test("titles in any language, with every sign that could be mistaken for a border", () => {
  const title = "50% / ~Ночь~ + «été» & #1, or: \"why?\"";
  assert.equal(one(encodeURIComponent(title).replaceAll("%20", "+").replaceAll("~", "%7E") + "~~f~480~261216").title, title);
});

test("the file that the app writes for a computer is read, too", () => {
  const file = '<!DOCTYPE html>\n<meta charset="utf-8">\n<meta http-equiv="refresh" content="0; url=https://wesleysmyth.github.io/portolan.koplugin/#licorice=/Emma~~f~480~261216">\n<a href="…">Open the chart</a>\n';
  assert.deepEqual([...booksFromLicorice(file, NOW).years.keys()], ["2026"]);
});

test("without an author the title is the name of a file, and often says who wrote it", () => {
  const names = { "Emma - Jane Austen": ["Emma", "Jane Austen"], "Dune_ Messiah - Herbert, Frank": ["Dune Messiah", "Frank Herbert"], "Spider-Man - A - B - Stan Lee & Steve Ditko": ["Spider-Man - A - B", "Stan Lee"],
    "Catch - 22": ["Catch - 22", ""], "Kim - Unknown": ["Kim - Unknown", ""], "Emma": ["Emma", ""], " - Emma": ["- Emma", ""] };
  for (const [name, [title, author]] of Object.entries(names)) { const got = one(encodeURIComponent(name) + "~~f~480~261216"); assert.deepEqual([got.title, got.author], [title, author]); }
  assert.equal(one("Emma+-+A+Novel~Jane+Austen~f~480~261216").title, "Emma - A Novel", "with an author the title is the real one");
});

test("where nobody knows how far a book was read, half of it is assumed", () => {
  const { read: far, status, pages } = one("Emma~~~60~261216");
  assert.deepEqual([far, status, pages], [0.5, "reading", 100]);
});

test("another file or link is not taken for one", () => {
  for (const text of ["", "Title,Author\nEmma,Jane Austen", "https://example.org/#c=abc", "licorice"]) assert.equal(booksFromLicorice(text, NOW), null);
});

test("a list of books in which somebody mentions such a link is still a list of books", () => {
  const link = "https://wesleysmyth.github.io/portolan.koplugin/#licorice=/Emma~~f~480~261216";
  for (const text of [`Title,Author,My Review\nEmma,Jane Austen,"on my chart: ${link}"\n`, `Title,Author\n"<i>Emma</i>",${link}\n`, `My chart is at ${link}`]) assert.equal(booksFromLicorice(text, NOW), null, text);
  for (const text of [link, link.slice(link.indexOf("#")), `\n<!DOCTYPE html>\n<a href="${link}">Draw</a>`]) assert.equal([...booksFromLicorice(text, NOW).years.values()][0].length, 1, text);
});

test("a link made to choke the browser is cut short", () => {
  const got = read(...Array.from({ length: 12000 }, (_, i) => `B${i}~~f~60~${i % 2 ? "261201" : ""}`));
  assert.equal(got.years.get("2026").length + got.undated.length, 5000, "as many as the page remembers for a year");
});

test("what is damaged is left out, and what is left still counts", () => {
  const got = read("Emma~~f~480~261216", "%E9~~f~480~261216", "~~f~480~261216", "Dune~~f~x~261216", "Solaris~~f~9~261216", "cut off~");
  assert.deepEqual([...got.years.values(), got.undated].flat().map((b) => b.title), ["Emma"]);
});

test("a day that can't be, because the clock was wrong, doesn't take the other days or the book with it", () => {
  assert.deepEqual(one("Emma~~f~480~261216A" + "-".repeat(7) + "B").on, [20261216, 20261217], "a day in the future");
  assert.deepEqual(one("Emma~~f~480~000101" + "-".repeat(189) + "A").on.map((d) => Math.floor(d / 10000)), [2026], "2000, long before there was such a reader");
});

test("a book without a day that can be has no year, but it isn't lost", () => {
  const got = read("Emma~Jane+Austen~f~480~", "Kim~~25~60~000101", "Dune~~f~480~280101", "Ulysses~~f~480~261345", "Walden~~f~480~261216");
  assert.deepEqual([...got.years].map(([year, books]) => [year, books.map((b) => b.title)]), [["2026", ["Walden"]]]);
  assert.deepEqual(got.undated[0], { title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1 }, "no days at all, so nobody adds them up");
  assert.deepEqual(got.undated.map((b) => [b.title, b.status]), [["Emma", "complete"], ["Kim", "paused"], ["Dune", "complete"], ["Ulysses", "complete"]]);
});

test("a reader without a single book gives an empty list, not an error", () => {
  assert.equal(booksFromLicorice("#licorice=", NOW).years.size, 0);
});
