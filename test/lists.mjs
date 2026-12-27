// usage: node --test test/lists.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { booksFrom, frontYear, pack, parseCsv, sheetOf, unpack } from "../lists.js";

const GOODREADS = `Book Id,Title,Author,Author l-f,Additional Authors,ISBN,ISBN13,My Rating,Average Rating,Publisher,Binding,Number of Pages,Year Published,Original Publication Year,Date Read,Date Added,Bookshelves,Bookshelves with positions,Exclusive Shelf,My Review,Spoiler,Private Notes,Read Count,Owned Copies
1,"Dune (Dune, #1)",Frank Herbert,"Herbert, Frank",,"=""0441172717""","=""9780441172719""",5,4.27,Ace,Paperback,658,2019,1965,2026/03/02,2026/01/01,,,read,"Loved it,
""really""<br/>a lot",,,1,0
2,Emma,Jane Austen,"Austen, Jane",,,,0,4.05,,Paperback,474,2003,1815,2026/01/20,2025/12/01,,,read,,,,1,0
3,Middlemarch,George Eliot,"Eliot, George",,,,0,4.0,,Paperback,,2003,1871,2026/05/09,2025/12/01,,,read,,,,1,0
4,Moby-Dick,Herman Melville,"Melville, Herman",,,,0,3.5,,Paperback,720,2003,1851,,2026/11/01,currently-reading,currently-reading (#1),currently-reading,,,,1,0
5,Ulysses,James Joyce,"Joyce, James",,,,0,3.7,,Paperback,783,2003,1922,2026/02/01,2025/12/01,dnf,dnf (#1),dnf,,,,1,0
6,Someday,A. Writer,"Writer, A.",,,,0,3.7,,Paperback,300,2003,1922,,2025/12/01,to-read,to-read (#1),to-read,,,,0,0
7,Long Ago,A. Writer,"Writer, A.",,,,0,3.7,,Paperback,300,2003,1922,,2015/12/01,,,read,,,,1,0
8,Persuasion,Jane Austen,"Austen, Jane",,,,0,4.05,,Paperback,249,2003,1817,2025/06/20,2025/12/01,,,read,,,,1,0
`;
test("a Goodreads export: sorted into years by the day of finishing, wishes and undated books left out", () => {
  const { years, undated } = booksFrom(GOODREADS, 2026);
  assert.deepEqual([...years.keys()].sort(), ["2025", "2026"]);
  assert.deepEqual(years.get("2026").map((b) => [b.title, b.author, b.pages, b.status]), [
    ["Emma", "Jane Austen", 474, "complete"], ["Ulysses", "James Joyce", 783, "abandoned"], ["Dune (Dune, #1)", "Frank Herbert", 658, "complete"],
    ["Middlemarch", "George Eliot", 0, "complete"], ["Moby-Dick", "Herman Melville", 720, "reading"]]);
  assert.equal(undated, 1);
  assert.equal(frontYear(years), "2026");
});
test("a book being read in January doesn't hide the year that just ended", () => {
  assert.equal(frontYear(booksFrom(GOODREADS, 2027).years), "2026");
});
test("a StoryGraph export: no pages, several authors, several readings", () => {
  const { years } = booksFrom(`Title,Authors,Contributors,ISBN/UID,Format,Read Status,Date Added,Last Date Read,Dates Read,Read Count,Moods,Star Rating,Tags,Owned?
Good Omens,"Terry Pratchett, Neil Gaiman",,9780060853983,paperback,read,2026/01/01,2026/02/03,"2024/01/01-2024/02/01, 2026/01/20-2026/02/03",2,funny,4.5,,No
Pale Fire,Vladimir Nabokov,,1,paperback,did-not-finish,2026/01/01,2026/04/03,2026/04/01-2026/04/03,0,,,,No
Later,Somebody,,1,paperback,to-read,2026/01/01,,,0,,,,No
`, 2026);
  assert.deepEqual(years.get("2026"), [{ title: "Good Omens", author: "Terry Pratchett", pages: 0, status: "complete" }, { title: "Pale Fire", author: "Vladimir Nabokov", pages: 0, status: "abandoned" }]);
  assert.equal(sheetOf("2026", years.get("2026")).pages, null, "a total that is only guessed must not be printed");
});
test("other separators and dates", () => {
  assert.deepEqual(parseCsv("\uFEFFTitle;Author\r\n\"a;b\";c\r\n"), [["Title", "Author"], ["a;b", "c"]]);
  const { years } = booksFrom("Title\tAuthor\tPages\tFinished\nEmma\tJane Austen\t1,474\t31/12/2026\n", 2026);
  assert.deepEqual(years.get("2026"), [{ title: "Emma", author: "Jane Austen", pages: 1474, status: "complete" }]);
});
test("only a whole shelf name means given up, and any date column will do", () => {
  const { years } = booksFrom("Title,Author,Last Date Read,Dates Read,Read Status,Tags\nA,B,,2026/01/01-2026/01/09,read,\"abandoned-buildings, unfinished-tales\"\nC,D,2026/02/01,,read,\"sf, dnf\"\n", 2026);
  assert.deepEqual(years.get("2026").map((b) => [b.title, b.status]), [["A", "complete"], ["C", "abandoned"]]);
});
test("a wrong file says what is wrong", () => {
  assert.throws(() => booksFrom("a,b\n1,2\n", 2026), /no column called/);
  assert.throws(() => booksFrom("Title,Author\nEmma,Austen\n", 2026), /when the books were read/);
  assert.throws(() => booksFrom("", 2026), /no column called/);
});
test("only the last book being read has the ship", () => {
  const books = ["complete", "reading", "reading", "complete"].map((status, i) => ({ title: "t" + i, author: "", pages: 100, status }));
  assert.deepEqual(sheetOf("2026", books).books.map((b) => b.current), [false, false, true, false]);
  assert.equal(sheetOf("2026", books).pages, 300);
});
test("a link gives back the same list, and a hostile one does no harm", async () => {
  const books = [{ title: "吾輩は猫である", author: "夏目漱石", pages: 0, status: "reading" }, { title: "Emma", author: "Jane Austen", pages: 474, status: "complete" }];
  assert.deepEqual(await unpack(await pack("2026", books)), { year: "2026", books });
  const odd = await unpack(await pack("x".repeat(99), [{ title: { a: 1 }, author: null, pages: "1e99", status: "?" }, { title: "", author: "", pages: 1, status: "complete" }]));
  assert.deepEqual(odd, { year: "x".repeat(14), books: [{ title: "[object Object]", author: "", pages: 99999, status: "complete" }] });
  await assert.rejects(unpack("AAAA"));
  const most = Array.from({ length: 400 }, (_, i) => ({ title: `${i} ${Math.sin(i)} a rather long title of a book`, author: `Author ${Math.cos(i)}`, pages: i, status: "complete" }));
  const link = await pack("2026", most);
  assert.equal((await unpack(link)).books.length, 400); assert.ok(link.length < 30000, `${link.length} characters`);
  await assert.rejects(unpack("A".repeat(60001)), /too long/);
});
