// usage: node --test test/lists.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { KINDS } from "../kinds.js";
import { booksFrom, clean, fillYears, frontYear, join, pack, parseCsv, sheetOf, textOf, through, unpack } from "../lists.js";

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
  assert.deepEqual(undated, [{ title: "Long Ago", author: "A. Writer", pages: 300, status: "complete" }], "the visitor can still put it into a year by hand");
  assert.equal(frontYear(years), "2026");
});
test("finished books that lost their date lie in the order of adding, so the ones of this year are together at the end", () => {
  const { undated } = booksFrom(`Title,Author,Date Read,Date Added,Exclusive Shelf
New,A. Writer,,2026/11/30,read
Nobody knows,A. Writer,,,read
Old,A. Writer,,2012/05/01,read
Left,A. Writer,,2026/02/01,did-not-finish
Dated,A. Writer,2026/03/01,2026/01/01,read
Wish,A. Writer,,2026/12/01,to-read
`, 2026);
  assert.deepEqual(undated.map((b) => [b.title, b.status]), [["Nobody knows", "complete"], ["Old", "complete"], ["Left", "abandoned"], ["New", "complete"]]);
});
test("a book being read in January doesn't hide the year that just ended", () => {
  assert.equal(frontYear(booksFrom(GOODREADS, 2027).years), "2026");
});
test("a year whose dates are all gone can still be chosen", () => {
  const read = [{ title: "Emma" }], keys = (years) => [...years.keys()].sort();
  const years = fillYears(new Map([["2019", read]]), 2026);
  assert.deepEqual(keys(years), ["2019", "2020", "2021", "2022", "2023", "2024", "2025", "2026"]);
  assert.equal(years.get("2019"), read); assert.deepEqual(years.get("2026"), []);
  assert.deepEqual(keys(fillYears(new Map([["2025", read]]), 2026)), ["2022", "2023", "2024", "2025", "2026"], "somebody new at Goodreads has older books, too");
  assert.deepEqual(keys(fillYears(new Map(), 2026)), ["2022", "2023", "2024", "2025", "2026"]);
  assert.equal(fillYears(new Map([["1066", read]]), 2026).size, 32, "a typing error makes no list of a thousand years");
});
test("a long list of books without a date survives a reload", () => {
  const many = Array.from({ length: 900 }, (_, i) => ({ title: "Book " + i, author: "", pages: 0, status: "complete" }));
  assert.equal(clean("", many, 5000).books.length, 900);
  assert.equal(clean("", many).books.length, 400, "a list from a link stays small");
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
const short = (list) => (list || []).map((b) => [b.title, b.author, b.pages, b.status]);
test("a BookWyrm export: names with underscores, shelves of one's own, and a day of stopping", () => {
  const { years, undated } = booksFrom(`title,author_text,remote_id,openlibrary_key,inventaire_id,librarything_key,goodreads_key,bnf_id,viaf,wikidata,asin,aasin,isfdb,isbn_10,isbn_13,oclc_number,pages,start_date,finish_date,stopped_date,rating,review_name,review_cw,review_content,review_published,shelf,shelf_name,shelf_date
Emma,Jane Austen,https://books.example/book/1,,,,,,,,,,,,,,474,2026-01-02,2026-01-20,,4.0,,,,,read,Read,2026-01-20
Dracula,Bram Stoker,https://books.example/book/2,,,,,,,,,,,,,,418,2026-10-01,2026-10-31,,,,,,,for-october-7,For October,2026-01-01
Ulysses,James Joyce,https://books.example/book/3,,,,,,,,,,,,,,783,2026-02-01,,2026-02-03,,,,,,stopped-reading,Stopped Reading,2026-02-03
Clarissa,Samuel Richardson,https://books.example/book/4,,,,,,,,,,,,,,1534,2026-03-01,,2026-03-02,,,,,,bricks-9,Bricks,2026-01-01
Moby-Dick,Herman Melville,https://books.example/book/5,,,,,,,,,,,,,,720,2026-11-01,,,,,,,,reading,Currently Reading,2026-11-01
Someday,A. Writer,https://books.example/book/6,,,,,,,,,,,,,,300,,,,,,,,,to-read,To Read,2026-11-01
`, 2026);
  assert.deepEqual(short(years.get("2026")), [["Emma", "Jane Austen", 474, "complete"], ["Ulysses", "James Joyce", 783, "abandoned"], ["Clarissa", "Samuel Richardson", 1534, "abandoned"],
    ["Dracula", "Bram Stoker", 418, "complete"], ["Moby-Dick", "Herman Melville", 720, "reading"]]);
  assert.deepEqual(undated, []);
});
test("an Openreads export: several readings in one field, and what lies in its trash stays there", () => {
  const { years } = booksFrom(`title,subtitle,author,description,status,favourite,deleted,rating,pages,publication_year,isbn,olid,tags,my_review,notes,book_format,readings,date_added,date_modified
Emma,,Jane Austen,,finished,false,false,4.0,474,1815,,,classics|||||owned,,,paperback,2024-03-01T00:00:00.000|2024-03-09T00:00:00.000|;2026-01-02T00:00:00.000|2026-01-20T00:00:00.000|36000000,2024-03-01T13:01:12.937,2026-01-20T13:01:12.937
Dracula,,Bram Stoker,,finished,false,true,,418,1897,,,,,,ebook,|2026-02-10T00:00:00.000|,2026-02-01T13:01:12.937,2026-02-10T13:01:12.937
Ulysses,,James Joyce,,abandoned,false,false,,783,1922,,,,,,paperback,2026-03-01T00:00:00.000|2026-03-03T00:00:00.000|,2026-03-01T13:01:12.937,2026-03-03T13:01:12.937
Moby-Dick,,Herman Melville,,in_progress,false,false,,720,1851,,,,,,paperback,2026-11-01T00:00:00.000||,2026-11-01T13:01:12.937,2026-11-01T13:01:12.937
Someday,,A. Writer,,planned,false,false,,300,2003,,,,,,paperback,,2026-11-01T13:01:12.937,2026-11-01T13:01:12.937
`, 2026);
  assert.deepEqual([...years.keys()], ["2026"]);
  assert.deepEqual(short(years.get("2026")), [["Emma", "Jane Austen", 474, "complete"], ["Ulysses", "James Joyce", 783, "abandoned"], ["Moby-Dick", "Herman Melville", 720, "reading"]]);
});
test("a Hardcover export: translators behind the author, one date for each reading", () => {
  const { years } = booksFrom(`Title,Author,Series,Status,Privacy,Hardcover Book ID,Hardcover Edition ID,ISBN 10,ISBN 13,ASIN,Media,Country Code,Language Code,Binding,Pages,Duration in Seconds,Publish Date,Publisher,Genres,Moods,Tags,Content Warnings,Lists,Date Added,Date Started,Date Finished,Rating,Review,Review Contains Spoilers,Sponsored Review,Review Date,Review URL,Review Media URL,Private Notes,Owned,Compilation,Review Slate
The Trial,"Franz Kafka, Breon Mitchell (Translator)",,Read,Public,1,1,,,,Book,us,en,,255,,1998-05-25,Schocken,,,,,"Owned, Prague (#2)",2025-01-10,"2024-05-01, 2026-01-02","2024-05-09, 2026-01-20",4.5,,false,false,2026-01-20T17:21:40Z,,,,true,No,{}
Ulysses,James Joyce,,Did Not Finish,Public,2,2,,,,Book,us,en,,783,,1922-02-02,,,,,,,2026-02-01,2026-02-01,2026-02-03,,,false,false,,,,,false,No,{}
Moby-Dick,Herman Melville,,Currently Reading,Public,3,3,,,,Book,us,en,,720,,1851-10-18,,,,,,,2026-11-01,2026-11-01,,,,false,false,,,,,false,No,{}
Someday,A. Writer,,Want to Read,Public,4,4,,,,Book,us,en,,300,,2003-01-01,,,,,,,2026-11-01,,,,,false,false,,,,,false,No,{}
`, 2026);
  assert.deepEqual(short(years.get("2026")), [["The Trial", "Franz Kafka", 255, "complete"], ["Ulysses", "James Joyce", 783, "abandoned"], ["Moby-Dick", "Herman Melville", 720, "reading"]]);
});
test("a LibraryThing export: tabs, and authors the other way round", () => {
  const { years } = booksFrom("Book Id\tTitle\tSort Character\tPrimary Author\tPrimary Author Role\tSecondary Author\tPublication\tDate\tPage Count\tAcquired\tDate Started\tDate Read\tCollections\n" +
    "1\tHopscotch\t1\tCortázar, Julio\t\t\tPantheon (1987)\t1987\t576 \t[2025-12-24]\t[2026-01-02]\t[2026-01-20]\tYour library\n2\tSaga\t1\tSnorri\t\t\t\t1987\t\t\t\t[2026-02-20]\tYour library\n", 2026);
  assert.deepEqual(short(years.get("2026")), [["Hopscotch", "Julio Cortázar", 576, "complete"], ["Saga", "Snorri", 0, "complete"]]);
});
test("letters survive, whether a file is in UTF-8, from an older program or from Excel", () => {
  const text = "Title\tPrimary Author\nMarelle\tCortázar, Julio\n", utf16 = new Uint8Array(new Uint16Array([0xfeff, ...[...text].map((c) => c.charCodeAt(0))]).buffer);
  for (const bytes of [new TextEncoder().encode(text), new TextEncoder().encode("\uFEFF" + text), Uint8Array.from(text, (c) => c.charCodeAt(0)), utf16]) assert.equal(textOf(bytes), text);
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
test("an author's books lie together if one wants that, and the book being read keeps the ship", () => {
  const books = [["Dune", "Herbert"], ["Emma", "Austen"], ["scan 1", ""], ["Kim", "Kipling"], ["Persuasion", "Austen", "reading"], ["scan 2", ""]].map(([title, author, status = "complete"]) => ({ title, author, pages: 100, status }));
  const names = (sheet) => sheet.books.map((b) => b.title + (b.current ? " (ship)" : "")).join(", ");
  assert.equal(names(sheetOf("2026", books)), "Dune, Emma, scan 1, Kim, Persuasion (ship), scan 2");
  assert.equal(names(sheetOf("2026", books, null, true)), "Dune, scan 1, Kim, Emma, Persuasion (ship), scan 2");
  assert.equal(sheetOf("2026", books, null, true).together, true);
});
test("the route goes by the reading, wherever the books lie", () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete" }, { title: "Emma", author: "Austen", pages: 474, status: "complete" }, { title: "Kim", author: "Kipling", pages: 300, status: "complete" }, { title: "Persuasion", author: "Austen", pages: 249, status: "reading" }];
  const sheet = sheetOf("2026", books, null, true, true);
  assert.deepEqual(sheet.books.map((b) => b.title), ["Dune", "Kim", "Emma", "Persuasion"]);
  assert.deepEqual(sheet.route.map((b) => b.title), ["Dune", "Emma", "Kim", "Persuasion"]);
  assert.ok(sheet.route.every((b) => sheet.books.includes(b)), "the chart finds its islands by the very same books");
  assert.equal(sheetOf("2026", books, null, true).route, undefined, "only for those who want it");
});
test("a link says whether the route is drawn", async () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete" }];
  assert.deepEqual(await unpack(await pack("2026", books, false, true)), { year: "2026", books, route: true });
  assert.deepEqual(await unpack(await pack("2026", books, true, true)), { year: "2026", books, together: true, route: true });
});
test("a link says whether the flag stands on the finished books, and is what it always was if not", async () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete" }];
  assert.deepEqual(await unpack(await pack("2026", books, false, false, false, true)), { year: "2026", books, flag: true });
  assert.deepEqual(await unpack(await pack("2026", books, true, true, true, true)), { year: "2026", books, together: true, route: true, kinds: true, flag: true });
  assert.equal(sheetOf("2026", books, null, false, false, false, true).flagWhenDone, true);
  assert.ok(!("flagWhenDone" in sheetOf("2026", books)), "only for those who want it");
});
test("a link says whether an author's books lie together, and older links still work", async () => {
  const books = [{ title: "Emma", author: "Jane Austen", pages: 474, status: "complete" }], read = [{ ...books[0], on: [20260102, 20260103], read: 1 }];
  assert.deepEqual(await unpack(await pack("2026", books, true)), { year: "2026", books, together: true });
  assert.deepEqual(await unpack(await pack("2026", read, true)), { year: "2026", books: [{ ...books[0], days: 2, read: 1 }], days: 2, together: true });
  assert.deepEqual(await unpack(await pack("2026", books)), { year: "2026", books });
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
test("a book gets its kind from the reader's shelves or tags, and none if they don't tell", () => {
  const read = (head, row) => booksFrom(`Title,Author,Date Read,${head}\n${row}\n`, 2026).years.get("2026")[0];
  assert.equal(read("Bookshelves", 'A,B,2026/01/01,"to-read, favorites, sci-fi"').kind, "space");
  assert.equal(read("Tags", 'A,B,2026/01/01,"favorites,fantasy,dragons,horror"').kind, "magic", "one vote for each shelf");
  assert.equal(read("Tags", "A,B,2026/01/01,classics|||||western").kind, "western", "Openreads puts these bars between tags");
  assert.equal(read("Tags", "A,B,2026/01/01,fantasy|||||horror").kind, "magic", "among equals the shelf named first, not one long shelf");
  for (const shelves of ["", '"to-read, favorites, owned, currently-reading, did-not-finish, 2026-reads, library"']) assert.ok(!("kind" in read("Bookshelves", `A,B,2026/01/01,${shelves}`)), shelves);
  assert.equal(booksFrom("Title,Exclusive Shelf,Bookshelves\nOld,read,memoir\n", 2026).undated[0].kind, "lives", "also a book without a date");
});
test("a column with genres tells most, then the reader's own tags, and what a library says only fills the gaps", () => {
  const read = (head, ...rows) => booksFrom(`${head}\n${rows.join("\n")}\n`, 2026).years.get("2026").map((b) => b.kind || null);
  assert.deepEqual(read("Title,Date Finished,Genres,Moods,Tags", 'A,2026-01-01,"Fantasy, Young Adult",dark,horror', "B,2026-01-02,,,horror", "C,2026-01-03,,adventurous,"), ["magic", "horror", null], "Hardcover. A mood is no genre");
  assert.deepEqual(read("Title,Date Finished,Genres,Tags", "A,2026-01-01,Young Adult,fantasy", "B,2026-01-02,Young Adult,favorites"), ["magic", "children"], "who a book is for only counts when no column tells what it is");
  assert.deepEqual(read("Title\tDate Read\tTags\tSubjects", "A\t[2026-01-01]\tnovel\tPsychology"), [null], "a novel in one column is a novel in all of them");
  assert.deepEqual(read("Book,Genre,Finished", "A,Mystery/Thriller,2026-01-01", "B,Literary,2026-01-02"), ["crime", null], "a table of one's own");
  assert.deepEqual(read("Title\tDate Read\tTags\tSubjects", "A\t[2026-01-01]\tKindle\tFlorida > Fiction|Science fiction|science fiction", "B\t[2026-01-02]\tromance, Kindle\tDetective and mystery stories, English|Murder > Fiction",
    "C\t[2026-01-03]\t\tAndersen, H. C. (Hans Christian), 1805-1875 > Travel", "D\t[2026-01-04]\t\tDetective and mystery stories, English", "E\t[2026-01-05]\t\tChurch, Frederick Edwin, 1826-1900"), ["space", "love", "travel", "crime", null], "LibraryThing");
});
test("the drawing gets the kinds only when asked", () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete", kind: "space" }, { title: "Kim", author: "Kipling", pages: 300, status: "complete" }];
  assert.deepEqual(sheetOf("2026", books).books.map((b) => "kind" in b), [false, false]);
  assert.deepEqual(sheetOf("2026", books, null, false, false, true).books.map((b) => b.kind), ["space", undefined]);
});
const bytesOf = async (link) => new TextDecoder().decode(await through(Uint8Array.from(atob(link.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0)), new DecompressionStream("deflate-raw")));
const linkOf = async (value) => Buffer.from(await through(new TextEncoder().encode(JSON.stringify(value)), new CompressionStream("deflate-raw"))).toString("base64url");
test("a link with symbols says so and carries each book's kind by its place in a fixed list", async () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete", kind: "space" }, { title: "Kim", author: "Kipling", pages: 300, status: "complete" },
    { title: "Emma", author: "Austen", pages: 474, status: "reading", read: 0.5, kind: "love" }];
  const link = await pack("2026", books, false, false, true);
  assert.equal(await bytesOf(link), '[["2026",null,0,0,1],["Dune","Herbert",600,0,null,null,1],["Kim","Kipling",300,0],["Emma","Austen",474,1,null,0.5,4]]');
  assert.deepEqual(await unpack(link), { year: "2026", books, kinds: true });
  const every = Object.keys(KINDS).map((kind) => ({ title: kind, author: "", pages: 1, status: "complete", kind }));
  assert.deepEqual((await unpack(await pack("2026", every, true, true, true))).books, every);
});
test("the places of the kinds never change, because links that people have sent depend on them", async () => {
  const places = ["crime", "space", "magic", "horror", "love", "adventure", "history", "war", "travel", "western", "children", "humour", "poetry", "lives", "art", "nature", "science", "technology", "thought", "society"];
  const chart = await unpack(await linkOf([["2026", null, 0, 0, 1], ...places.map((_, i) => ["Book " + i, "", 1, 0, null, null, i])]));
  assert.deepEqual(chart.books.map((b) => b.kind), places);
});
test("a link without symbols is what it always was, and old links still open", async () => {
  const books = [{ title: "Dune", author: "Herbert", pages: 600, status: "complete", kind: "space", on: [20260102], read: 1 }];
  assert.equal(await bytesOf(await pack("2026", books)), '[["2026",1],["Dune","Herbert",600,0,1,1]]');
  assert.equal(await bytesOf(await pack("2026", books, true, true)), '[["2026",1,1,1],["Dune","Herbert",600,0,1,1]]');
  assert.deepEqual(await unpack(await linkOf(["2026", ["Dune", "Herbert", 600, 0]])), { year: "2026", books: [{ title: "Dune", author: "Herbert", pages: 600, status: "complete" }] });
});
test("nothing that is no known kind gets in, neither from a link nor from the kept list", async () => {
  const odd = [99, -1, "space", "length", "__proto__", "map", null, { a: 1 }].map((k, i) => ["T" + i, "", 1, 0, null, null, k]);
  const chart = await unpack(await linkOf([["2026", null, 0, 0, 1], ...odd]));
  assert.ok(chart.books.length === odd.length && chart.books.every((b) => !("kind" in b)), JSON.stringify(chart.books));
  for (const kind of ["toString", "Space", "", 3, ["love"]]) assert.ok(!("kind" in clean("", [{ title: "A", kind }]).books[0]), String(kind));
  assert.equal(clean("", [{ title: "A", kind: "love" }]).books[0].kind, "love");
});

