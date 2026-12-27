import { isDatabase } from "./database.js";
import { arrive, leave } from "./hardcover.js";
import { booksFromKindle, booksFromSessions } from "./kindle.js";
import { booksFromKobo, isKobo } from "./kobo.js";
import { booksFromLibby } from "./libby.js";
import { booksFrom, clean, frontYear, pack, textOf, unpack } from "./lists.js";
import { fontsFor, paint, PAPERS } from "./picture.js";
import { booksFromStatistics } from "./statistics.js";
import { isZip } from "./zip.js";

const $ = (id) => document.getElementById(id);
const KEPT = "portolan";
const HARDCOVER = "", HERE = location.origin + location.pathname.replace(/index\.html$/, ""); // the public name of this page at Hardcover. Without one there is no button
const FROM_KINDLE = " Each tent is a day or a week of reading. Amazon gives no page counts, so the land comes from your hours, 50 pages for each.", NOTHING_ON_KINDLE = "No book in this Kindle history was open for ten minutes yet.";
const CLASSICS = { year: "2026", books: [["Dracula", "Bram Stoker", 418], ["The Time Machine", "H. G. Wells", 118], ["Pride and Prejudice", "Jane Austen", 432], ["Treasure Island", "Robert Louis Stevenson", 311],
  ["Ulysses", "James Joyce", 783, "abandoned"], ["Frankenstein", "Mary Shelley", 280], ["The War of the Worlds", "H. G. Wells", 192], ["Jane Eyre", "Charlotte Brontë", 532], ["The Hound of the Baskervilles", "Arthur Conan Doyle", 256],
  ["Emma", "Jane Austen", 474], ["Heart of Darkness", "Joseph Conrad", 112], ["Great Expectations", "Charles Dickens", 544], ["A Study in Scarlet", "Arthur Conan Doyle", 145], ["Kidnapped", "Robert Louis Stevenson", 276],
  ["Moby-Dick", "Herman Melville", 720, "reading"]].map(([title, author, pages, status = "complete"]) => ({ title, author, pages, status })) };
const own = Math.round(Math.min(screen.width, screen.height) * devicePixelRatio), tall = Math.round(Math.max(screen.width, screen.height) * devicePixelRatio);
const phone = matchMedia("(pointer: coarse)").matches && tall / own > 1.6 && own >= 700;
const SIZES = { portrait: ["Portrait, 3:4", 1680, 2240], square: ["Square", 1800, 1800], phone: phone ? ["This phone’s wallpaper", own, tall] : ["Phone wallpaper", 1170, 2532], desktop: ["Desktop wallpaper", 2560, 1440], print: ["A4 for printing", 2480, 3508], reader: ["E-reader", 1264, 1680] };

let year = CLASSICS.year, books = structuredClone(CLASSICS.books), years = null, paper = "parchment", size = "portrait", guest = false, days = null; // days: only from a link

// ---- the chart ----
let turn = 0, ready = null; // the picture as a file: Safari only shares what is there when the button is pressed
async function redraw() {
  const mine = ++turn, list = books.filter((b) => b.title.trim());
  $("save").disabled = $("link").disabled = $("share").disabled = !list.length;
  if (!list.length) { $("done").textContent = "The first book makes the first island."; return; }
  $("wait").hidden = false;
  const chosen = { year: year.trim() || "a year", books: list, days: guest ? days : null, together: $("together").checked }, [, w, h] = SIZES[size];
  await fontsFor(chosen);
  await new Promise((go) => setTimeout(go, 30)); // lets the browser show that something happens
  if (mine !== turn) return;
  let shown = 0, trouble = "";
  try { shown = paint($("paper"), chosen, w, h, paper, $("credit").checked); } catch (e) { trouble = e.message; }
  $("wait").hidden = true;
  ready = null;
  if (!trouble && !$("share").hidden) picture().then((b) => { if (mine === turn) ready = new File([b], name(), { type: "image/png" }); });
  $("done").textContent = trouble || (shown < list.length ? `Only the last ${shown} books fit on this size. A4 has the most room.` : "");
}
let soon;
function changed(wait = 350) {
  clearTimeout(soon); soon = setTimeout(redraw, wait);
  if (!guest) try { localStorage.setItem(KEPT, JSON.stringify({ year, books, years: years && [...years], paper, size, credit: $("credit").checked, together: $("together").checked })); } catch { /* a private window */ }
}

