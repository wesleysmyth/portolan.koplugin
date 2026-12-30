// LUA=/path/to/lua node --test test/app.mjs   what the app for Licorice hands over, read with the code of this page. The reader in app.lua is made up
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { booksFromLicorice } from "../licorice.js";
import { join } from "../lists.js";

const LUA = process.env.LUA || "lua", at = (path) => fileURLToPath(new URL(path, import.meta.url)), NOW = Date.UTC(2027, 0, 20) / 1000;
const skip = spawnSync(LUA, ["-v"]).error ? "there is no Lua here" : false;
const lua = (v) => typeof v === "string" ? `"${[...new TextEncoder().encode(v)].map((b) => "\\" + String(b).padStart(3, "0")).join("")}"` : Array.isArray(v) ? `{${v.map(lua).join()}}` : typeof v === "object" ? `{${Object.entries(v).map(([k, x]) => `[${lua(k)}]=${lua(x)}`).join()}}` : String(v);

function run(scene) {
  const { stdout, stderr, status } = spawnSync(LUA, [at("app.lua"), at("../xteink/app/index.lua")], { input: lua(scene), maxBuffer: 1e8, timeout: 20000 });
  assert.equal(status, 0, String(stderr));
  const got = { screens: [], files: {}, taken: [] };
  for (const [kind, ...rest] of String(stdout).split("\0").slice(0, -1).map((line) => line.split("\x01"))) {
    if (kind === "screen") got.screens.push({ text: "", code: null });
    else if (kind === "text") got.screens.at(-1).text += rest[0] + "\n";
    else if (kind === "code") Object.assign(got.screens.at(-1), { code: rest[0], dots: +rest[1], blackOnWhite: rest[2] === "true" });
    else if (kind === "file") got.files[rest[0]] = rest[1];
    else if (kind === "taken") got.taken.push(rest[0]);
    else got.slowest = +rest[0];
  }
  return { ...got, last: got.screens.at(-1), first: got.screens.find((s) => s.code) || got.screens.at(-1) };
}
const FILE = "Portolan.html", list = (text) => [...booksFromLicorice(text, NOW).years].map(([year, books]) => [year, books.map((b) => b.title)]);
// A library as the reader knows it: books = { title: [author, percent or "f", { day: minutes }] }. all_books calls a book by the name of its file
function library(books, { forgotten = [] } = {}) {
  const entries = Object.entries(books).map(([title, [author, far, days]], i) => ({ id: "e2_" + i, title, author, far, days: Object.entries(days).sort(), sec: Object.values(days).reduce((a, b) => a + b, 0) * 60 }));
  return {
    books: entries.filter((b) => !forgotten.includes(b.title)).map(({ id, title, author, far, sec }) => ({ id, title, author, finished: far === "f", percent: far === "f" ? 4 : far, read_sec: sec, format: "epub" })),
    all: entries.map(({ id, title, author, far, days, sec }) => ({ id, title: `${title} - ${author}`, finished: far === "f", first_date: days[0][0], last_date: days.at(-1)[0], sec })),
    days: entries.flatMap(({ id, title, days }) => days.map(([date, minutes]) => ({ date, id, sec: minutes * 60, title }))).sort((a, b) => a.date.localeCompare(b.date)),
  };
}
const THREE = library({ Emma: ["Jane Austen", "f", { "2026-12-14": 240, "2026-12-16": 240 }], Kim: ["Rudyard Kipling", 25, { "2026-12-20": 60 }], Ulysses: ["James Joyce", 10, { "2026-12-17": 120 }] });
const many = (n, title = (i) => `The Book Number ${i}`) => library(Object.fromEntries(Array.from({ length: n }, (_, i) => [title(i), ["Somebody Else", "f", { [`2026-${String(1 + i % 12).padStart(2, "0")}-1${i % 9}`]: 90 }]])));
const key = (name, phase = "down") => ({ type: "key", key: name, phase }), press = (name) => [key(name), key(name, "up")];

