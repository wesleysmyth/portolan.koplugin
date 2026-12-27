import assert from "node:assert/strict";
import { deflateRawSync } from "node:zlib";
import test from "node:test";
import { booksFromKindle, booksFromSessions } from "../kindle.js";
import { isZip } from "../zip.js";

process.env.TZ = "America/New_York"; // so that a day in UTC and a day of the reader are two things

const FOLDER = "Kindle.ReadingInsights/datasets/";
const SESSIONS = `${FOLDER}Kindle.reading-insights-sessions_with_adjustments/Kindle.reading-insights-sessions_with_adjustments.csv`, FINISHED = `${FOLDER}Kindle.UserUniqueTitlesCompleted/Kindle.UserUniqueTitlesCompleted.csv`;
const AUTHORS = "Kindle.UnifiedLibraryIndex/datasets/Kindle.UnifiedLibraryIndex.CustomerAuthorNameRelationship.1.1/Kindle.UnifiedLibraryIndex.CustomerAuthorNameRelationship.1.1.csv", DOCUMENTS = "Kindle.KindleDocs/datasets/Kindle.KindleDocs.DocumentMetadata/Kindle.KindleDocs.DocumentMetadata.csv";
const NONE = "Not Available", DOC = "QWERTYUIOPASDFGHJKLZXCVBNMQWERTY", DOC2 = "MNBVCXZLKJHGFDSAPOIUYTREWQMNBVCX";
const table = (head, lines) => [head, ...lines].join("\n") + "\n";
const quoted = (text) => (/[",]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text);
// Amazon writes when a session ended, for how long it was read, and that the ASIN of a document is "Not Available".
const session = (title, start, minutes, id = title) => { const doc = id.length === 32; return [doc ? NONE : id, new Date(Date.parse(start) + minutes * 6e4).toISOString(), doc ? id : NONE, quoted(title), "www.amazon.com", new Date(start).toISOString(), minutes * 6e4].map((v, i) => (i === 0 ? quoted(v) : v)).join(","); };
const sessions = (...lines) => table("ASIN,end_time,personal_document_id,product_name,reading_marketplace,start_time,total_reading_milliseconds", lines);
const mark = (title, day, how = "AUTOMATIC", id = title) => (id.length === 32 ? `Not Applicable_${day}_${how},${id},` : `${quoted(`${id}_${day}_${how}`)},Not Applicable,`) + quoted(title);
const marks = (...lines) => table("asin_date_and_content_type,personal_document_id,product_name", lines);
const SINCE = mark("Something from before", "2020-01-01"); // from then on, a book without a mark was not finished

// Writes a zip the way servers do: the lengths come after the piece, and in front there are zeros.
function zip(files, { comment = "", method = 8 } = {}) {
  const parts = [], list = [];
  let at = 0;
  const put = (where, ...bytes) => { for (const b of bytes) { where.push(b); if (where === parts) at += b.length; } };
  const numbers = (...pairs) => { const b = Buffer.alloc(pairs.reduce((sum, [size]) => sum + size, 0)); let i = 0; for (const [size, v] of pairs) { b.writeUIntLE(v, i, size); i += size; } return b; };
  for (const [name, text] of Object.entries(files)) {
    const letters = Buffer.from(name), piece = Buffer.from(text), packed = method === 8 ? deflateRawSync(piece) : piece, from = at;
    put(parts, numbers([4, 0x04034b50], [2, 20], [2, 0x808], [2, method], [4, 0], [4, 0], [4, 0], [4, 0], [2, letters.length], [2, 5]), letters, Buffer.from([1, 2, 1, 0, 9]), packed, numbers([4, 0x08074b50], [4, 0], [4, packed.length], [4, piece.length]));
    put(list, numbers([4, 0x02014b50], [2, 20], [2, 20], [2, 0x808], [2, method], [4, 0], [4, 0], [4, packed.length], [4, piece.length], [2, letters.length], [2, 0], [2, 3], [2, 0], [2, 0], [4, 0], [4, from]), letters, Buffer.from("abc"));
  }
  const names = Buffer.concat(list);
  return new Uint8Array(Buffer.concat([...parts, names, numbers([4, 0x06054b50], [2, 0], [2, 0], [2, Object.keys(files).length], [2, Object.keys(files).length], [4, names.length], [4, at], [2, comment.length]), Buffer.from(comment)]));
}
const seen = ({ years }) => Object.fromEntries([...years].map(([year, books]) => [year, books.map((b) => `${b.title}: ${b.status}`)]));
const read = async (lines, done = [SINCE]) => booksFromKindle(zip({ [SESSIONS]: "\uFEFF" + sessions(...lines), [FINISHED]: marks(...done) }));

test("a finished book has its reading days, and fifty pages of land for every hour", async () => {
  const got = await read([session("Emma", "2026-03-03T18:00Z", 90), session("Emma", "2026-03-01T18:00Z", 60), session("Emma", "2026-03-01T20:00Z", 30)], [SINCE, mark("Emma", "2026-03-03")]);
  assert.deepEqual([...got.years], [["2026", [{ title: "Emma", author: "", pages: 150, status: "complete", on: [20260301, 20260303] }]]]);
  assert.deepEqual(got.undated, []);
});

test("the days are those of the reader, not those of London", async () => { // nine in the evening in New York is the next day there
  const got = await read([session("Emma", "2026-01-01T02:00Z", 60)], [SINCE, mark("Emma", "2026-01-01")]);
  assert.deepEqual([...got.years].map(([year, [book]]) => [year, book.on]), [["2025", [20251231]]]);
});

test("a book that was finished in the morning in Tokyo has the mark of the day before", async () => {
  process.env.TZ = "Asia/Tokyo";
  try {
    const got = await read([session("Emma", "2026-02-28T12:00Z", 100), session("Emma", "2026-03-01T22:00Z", 20)], [SINCE, mark("Emma", "2026-03-01")]);
    assert.deepEqual(got.years.get("2026")[0].on, [20260228, 20260302]);
  } finally { process.env.TZ = "America/New_York"; }
});

test("the books stand in the order of finishing, also two of one day", async () => {
  const got = await read([session("Persuasion", "2026-03-01T23:00Z", 60), session("Emma", "2026-03-01T15:00Z", 60), session("Dracula", "2026-02-01T18:00Z", 60), session("Dracula", "2025-12-01T18:00Z", 60), session("Emma", "2025-11-01T18:00Z", 60)], [SINCE, mark("Persuasion", "2026-03-01"), mark("Emma", "2026-03-01"), mark("Dracula", "2026-02-01")]);
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete", "Emma: complete", "Persuasion: complete"] });
});

test("without a mark the newest book is being read, the others were put aside", async () => {
  const got = await read([session("Dracula", "2026-01-01T18:00Z", 60), session("Emma", "2026-03-01T18:00Z", 60), session("Middlemarch", "2025-03-01T18:00Z", 60)]);
  assert.deepEqual(seen(got), { 2025: ["Middlemarch: paused"], 2026: ["Dracula: paused", "Emma: reading"] });
});

test("before a Kindle marked books by itself, a missing mark says nothing, so the book counts as finished", async () => {
  const lines = [session("Dracula", "2018-01-10T18:00Z", 60), session("Emma", "2021-01-10T18:00Z", 60), session("Persuasion", "2022-01-10T18:00Z", 60)];
  assert.deepEqual(seen(await read(lines, [mark("Kidnapped", "2017-01-01", "MANUAL"), mark("Persuasion", "2022-01-10"), mark("Ulysses", "2020-05-05")])), { 2018: ["Dracula: complete"], 2021: ["Emma: paused"], 2022: ["Persuasion: complete"] });
  assert.deepEqual(seen(await read(lines, [])), { 2018: ["Dracula: complete"], 2021: ["Emma: complete"], 2022: ["Persuasion: complete"] });
});

test("a touch is not reading: a day counts from one minute on, a book from ten", async () => { // more than half of the books in a real history are below ten minutes
  const got = await read([session("Emma", "2026-03-01T18:00Z", 60), session("Emma", "2026-03-05T18:00Z", 0.5), session("Emma", "2026-03-05T19:00Z", 0.4), session("Emma", "2026-03-03T18:00Z", 0.5), session("Emma", "2026-03-03T19:00Z", 0.5), session("Ulysses", "2026-03-04T18:00Z", 9.9), session("Dracula", "2026-02-04T18:00Z", 5), session("Dracula", "2026-02-05T18:00Z", 5)], [SINCE, mark("Emma", "2026-03-05"), mark("Ulysses", "2026-03-04"), mark("Dracula", "2026-02-05")]);
  assert.deepEqual(got.years.get("2026").map((b) => [b.title, b.on]), [["Dracula", [20260204, 20260205]], ["Emma", [20260301, 20260303]]]);
});

test("a session that is listed twice counts once", async () => { // seen in a real file
  const line = session("Emma", "2026-03-01T18:00Z", 60), got = await read([line, line], [SINCE, mark("Emma", "2026-03-01")]);
  assert.equal(got.years.get("2026")[0].pages, 50);
});

test("sessions without a length or without a title are passed over", async () => { // both are in a real file
  const got = await read([session("Emma", "2026-03-01T18:00Z", 60), session("Emma", "2026-03-09T18:00Z", 60).replace(/\d+$/, ""), session(NONE, "2026-04-01T18:00Z", 60, "B000000001"), session("Dracula", "2026-04-01T18:00Z", 60).replace(/2026-04-01T18:00:00.000Z/, NONE)], [SINCE, mark("Emma", "2026-03-01")]);
  assert.deepEqual(seen(got), { 2026: ["Emma: complete"] });
});

test("a look into an old book doesn’t bring it into the new year", async () => {
  const got = await read([session("Emma", "2024-03-01T18:00Z", 300), session("Emma", "2026-03-01T18:00Z", 100)], [SINCE, mark("Emma", "2024-03-01")]);
  assert.deepEqual([...got.years].map(([year, [book]]) => [year, book.on, book.pages]), [["2024", [20240301], 250]]);
});

test("a book that was read again belongs to the new year, though Amazon marks a title only once", async () => {
  const got = await read([session("Emma", "2024-03-01T18:00Z", 300), session("Emma", "2026-03-01T18:00Z", 280)], [SINCE, mark("Emma", "2024-03-01")]);
  assert.deepEqual(seen(got), { 2026: ["Emma: complete"] });
});

test("a mark that came too early, from a look at the last page, doesn’t cut the reading off", async () => {
  const got = await read([session("Emma", "2026-03-01T18:00Z", 15), session("Emma", "2026-03-10T18:00Z", 300)], [SINCE, mark("Emma", "2026-03-01")]);
  assert.deepEqual(got.years.get("2026")[0].on, [20260301, 20260310]);
});

test("a mark that was set by hand months later doesn’t move the book", async () => {
  const got = await read([session("Emma", "2025-06-01T18:00Z", 300)], [SINCE, mark("Emma", "2026-01-02", "MANUAL")]);
  assert.deepEqual(seen(got), { 2025: ["Emma: complete"] });
});

test("a book that was sent twice is one island", async () => {
  const got = await read([session("Emma", "2026-03-01T18:00Z", 60, DOC), session("Emma", "2026-03-02T18:00Z", 60, DOC2)], [SINCE, mark("Emma", "2026-03-02", "AUTOMATIC", DOC2)]);
  assert.deepEqual([...got.years.values()].flat().map((b) => [b.title, b.on, b.status]), [["Emma", [20260301, 20260302], "complete"]]);
  const marked = await read([session("Emma", "2026-03-01T18:00Z", 60, DOC)], [SINCE, mark("Emma", "2026-03-01", "AUTOMATIC", DOC2)]);
  assert.deepEqual(seen(marked), { 2026: ["Emma: complete"] }, "marked under its other number");
  const nameless = zip({ [DOCUMENTS]: table("DocumentId,Title,DocumentProvider", [`${DOC},Emma,Unknown`]), [SESSIONS]: sessions(session(NONE, "2026-03-01T18:00Z", 60, DOC)), [FINISHED]: marks(SINCE, mark(NONE, "2026-03-01", "AUTOMATIC", DOC)) });
  assert.deepEqual(seen(await booksFromKindle(nameless)), { 2026: ["Emma: complete"] }, "marked without a title");
});

test("the authors come from the library and from the documents, with the first name first", async () => {
  const names = { B1: ["Kahneman, Daniel", "Daniel Kahneman"], B2: ["Le Guin, Ursula K.", "Ursula K. Le Guin"], B3: ["Homer", "Homer"], B4: [NONE, ""] }, two = AUTHORS.replaceAll("1.1", "2.1");
  const docs = { [DOC]: ["Dupont, Marie", "Marie Dupont"], [DOC2]: ["Роман Баданин, Михаил Рубин", "Роман Баданин"], [DOC.toLowerCase()]: ["Unknown", ""], [DOC2.toLowerCase()]: ["reader@example.org", ""] };
  const all = Object.entries({ ...names, ...docs }), library = (some) => table("Product Name,ASIN,Author Name", some.map(([id, [name]]) => `Title ${id},${id},${quoted(name)}`));
  const got = await booksFromKindle(zip({ [AUTHORS]: library([...Object.entries(names).slice(0, 2), ["B1", ["Tversky, Amos"]]]), [two]: library(Object.entries(names).slice(2)), [DOCUMENTS]: table("DocumentId,Title,DocumentProvider,Filename", Object.entries(docs).map(([id, [name]]) => `${id},Title ${id},${quoted(name)},x.azw3`)),
    [SESSIONS]: sessions(...all.map(([id], i) => session(id === DOC ? NONE : "Title " + id, `2026-03-0${i + 1}T18:00Z`, 60, id))) }));
  assert.deepEqual(got.years.get("2026").map((b) => [b.title, b.author]), all.map(([id, [, name]]) => ["Title " + id, name]));
});

test("nothing but the tables about books is opened", async () => { // the serial numbers and everything else in the zip are not our business
  const bytes = zip({ "Kindle.Devices.ReadingSession/Kindle.Devices.ReadingSession.csv": "x", [SESSIONS]: sessions(session("Emma", "2026-03-01T18:00Z", 60)) }), before = Buffer.from(bytes).indexOf("PK\x07\x08", 0, "latin1");
  bytes.fill(255, before - 3, before); // this piece can’t be unpacked any more
  assert.deepEqual(seen(await booksFromKindle(bytes)), { 2026: ["Emma: complete"] });
});

test("a zip can be packed in other ways", async () => {
  const files = { "__MACOSX/Kindle/._Kindle.KindleDocs.DocumentMetadata.csv": "\0\x05\x16\x07\n\0Mac OS X\n", ["Kindle/" + SESSIONS]: sessions(session("Émile", "2026-03-01T18:00Z", 60)) };
  for (const how of [{}, { method: 0 }, { comment: "made by a Mac" }]) assert.deepEqual(seen(await booksFromKindle(zip(files, how))), { 2026: ["Émile: complete"] }, JSON.stringify(how));
  const inside = zip(files), around = new Uint8Array(inside.length + 7); around.set(inside, 7);
  assert.deepEqual(seen(await booksFromKindle(around.subarray(7))), { 2026: ["Émile: complete"] }, "a view into a larger buffer");
});

test("the table with the sessions also works alone, then every book counts as finished", () => {
  const got = booksFromSessions(sessions(session("Dracula", "2026-01-01T18:00Z", 60), session("Emma", "2026-03-01T18:00Z", 60)));
  assert.deepEqual(seen(got), { 2026: ["Dracula: complete", "Emma: complete"] });
  assert.equal(booksFromSessions("Title,Author,Date Read\nEmma,Jane Austen,2026/03/01\n"), null);
  assert.equal(booksFromSessions(""), null);
});

test("what goes wrong is said in words that help", async () => {
  await assert.rejects(booksFromKindle(zip({ "xl/workbook.xml": "<a/>" })), /no reading history of a Kindle in this zip file.*Excel/s);
  const whole = zip({ [SESSIONS]: sessions(session("Emma", "2026-03-01T18:00Z", 60)) });
  await assert.rejects(booksFromKindle(whole.subarray(0, whole.length - 60)), /damaged/);
  const hurt = whole.slice(); hurt.fill(255, 230, 260);
  await assert.rejects(booksFromKindle(hurt), /damaged/);
  assert.ok(isZip(whole)); assert.ok(!isZip(new TextEncoder().encode("Title,Author"))); assert.ok(!isZip(new Uint8Array()));
});