test("a reader's year replaces only that year, and only what was made by hand is worth a question", () => {
  const emma = { title: "Emma", author: "Jane Austen", pages: 400, status: "complete" }, kim = { title: "Kim", author: "Rudyard Kipling", pages: 200, status: "reading", read: 0.25, on: [20261220] }, dune = { ...emma, title: "Dune", author: "Frank Herbert" };
  const kept = (list) => JSON.parse(JSON.stringify(list)), more = { ...kim, pages: 210, read: 0.5, on: [20261220, 20261221] }, found = { years: new Map([["2026", [emma, more]]]), undated: [] }, before = new Map([["2026", [emma, kim]]]);
  for (const [why, mine, sent, clash] of [
    ["nothing there yet", [], before, []],
    ["a line where nothing is typed yet", [["2026", [{ title: "", author: "", pages: 0, status: "complete" }]]], undefined, []],
    ["the same", [["2026", kept([more, emma])]], undefined, []],
    ["one more evening of reading", [["2026", kept([emma, kim])]], before, []],
    ["other years", [["2025", [emma]], ["Summer", [dune]]], undefined, []],
    ["a list typed by hand", [["2026", [emma, kim]]], undefined, ["2026"]],
    ["pages set right by hand", [["2026", [{ ...emma, pages: 474 }, kim]]], before, ["2026"]],
    ["a symbol chosen by hand", [["2026", [{ ...emma, kind: "love" }, kim]]], before, ["2026"]],
    ["a book taken out by hand", [["2026", [kim]]], before, ["2026"]],
    ["the code of somebody else", [["2026", [emma, dune]]], new Map([["2026", [emma, dune]]]), ["2026"]],
  ]) {
    const got = join({ years: new Map(mine), undated: [] }, found, sent); assert.deepEqual(got.clash, clash, why);
    assert.deepEqual([...got.years.keys()].sort(), [...new Set([...mine.map(([y]) => y), "2026"])].sort(), why); assert.deepEqual(got.years.get("2026"), [emma, more], why);
    for (const [y, list] of mine) if (y !== "2026") assert.equal(got.years.get(y), list, why);
  }
});