test("the page gets every book as it was read, from the code and from the file", { skip }, () => {
  const { last, files } = run(THREE), books = [["2026", [
    { title: "Emma", author: "Jane Austen", pages: 400, status: "complete", read: 1, on: [20261214, 20261216] },
    { title: "Ulysses", author: "James Joyce", pages: 1000, status: "paused", read: 0.1, on: [20261217] },
    { title: "Kim", author: "Rudyard Kipling", pages: 200, status: "reading", read: 0.25, on: [20261220] }]]];
  assert.deepEqual([...booksFromLicorice(last.code, NOW).years], books);
  assert.deepEqual([...booksFromLicorice(files[FILE], NOW).years], books);
  assert.match(last.code, /^https:\/\/wesleysmyth\.github\.io\/portolan\.koplugin\/#licorice=\//);
  assert.match(last.text, /3 books/); assert.match(last.text, /2026/); assert.ok(last.dots >= 4);
});

test("the file opens the page by itself, and with a click where that is switched off", { skip }, () => {
  const html = run(THREE).files[FILE], [, address] = /<meta http-equiv="refresh" content="0; url=([^"]+)">/.exec(html);
  assert.match(html, /^<!DOCTYPE html>\n<meta charset="utf-8">/); assert.ok(html.includes(`<a href="${address}">`)); assert.equal(new URL(address).hash.slice(0, 11), "#licorice=/");
});

test("titles in any language, with every sign that means something in a link", { skip }, () => {
  const title = "50% / ~Ночь~ + «été» & #1, or: \"why?\" 夜 à-b_c.d", { last, files } = run(library({ [title]: ["Анна <a>", "f", { "2026-12-14": 90 }] }));
  for (const text of [last.code, files[FILE]]) { const [[, [book]]] = booksFromLicorice(text, NOW).years; assert.deepEqual([book.title, book.author], [title, "Анна <a>"]); }
});

test("a long pause between two evenings, over the end of a year and a leap day", { skip }, () => {
  const days = { "2027-12-31": 60, "2028-01-01": 60, "2028-02-28": 60, "2028-03-01": 60, "2028-12-31": 60, "2029-01-01": 60 }, { files } = run(library({ Emma: ["", "f", days] }));
  assert.deepEqual([...booksFromLicorice(files[FILE], Date.UTC(2029, 1) / 1000).years.values()][0][0].on, Object.keys(days).map((d) => +d.replaceAll("-", "")));
});

test("the same reader always gives the same code, also when books end on the same day", { skip }, () => {
  const scene = library(Object.fromEntries("Emma Kim Ulysses Dune Solaris Walden Momo Candide Dracula".split(" ").map((title) => [title, ["", "f", { "2026-12-14": 30 }]])));
  assert.deepEqual(list(run(scene).last.code)[0][1], "Emma Kim Ulysses Dune Solaris Walden Momo Candide Dracula".split(" "));
});

test("no day is lost at the end of a month, and none at the edges of a long pause", { skip }, () => {
  const from = (first, gaps) => gaps.reduce((all, gap) => [...all, all.at(-1) + gap * 864e5], [Date.parse(first)]).map((t) => new Date(t).toISOString().slice(0, 10));
  const ends = "01-31 02-28 02-29 03-31 04-30 05-31 06-30 07-31 08-31 09-30 10-31 11-30 12-31".split(" ").map((d) => "2024-" + d), pauses = from("2025-01-01", [1, 51, 52, 53, 104, 105, 400]);
  for (const days of [ends, pauses]) assert.deepEqual([...booksFromLicorice(run(library({ Emma: ["", "f", Object.fromEntries(days.map((d) => [d, 60]))] })).files[FILE], Date.UTC(2030, 0) / 1000).years.values()][0][0].on, days.map((d) => +d.replaceAll("-", "")));
});

test("a look inside is neither a book nor a day of reading", { skip }, () => {
  const { last } = run(library({ Emma: ["", "f", { "2026-12-14": 90, "2026-12-15": 0.5, "2026-12-16": 1 }], Kim: ["", 1, { "2026-12-18": 9 }] }));
  assert.deepEqual([...booksFromLicorice(last.code, NOW).years.values()][0].map((b) => [b.title, b.on]), [["Emma", [20261214, 20261216]]]);
  assert.match(last.text, /1 book\b/);
});