// ---- the list ----
function field(book, key, label, more = {}) {
  const input = Object.assign(document.createElement("input"), { className: key, value: String(book[key] || "").replaceAll("\n", ", "), placeholder: label, ...more });
  input.setAttribute("aria-label", label);
  input.addEventListener("input", () => { book[key] = key === "pages" ? Math.max(0, Math.min(99999, parseInt(input.value, 10) || 0)) : input.value; changed(); });
  return input;
}
function row(book) {
  const li = document.createElement("li"), sub = document.createElement("div"), status = document.createElement("select"), gone = document.createElement("button");
  sub.className = "sub";
  status.setAttribute("aria-label", "How far");
  for (const [value, text] of [["complete", "finished"], ["reading", "reading"], ["paused", "put aside"], ["abandoned", "gave up"]]) status.add(new Option(text, value));
  status.value = book.status;
  status.addEventListener("change", () => { book.status = status.value; changed(0); });
  Object.assign(gone, { type: "button", className: "gone", textContent: "×", title: "Remove" });
  gone.setAttribute("aria-label", `Remove ${book.title || "this book"}`);
  gone.addEventListener("click", () => { books.splice(books.indexOf(book), 1); const next = li.nextElementSibling || li.previousElementSibling; li.remove(); (next ? next.querySelector(".gone") : $("add")).focus(); changed(0); });
  sub.append(field(book, "author", "Author", { maxLength: 120 }), status);
  li.append(field(book, "title", "Title", { maxLength: 300 }), sub, field(book, "pages", "Pages", { type: "number", min: 0, max: 99999, inputMode: "numeric" }), gone);
  return li;
}
function show() {
  $("year").value = year;
  $("books").replaceChildren(...books.map(row));
  $("size").value = size;
  document.querySelector(`#papers [value=${paper}]`).checked = true;
  $("years").hidden = !years || years.size < 2;
  $("guest").hidden = !guest; $("open").hidden = $("list").hidden = guest;
}
function say(text, bad = false) { $("said").textContent = text; $("said").classList.toggle("bad", bad); }

function openYear(which) { year = which; books = years.get(which); show(); $("years").value = which; changed(0); }
function listYears() { $("years").replaceChildren(...[...years.keys()].sort().reverse().map((y) => new Option(`${y} (${years.get(y).length})`, y))); }
function take({ years: all, undated }, where, more = "", nothing = `There is no finished book ${where}.`) {
  if (!all.size) throw new Error(undated ? `None of the ${undated} finished books ${where} has a date, so there is no year to draw.` : nothing);
  years = all;
  listYears();
  openYear(frontYear(years));
  const many = years.get(year).length;
  say(`${many} ${many === 1 ? "book" : "books"} in ${year}.` + more + (undated ? ` ${undated} finished ${undated === 1 ? "book has" : "books have"} no date and can’t be placed.` : ""));
}
async function openFile(file) {
  if (!file) return;
  try {
    if (file.size > 3e8) throw new Error("This file is too large to be a list of books.");
    const bytes = new Uint8Array(await file.arrayBuffer());
    say("Reading the file …");
    await new Promise((go) => setTimeout(go, 30)); // a large library takes some seconds
    if (isDatabase(bytes) && isKobo(bytes)) take(booksFromKobo(bytes), "on this Kobo", " Each tent is a day or a week of reading. A Kobo counts words, not pages, so the pages are an estimate.", "No book on this Kobo was read yet.");
    else if (isDatabase(bytes)) take(booksFromStatistics(bytes), "in these statistics", " Each tent is a day or a week of reading. A book counts as finished when you have seen nine tenths of its pages. If that is wrong, change it in the list.", "No book in these statistics was open for ten minutes yet.");
    else if (isZip(bytes)) take(await booksFromKindle(bytes), "in this Kindle history", FROM_KINDLE, NOTHING_ON_KINDLE);
    else {
      const text = textOf(bytes), loans = booksFromLibby(text, Date.now()), sessions = booksFromSessions(text);
      if (sessions) take(sessions, "in this table", FROM_KINDLE + " This table alone doesn’t say who wrote a book and whether you finished it, so all count as finished. The whole Kindle.zip knows both.", NOTHING_ON_KINDLE);
      else if (loans) take(loans, "in this timeline", " Libby knows what you borrowed, not what you finished, so take out what you didn’t read. It has no page counts, so all islands get the same size until you type them in.", "There is no loan in this Libby timeline. If you had filtered it, export it again without the filter.");
      else take(booksFrom(text, new Date().getFullYear()), "in this file");
    }
  } catch (e) { say(e.message, true); }
}
async function fromHardcover() {
  const back = location.search;
  if (!HARDCOVER || !/[?&](code|error)=/.test(back)) return;
  history.replaceState(null, "", HERE + location.hash); // the code in the address works only once
  say("Reading your library at Hardcover …");
  try {
    const found = await arrive(HARDCOVER, back, HERE, sessionStorage, fetch, new Date().getFullYear());
    if (found) take(found, "in your Hardcover library"); else say("Hardcover was not connected. Nothing has changed.");
  } catch (e) { say(e.message, true); }
}