test("the app cuts titles when a year gets too long for its code, and that alone is not worth a question", () => {
  const book = (title, ...on) => ({ title, author: "Frank Herbert", pages: 400, status: "complete", read: 1, on }), next = book("Emma", 20261224);
  const ask = (old, now) => join({ years: new Map([["2026", old]]), undated: [] }, { years: new Map([["2026", now]]), undated: [] }, new Map([["2026", old]])).clash.length > 0;
  assert.ok(!ask([book("Dune: The Graphic Novel", 20261216)], [book("Dune", 20261216, 20261217), next]), "the code of a year that has grown");
  assert.ok(!ask([book("Dune", 20261216)], [book("Dune: The Graphic Novel", 20261216), next]), "the file has the whole titles again");
  assert.ok(ask([book("Dune", 20261216)], [book("Dune Messiah", 20261218), next]), "somebody else who reads the next one");
  assert.ok(ask([book("Dune", 20261225)], [book("Emma", 20261225)]), "two readers that were given on the same day");
});

test("books that wait for a year go on waiting, and none is there twice", () => {
  const book = (title, pages) => ({ title, author: "", pages, status: "complete" });
  assert.deepEqual(join({ years: new Map(), undated: [book("Emma", 100), book("Kim", 100)] }, { years: new Map(), undated: [book("Kim", 200)] }).undated, [book("Emma", 100), book("Kim", 200)]);
});

test("a year with a name of its own doesn't stop the menu from offering the others", () => {
  assert.deepEqual([...fillYears(new Map([["Summer", []], ["", []], ["2025", []]]), 2026).keys()].sort(), ["", "2022", "2023", "2024", "2025", "2026", "Summer"]);
});