test("a book that the reader only knows by the name of its file still counts", { skip }, () => {
  const scene = library({ Emma: ["Jane Austen", "f", { "2026-12-14": 90 }], Kim: ["Rudyard Kipling", 50, { "2026-12-16": 90 }] }, { forgotten: ["Emma", "Kim"] });
  assert.deepEqual([...booksFromLicorice(run(scene).last.code, NOW).years.values()][0].map((b) => [b.title, b.author, b.status, b.pages]), [["Emma", "Jane Austen", "complete", 75], ["Kim", "Rudyard Kipling", "reading", 150]]);
});

test("a book without days counts on the days when it was begun and ended", { skip }, () => {
  const { all, books } = library({ Emma: ["", "f", { "2026-11-14": 90, "2026-11-20": 90 }] });
  assert.deepEqual([...booksFromLicorice(run({ all, books, days: [] }).last.code, NOW).years.values()][0][0].on, [20261114, 20261120]);
});

test("a day with a wrong clock is left out, and the book keeps its other days", { skip }, () => {
  for (const wrong of ["1970-01-01", "2000-01-01"]) {
    const { last, files } = run(library({ Emma: ["Jane Austen", "f", { [wrong]: 30, "2026-11-14": 60, "2026-12-14": 60 }], Kim: ["", 25, { "2026-12-20": 60 }] }));
    for (const text of [last.code, files[FILE]]) assert.deepEqual([...booksFromLicorice(text, NOW).years].map(([year, books]) => [year, books.map((b) => [b.title, b.on])]), [["2026", [["Emma", [20261114, 20261214]], ["Kim", [20261220]]]]], wrong);
  }
});

test("a day from a clock that was ahead doesn't put a book into a year that hasn't come yet", { skip }, () => {
  const scene = library({ Emma: ["", "f", { "2026-11-01": 60, "2037-01-01": 5 }], Kim: ["", "f", { "2026-12-01": 60 }] }), { last } = run(scene);
  assert.match(last.text, /2026: 2 books/); assert.doesNotMatch(last.text, /[<>]/); assert.deepEqual(list(last.code), [["2026", ["Emma", "Kim"]]]);
  for (const clock of [{ valid: false }, { valid: true, year: 2025, month: 12, day: 31 }]) { const got = run({ ...THREE, clock }); assert.deepEqual(list(got.last.code)[0][1], ["Emma", "Ulysses", "Kim"], "a clock that lost its time takes nothing away"); }
});

test("a book whose days nobody knows is in the file, and the page asks for its year", { skip }, () => {
  const emma = ["Jane Austen", "f", { "1970-01-01": 90 }], both = run(library({ Emma: emma, Kim: ["", "f", { "2026-12-20": 60 }] }));
  assert.deepEqual(booksFromLicorice(both.files[FILE], NOW).undated.map((b) => [b.title, b.author]), [["Emma", "Jane Austen"]]); assert.deepEqual(list(both.last.code), [["2026", ["Kim"]]]);
  const none = library({ Emma: emma }); for (const scene of [none, { ...none, all: none.all.map(({ first_date, last_date, ...b }) => b) }]) {
    const { last, files } = run(scene); assert.equal(booksFromLicorice(files[FILE], NOW).undated.length, 1);
    assert.equal(last.code, null); assert.doesNotMatch(last.text, /No book/, "there is one"); assert.match(last.text, /which days.*Portolan\.html/);
    assert.match(run({ ...scene, broken: { write: true } }).last.text, /couldn.t save/, "and no promise without a file");
  }
});

test("a year that has outgrown the whole titles still comes from the same reader, so the page has nothing to ask", { skip }, () => {
  const year = (n) => { const { last, files } = run(many(n, (i) => `Number ${i}: A Novel About the Sea`)); return [last.code, files[FILE]].map((text) => booksFromLicorice(text, NOW)); };
  const [few] = year(5), [grown, whole] = year(16), titles = (found) => found.years.get("2026").map((b) => b.title);
  assert.ok(titles(few).every((t) => t.endsWith("Sea")) && titles(grown).every((t) => /^Number \d+$/.test(t)) && titles(whole).every((t) => t.endsWith("Sea")), "the code of sixteen has short titles");
  for (const [old, now] of [[few, grown], [few, whole], [grown, whole], [whole, grown]]) assert.deepEqual(join(old, now, old.years).clash, []);
});

