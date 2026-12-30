// Reads what the app in xteink/app hands over: the books and days that Licorice, the system of the Xteink X4 Pro and X4 Classic, has counted.
// #licorice=/The+Lamp~Ada+Keeper~f~121~251231AB: title, author, f for finished or the percent read (nothing if the reader doesn't know it), minutes, first day. Then a letter for each next day: A is the day after.
import { pagesFor, WORTH_A_MAP, writer } from "./crosspoint.js";
import { tidy } from "./statistics.js";

const OLDEST = Date.UTC(2020, 0) / 864e5, LATELY = 90; // days. There was no such reader before, and a book that nobody has opened lately isn't being read now
const MOST = 5000; // books. Nobody has read so many on one, but anybody can write a link
const GAPS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"; // a dash: as long as the last letter, and nobody has read on that day
const words = (text) => { try { return tidy(decodeURIComponent(text.replaceAll("+", " "))); } catch { return ""; } };
const numberOf = (day) => +new Date(day * 864e5).toISOString().slice(0, 10).replaceAll("-", "");

function daysIn(text) {
  const [, y, m, d, gaps] = /^(\d\d)(\d\d)(\d\d)([A-Za-z-]*)$/.exec(text) || [], first = Date.UTC(2000 + +y, m - 1, d) / 864e5;
  if (!(first && numberOf(first) === +`20${y}${m}${d}`)) return []; // no such day
  const days = [first];
  let day = first;
  for (const gap of gaps) if (gap === "-") day += GAPS.length; else days.push(day += GAPS.indexOf(gap) + 1);
  return days;
}

function named(title, author) { // Licorice forgets the authors of older books. Then the title is the name of the file, mostly "Title - Author"
  const at = title.lastIndexOf(" - "), by = !author && at > 0 ? writer(title.slice(at + 3)) : "";
  return by ? { title: tidy(title.slice(0, at).replaceAll("_", " ")), author: by } : { title, author };
}

// Returns { years: Map(year -> books in the order of reading), undated: books without a day that can be } like booksFrom in lists.js, or null if the text is neither such a link nor the page that the app writes. now: in seconds
export function booksFromLicorice(text, now) {
  const [, link] = /^(?:\S*|\s*<[^]*?)#licorice=([^"\s]*)/.exec(text) || [], years = new Map(), found = [], undated = [];
  if (link == null) return null;
  for (const [title, author, far, minutes, spent] of link.split("/", MOST + 1).map((b) => b.split("~"))) {
    const days = daysIn(spent || "").filter((day) => day >= OLDEST && day < now / 86400 + 1), done = far === "f", read = done ? 1 : far === "" ? 0.5 : Math.min(1, far / 100 || 0); // a clock can be wrong for a day
    if (!words(title) || !(minutes * 60 >= WORTH_A_MAP)) continue;
    const book = { ...named(words(title), words(author)), pages: pagesFor(minutes * 60, read), status: done ? "complete" : "paused", read };
    if (days.length) found.push({ last: days.at(-1), book: { ...book, on: days.map(numberOf) } }); else undated.push(book);
  }
  found.sort((a, b) => a.last - b.last);
  if (found.at(-1)?.book.status === "paused" && found.at(-1).last > now / 86400 - LATELY) found.at(-1).book.status = "reading";
  for (const { book } of found) { const year = String(Math.floor(book.on.at(-1) / 10000)); if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated };
}