for (const [key, [name, back]] of Object.entries(PAPERS)) {
  const label = document.createElement("label"), input = Object.assign(document.createElement("input"), { type: "radio", name: "paper", value: key });
  label.style.background = `rgb(${back})`; label.title = name; input.setAttribute("aria-label", name);
  input.addEventListener("change", () => { paper = key; changed(0); });
  label.append(input); $("papers").append(label);
}
for (const [key, [name]] of Object.entries(SIZES)) $("size").add(new Option(name, key));
$("size").addEventListener("change", () => { size = $("size").value; changed(0); });
for (const tick of ["credit", "together"]) $(tick).addEventListener("change", () => changed(0));
$("year").addEventListener("input", () => { year = $("year").value; changed(); });
$("years").addEventListener("change", () => openYear($("years").value));
$("list").addEventListener("submit", (e) => e.preventDefault());
$("pick").addEventListener("click", () => $("file").click());
for (const part of document.querySelectorAll(".hardcover")) part.hidden = !HARDCOVER;
$("connect").addEventListener("click", async () => { try { location.href = await leave(HARDCOVER, HERE, sessionStorage); } catch { say("This browser doesn’t let the page connect to Hardcover. Its CSV export works, too.", true); } });
$("file").addEventListener("change", () => { openFile($("file").files[0]); $("file").value = ""; });
addEventListener("dragover", (e) => e.preventDefault());
addEventListener("drop", (e) => { e.preventDefault(); if (!guest) openFile(e.dataTransfer.files[0]); });
function add() { const book = { title: "", author: "", pages: 0, status: "complete" }; books.push(book); $("books").append(row(book)); $("books").lastChild.querySelector(".title").focus(); }
$("add").addEventListener("click", add);
$("clear").addEventListener("click", () => { if (books.length > 1 && !confirm("Empty the whole list?")) return; books = []; years = null; show(); say("Type a title to begin."); add(); changed(0); });
$("own").addEventListener("click", () => { history.replaceState(null, "", location.pathname); guest = false; start(); });

// ---- taking it along ----
const picture = () => new Promise((good, bad) => $("paper").toBlob((b) => (b ? good(b) : bad(new Error("no picture"))), "image/png"));
const name = () => `books-${(year.trim() || "chart").replace(/[^\p{L}\p{N}]+/gu, "-")}.png`;
$("save").addEventListener("click", async () => {
  const a = Object.assign(document.createElement("a"), { href: URL.createObjectURL(await picture()), download: name() });
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 30000);
  $("done").innerHTML = 'Saved. Portolan is open source, <a href="https://github.com/wesleysmyth/portolan.koplugin">the code is on GitHub</a>.';
});
if (navigator.canShare?.({ files: [new File([""], "a.png", { type: "image/png" })] })) {
  $("share").hidden = false;
  $("share").addEventListener("click", async () => { if (ready) try { await navigator.share({ files: [ready] }); } catch (e) { if (e.name !== "AbortError") $("done").textContent = "Sharing didn’t work here. Save the picture instead."; } });
}
$("link").addEventListener("click", async () => {
  let link = "", copied;
  const making = pack(year, books.filter((b) => b.title.trim()), $("together").checked).then((c) => location.href.split("#")[0] + "#c=" + c);
  try { // Safari wants the copying to begin at once, before the link is ready
    copied = navigator.clipboard.write([new ClipboardItem({ "text/plain": making.then((l) => new Blob([l], { type: "text/plain" })) })]).then(() => true, () => false);
  } catch { copied = false; }
  try { link = await making; }
  catch { $("done").textContent = "This browser is too old to make a link. The picture can still be saved."; return; }
  try { if (!(await copied)) await navigator.clipboard.writeText(link); $("done").textContent = "Copied. Whoever opens the link sees this chart and can read the list."; }
  catch { prompt("Copy this link:", link); }
});

async function start() {
  let kept = null;
  const sent = /^#c=([\w-]+)$/.exec(location.hash);
  if (sent) try { kept = await unpack(sent[1]); guest = kept.books.length > 0; } catch { kept = null; }
  const broken = location.hash.startsWith("#c=") && !guest;
  if (!guest) try { kept = JSON.parse(localStorage.getItem(KEPT)); kept = { ...kept, ...clean(kept.year, kept.books) }; } catch { kept = null; }
  $("together").checked = kept?.together === true;
  if (kept?.books?.length) {
    year = kept.year; books = kept.books; days = kept.days ?? null;
    if (PAPERS[kept.paper]) paper = kept.paper;
    if (SIZES[kept.size]) size = kept.size;
    if (kept.credit === false) $("credit").checked = false;
    try { years = kept.years ? new Map(kept.years.map(([y, list]) => [String(y), clean(y, list).books])) : null; } catch { years = null; }
    if (years) { listYears(); if (years.has(year)) { books = years.get(year); $("years").value = year; } }
    if (!guest) say("This is the list you had here last time.");
  } else { year = CLASSICS.year; books = structuredClone(CLASSICS.books); }
  if (broken) say("The chart in this link can’t be read. Maybe a piece of the link is missing.", true);
  show(); redraw();
}
addEventListener("hashchange", () => { guest = false; start(); });
start().then(fromHardcover);