test("one odd entry in the statistics doesn't take the others with it", { skip }, () => {
  const { all, books, days } = library({ Emma: ["Jane Austen", "f", { "2026-12-14": 90, "2026-12-16": 90 }], Kim: ["Rudyard Kipling", 50, { "2026-12-15": 90 }] }), without = (list, what, value) => list.map((b, i) => { if (i) return b; const { [what]: _, ...rest } = b; return value == null ? rest : { ...rest, [what]: value }; });
  const got = (scene) => { const { last } = run(scene); assert.ok(last.code, last.text); return [...booksFromLicorice(last.code, NOW).years.values()][0].map((b) => [b.title, b.author, b.on.length].join()).sort(); }, EMMA = "Emma,Jane Austen,2", KIM = "Kim,Rudyard Kipling,1";
  for (const [why, scene, want] of [
    ["no time", { all: without(all, "sec"), books, days }, [KIM]],
    ["no id: only the first and the last day are known", { all: without(all, "id"), books, days }, [EMMA, KIM]],
    ["no id in the other list", { all, books: without(books, "id"), days }, [EMMA, KIM]],
    ["a day without a time", { all, books, days: without(days, "sec") }, ["Emma,Jane Austen,1", KIM]],
    ["no first day", { all: without(all, "first_date"), books, days }, [EMMA, KIM]],
    ["an empty first day", { all: without(all, "first_date", ""), books, days }, [EMMA, KIM]],
    ["a first day that is none", { all: without(all, "first_date", "never"), books, days }, [EMMA, KIM]],
    ["a last day that is none", { all: without(all, "last_date", "never"), books, days }, [EMMA, KIM]],
    ["a month that is none", { all: without(all, "first_date", "2026-00-10"), books, days }, [EMMA, KIM]],
    ["a day that is none, and no others", { all: without(all, "first_date", "2026-02-30"), books, days: days.filter((d) => d.id !== all[0].id) }, ["Emma,Jane Austen,1", KIM]],
    ["a last day in 9999", { all: without(all, "last_date", "9999-12-31"), books, days }, [EMMA, KIM]],
    ["no name anywhere", { all: without(all, "title"), books: without(books, "title"), days }, [KIM]],
    ["no name of the file", { all: without(all, "title"), books, days }, [EMMA, KIM]],
    ["an empty title: the name of the file has to do", { all, books: without(books, "title", ""), days }, [EMMA, KIM]],
    ["no author", { all, books: without(books, "author"), days }, ["Emma,,2", KIM]],
    ["no percent", { all, books: without([...books].reverse(), "percent"), days }, [EMMA, KIM]],
  ]) assert.deepEqual(got(scene), want, why);
});

test("the code shows one year, each press or swipe leads to the next one, the file has them all", { skip }, () => {
  const year = (y, n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`Book ${y}.${i}`, ["", "f", { [`${y}-01-0${i + 1}`]: 60 }]]));
  const scene = library({ ...year(2023, 3), ...year(2024, 3), ...year(2025, 4), ...year(2026, 3), ...year(2027, 1) }), touch = (x, y, gesture = "tap") => [{ type: "pointer", phase: "down", x, y }, { type: "pointer", phase: "up", gesture, x, y }];
  const { screens, files, first } = run({ ...scene, keys: [...press("left"), ...press("left"), ...press("right"), ...press("up"), ...press("down"), ...touch(60, 90), ...touch(400, 90), ...touch(240, 400), ...touch(240, 400, "swipe_right"), ...touch(240, 400, "swipe_left"), ...press("right"), ...press("right"), ...press("right")] });
  assert.deepEqual(list(files[FILE]).map(([y, b]) => [y, b.length]).sort(), [["2023", 3], ["2024", 3], ["2025", 4], ["2026", 3], ["2027", 1]]);
  assert.deepEqual(list(first.code).map(([y]) => y), ["2026"], "a year with only a start doesn't come first");
  assert.equal(screens.filter((s) => s.code).map((s) => list(s.code)[0][0].slice(2)).join(" "), "26 25 24 25 24 25 24 25 24 25 26 27", "a press is one step, and at the end nothing happens");
});

test("the code stays black on white when the reader shows white on black, because not every phone reads it the other way round", { skip }, () => {
  for (const dark of [false, true]) assert.ok(run({ ...THREE, dark }).last.blackOnWhite, `dark mode: ${dark}`);
});

test("the back key belongs to the system, every other one to the app", { skip }, () => {
  assert.deepEqual(run({ ...THREE, keys: [...press("left"), ...press("back")] }).taken, ["true", "true", "false", "false"]);
});

test("subtitles go first when a year is too long for a code", { skip }, () => {
  const { last } = run(many(12, (i) => `Number ${i}: A Long Subtitle that Nobody Needs on a Sea Chart (The Unabridged Edition)`));
  assert.deepEqual(list(last.code)[0][1].sort(), Array.from({ length: 12 }, (_, i) => `Number ${i}`).sort());
  assert.ok(last.dots >= 4);
});

test("where only the name of the file is known, its author stays when the subtitle goes", { skip }, () => {
  const names = ["Emma_ A Novel in Three Volumes", "Kim (Penguin Classics Deluxe Edition)", "Dune"], scene = library(Object.fromEntries([...names, ...Array.from({ length: 9 }, (_, i) => `Number ${i} (The Unabridged Edition with Notes)`)].map((title) => [title, ["Jane Austen", "f", { "2026-12-14": 90 }]])));
  const got = [...booksFromLicorice(run({ ...scene, books: [] }).last.code, NOW).years.values()][0];
  assert.deepEqual(got.slice(0, 3).map((b) => b.title), ["Emma", "Kim", "Dune"]); assert.ok(got.every((b) => b.author === "Jane Austen"));
});

test("a year that doesn't fit at all has no code, says so and names the file", { skip }, () => {
  const { last, files } = run(many(60));
  assert.equal(last.code, null); assert.match(last.text, /60 books/); assert.match(last.text, /60 books are too many .*Portolan\.html/); assert.equal(last.text.match(/Portolan\.html/g).length, 1, "said once");
  assert.equal(list(files[FILE])[0][1].length, 60);
});

test("a file of somebody else with this name is left alone, even one that can't be read", { skip }, () => {
  for (const more of [{}, { broken: { read: true } }]) {
    const { last, files } = run({ ...THREE, files: { [FILE]: "<p>My notes" }, ...more });
    assert.deepEqual(files, {}); assert.match(last.text, /another Portolan\.html/); assert.ok(last.code);
  }
  const large = run(many(400, (i) => `Книга с длинным названием ${i}`)).files[FILE]; assert.ok(large.length > 65536, "more than the reader gives at once");
  assert.ok(run({ ...THREE, files: { [FILE]: large } }).files[FILE].includes("Emma"), "and so is a very large one");
  assert.ok(run({ ...THREE, files: { [FILE]: run(many(2)).files[FILE] } }).files[FILE].includes("Emma"), "but the one from last time is replaced");
});

test("without a file the code is still there, and the screen doesn't promise one", { skip }, () => {
  for (const broken of [{ write: true }, { folder: true }]) { const { last } = run({ ...THREE, broken }); assert.ok(last.code); assert.match(last.text, /couldn.t save/i); assert.doesNotMatch(last.text, /open Portolan\.html/i); }
});

test("a reader without books, or one that says nothing, gets a sentence and no file", { skip }, () => {
  for (const scene of [{}, { broken: { reader: true } }, { ...THREE, broken: { all_books: true } }]) { const { last, files } = run(scene); assert.equal(last.code, null); assert.deepEqual(files, {}); assert.match(last.text, /ten minutes|can.t read/); }
});

test("a large library doesn't hold the reader up: no answer takes longer than half a second", { skip }, () => {
  const { slowest, files, screens } = run({ ...many(400), slow: 120 });
  assert.ok(slowest <= 500, `${slowest} ms`); assert.equal(list(files[FILE])[0][1].length, 400); assert.match(screens[0].text, /Reading/);
});
