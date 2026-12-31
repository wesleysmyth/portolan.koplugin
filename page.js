import { bmpOf } from "./bmp.js";
import { booksFromBookOrbit, fileOfBookOrbit } from "./bookorbit.js";
import { booksFromCrossPoint } from "./crosspoint.js";
import { isDatabase } from "./database.js";
import { arrive, leave } from "./hardcover.js";
import { booksFromKindle, booksFromSessions } from "./kindle.js";
import { KINDS } from "./kinds.js";
import { booksFromKobo, isKobo } from "./kobo.js";
import { booksFromLibby } from "./libby.js";
import { booksFromLicorice } from "./licorice.js";
import { booksFrom, clean, fillYears, frontYear, join, pack, same, textOf, unpack } from "./lists.js";
import { fontsFor, paint, PAPERS, readable } from "./picture.js";
import { booksFromReadest } from "./readest.js";
import { booksFromStatistics } from "./statistics.js";
import { isZip } from "./zip.js";

const $ = (id) => document.getElementById(id);
const KEPT = "portolan", YEARS = [$("years"), $("into")]; // two menus of years: above the list, and where books without a date go
const HARDCOVER = "", HERE = location.origin + location.pathname.replace(/index\.html$/, ""); // the public name of this page at Hardcover. Without one there is no button
const FROM_KINDLE = " A small empty tent is a day of reading, a large filled one a week. Amazon gives no page counts, so the land comes from your hours, 50 pages for each.", NOTHING_ON_KINDLE = "No book in this Kindle history was open for ten minutes yet.";
const CLASSICS = { year: "2026", books: [["Dracula", "Bram Stoker", 418, "horror"], ["The Time Machine", "H. G. Wells", 118, "space"], ["Pride and Prejudice", "Jane Austen", 432, "love"], ["Treasure Island", "Robert Louis Stevenson", 311, "adventure"],
  ["Ulysses", "James Joyce", 783, "", "abandoned"], ["Frankenstein", "Mary Shelley", 280, "horror"], ["The War of the Worlds", "H. G. Wells", 192, "space"], ["Jane Eyre", "Charlotte Brontë", 532, "love"], ["The Hound of the Baskervilles", "Arthur Conan Doyle", 256, "crime"],
  ["Emma", "Jane Austen", 474, "love"], ["Heart of Darkness", "Joseph Conrad", 112], ["Great Expectations", "Charles Dickens", 544], ["A Study in Scarlet", "Arthur Conan Doyle", 145, "crime"], ["Kidnapped", "Robert Louis Stevenson", 276, "history"],
  ["Moby-Dick", "Herman Melville", 720, "adventure", "reading"]].map(([title, author, pages, kind, status = "complete"]) => ({ title, author, pages, status, ...(kind && { kind }) })) }; // the kinds of the plugin's sample
const own = Math.round(Math.min(screen.width, screen.height) * devicePixelRatio), tall = Math.round(Math.max(screen.width, screen.height) * devicePixelRatio);
const phone = matchMedia("(pointer: coarse)").matches && tall / own > 1.6 && own >= 700;
const CUSTOM = "choose <i>Custom</i> under Settings, Display, Sleep Screen."; // where CrossPoint asks for the picture
const SIZES = { portrait: ["Portrait, 3:4", 1680, 2240], square: ["Square", 1800, 1800], phone: phone ? ["This phone’s wallpaper", own, tall] : ["Phone wallpaper", 1170, 2532], desktop: ["Desktop wallpaper", 2560, 1440], print: ["A4 for printing", 2480, 3508], reader: ["E-reader", 1264, 1680],
  x4: ["Xteink X4 (CrossPoint, Licorice)", 480, 800, `With CrossPoint ${CUSTOM} With Licorice open the file on the reader, press Select and choose <i>Set as lock screen</i>.`],
  x3: ["Xteink X3 (CrossPoint)", 528, 792, `On the reader ${CUSTOM}`] }; // with a last sentence: a sleep picture for a panel with four greys, and what to do on the reader

let year = CLASSICS.year, books = structuredClone(CLASSICS.books), years = null, paper = "parchment", size = "portrait", guest = false, days = null, undated = [], theirs = new Map(), orbit = {}; // orbit: the files of BookOrbit, of which the second completes the first; days: only from a link; undated: books that wait for a year; theirs: the years as a reader with Licorice gave them last time

// ---- the chart ----
let turn = 0, made = {}; // for what the picture on the screen was painted
let ready = null; // the picture as a file: Safari only shares what is there when the button is pressed
async function redraw() {
  const mine = ++turn, list = books.filter((b) => b.title.trim());
  $("list").classList.toggle("genres", $("kinds").checked); // shows the menus
  $("save").disabled = $("link").disabled = $("share").disabled = !list.length; $("paper").classList.toggle("old", !list.length);
  if (!list.length) { $("done").textContent = "The first book makes the first island."; return; }
  $("wait").hidden = false;
  const chosen = { year: year.trim() || "a year", books: list, days: guest ? days : null, together: $("together").checked, route: $("route").checked, kinds: $("kinds").checked, flag: $("flag").checked }, [, w, h, panel = false] = SIZES[size], on = paper;
  await fontsFor(chosen);
  await new Promise((go) => setTimeout(go, 30)); // lets the browser show that something happens
  if (mine !== turn) return;
  let shown = 0, trouble = "";
  try { shown = paint($("paper"), chosen, w, h, on, $("credit").checked, panel); made = { panel, night: on === "night" }; } catch (e) { trouble = e.message; }
  $("wait").hidden = true;
  ready = null;
  if (!trouble && !$("share").hidden) prepare().catch(() => {});
  const fit = shown < list.length ? `Only the last ${shown} books fit on this size. A4 has the most room.` : "";
  const none = !chosen.kinds || list.some((b) => b.kind) ? "" : guest ? "This link says nothing about genres, so there are no symbols." : "No book here has a genre yet. Choose one in the list, or open an export that has shelves, tags or genres.";
  $("done").textContent = trouble || [fit, none].filter(Boolean).join(" ");
}
let soon;
const remembered = () => { try { return JSON.parse(localStorage.getItem(KEPT)); } catch { return null; } }; // null also in a private window
function changed(wait = 350) {
  clearTimeout(soon); soon = setTimeout(redraw, wait);
  if (years) listYears(); // the numbers of books
  if (!guest) try { localStorage.setItem(KEPT, JSON.stringify({ year, books, years: years && [...years], undated, ...(theirs.size && { theirs: [...theirs] }), paper, size, credit: $("credit").checked, together: $("together").checked, route: $("route").checked, kinds: $("kinds").checked, flag: $("flag").checked })); } catch { /* a private window */ }
}

// ---- the list ----
function field(book, key, label, more = {}) {
  const input = Object.assign(document.createElement("input"), { className: key, value: String(book[key] || "").replaceAll("\n", ", "), placeholder: label, ...more });
  input.setAttribute("aria-label", label);
  input.addEventListener("input", () => { book[key] = key === "pages" ? Math.max(0, Math.min(99999, parseInt(input.value, 10) || 0)) : input.value; changed(); });
  return input;
}
function genre(book) { // the style sheet shows it when symbols are wanted
  const menu = document.createElement("select");
  menu.className = "genre";
  menu.add(new Option("no genre", ""));
  for (const [kind, name] of Object.entries(KINDS).sort((a, b) => a[1].localeCompare(b[1], "en"))) menu.add(new Option(name, kind));
  menu.value = book.kind || "";
  menu.addEventListener("change", () => { if (menu.value) book.kind = menu.value; else delete book.kind; changed(0); });
  return menu;
}
function row(book) {
  const li = document.createElement("li"), sub = document.createElement("div"), status = document.createElement("select"), gone = document.createElement("button");
  sub.className = "sub";
  status.setAttribute("aria-label", "How far");
  for (const [value, text] of [["complete", "finished"], ["reading", "reading"], ["paused", "put aside"], ["abandoned", "gave up"]]) status.add(new Option(text, value));
  status.value = book.status;
  status.addEventListener("change", () => { book.status = status.value; changed(0); });
  Object.assign(gone, { type: "button", className: "gone", textContent: "×", title: "Remove" });
  gone.addEventListener("click", () => { books.splice(books.indexOf(book), 1); const next = li.nextElementSibling || li.previousElementSibling; li.remove(); (next ? next.querySelector(".gone") : $("add")).focus(); changed(0); });
  sub.append(field(book, "author", "Author", { maxLength: 120 }), status);
  const title = field(book, "title", "Title", { maxLength: 300 }), menu = genre(book);
  const call = () => { const it = book.title.trim() || "this book"; gone.setAttribute("aria-label", `Remove ${it}`); menu.setAttribute("aria-label", `Genre of ${it}`); }; // for a screen reader
  title.addEventListener("input", call); call();
  li.append(title, sub, field(book, "pages", "Pages", { type: "number", min: 0, max: 99999, inputMode: "numeric" }), gone, menu);
  return li;
}
function offer() { // the books without a date, the newest first
  const count = () => { $("undated").hidden = !undated.length; $("undated").querySelector("summary").textContent = undated.length === 1 ? "1 book without a date" : `${undated.length} books without a date`; };
  $("undated").querySelector("ul").replaceChildren(...undated.toReversed().map((book) => {
    const li = document.createElement("li"), put = Object.assign(document.createElement("button"), { type: "button", textContent: "+" }), title = Object.assign(document.createElement("i"), { textContent: book.title });
    put.setAttribute("aria-label", `Add ${book.title}`); put.title = "Add";
    put.addEventListener("click", () => {
      const end = books.findLastIndex((b) => b.status !== "reading") + 1, next = li.nextElementSibling || li.previousElementSibling; // what is being read now stays last
      undated.splice(undated.indexOf(book), 1); books.splice(end, 0, book);
      $("books").insertBefore(row(book), $("books").children[end] || null);
      li.remove(); count(); say(`${book.title} is now in ${year}.`); (next ? next.querySelector("button") : $("add")).focus(); changed(0);
    });
    li.append(put, title, book.author && ` ${book.author}`, book.status === "abandoned" ? " (gave up)" : "");
    return li;
  }));
  count();
}
function show() {
  $("year").value = year;
  $("books").replaceChildren(...books.map(row));
  $("size").value = size;
  document.querySelector(`#papers [value=${paper}]`).checked = true;
  for (const menu of YEARS) menu.hidden = !years || years.size < 2;
  offer();
  $("guest").hidden = !guest; $("open").hidden = $("list").hidden = guest;
}
function say(text, bad = false) { $("said").textContent = text; $("said").classList.toggle("bad", bad); }

function openYear(which) { year = which; books = years.get(which); show(); changed(0); }
function listYears() { // in both menus
  const here = [...years].find(([, list]) => list === books)?.[0];
  for (const menu of YEARS) menu.replaceChildren(...[...years.keys()].sort().reverse().map((y) => new Option(`${y} (${years.get(y).length})`, y, y === here, y === here)));
  if (!here) for (const menu of YEARS) menu.selectedIndex = -1; // the year on the screen has a name of its own
}
function take(found, where, more = "", nothing = `There is no finished book ${where}.`, all = found) { // all: together with what was here before
  const lost = found.undated.length;
  if (!found.years.size && !lost) throw new Error(nothing);
  years = all.undated.length ? fillYears(all.years, new Date().getFullYear()) : all.years; undated = all.undated;
  openYear(found.years.size ? frontYear(found.years) : String(new Date(Date.now() - 31 * 864e5).getFullYear())); // in January most people still look back
  const many = years.get(year).length;
  say(many ? `${many} ${many === 1 ? "book" : "books"} in ${year}.` + more + (lost ? ` ${lost} ${lost === 1 ? "book has" : "books have"} no date. Choose a year and add ${lost === 1 ? "it" : "them"} below.` : "")
    : `No finished book ${where} has a date. Choose a year and add ${lost === 1 ? "the book" : `the ${lost} books`} below.`);
}
function bring(found, all) { // from the app for Licorice
  if (found.years.size) size = "x4";
  theirs = new Map([...theirs, ...structuredClone(found.years)]);
  take(found, "on this reader", " A small empty tent is a day of reading, a large filled one a week. Licorice gives no page counts, so the size of a book is a guess from your hours, 50 pages for each. If something is wrong, change it in the list.", "No book on this reader was open for ten minutes yet.", all);
}
function receive(found) { // whoever scans the app's code or opens its file didn't choose to lose anything
  const mine = { years: new Map(years || []), undated };
  if (![...mine.years.values()].includes(books) && ![[], CLASSICS.books].some((list) => same(books, list))) mine.years.set(year, books); // a list that was typed, or a year with a name of its own
  const { clash, ...all } = join(mine, found, theirs);
  if (clash.length && !confirm(`There is already another list for ${clash.join(", ")} in this browser. Put the books of this reader in its place?`)) { say("Nothing has changed. This is still your own list."); return; }
  bring(found, all);
}
function fromReader() { // the link in the app's code
  const found = booksFromLicorice(location.hash, Date.now() / 1000);
  if (!found) return;
  history.replaceState(null, "", HERE + location.search); // whoever gets this address later has other books
  try { receive(found); } catch (e) { say(e.message, true); }
}
async function openFile(file) {
  if (!file) return;
  const before = orbit; orbit = {};
  try {
    const zipped = isZip(new Uint8Array(await file.slice(0, 4).arrayBuffer()));
    if (!zipped && file.size > 3e8) throw new Error("This file is too large to be a list of books.");
    const bytes = zipped ? null : new Uint8Array(await file.arrayBuffer());
    say("Reading the file …");
    await new Promise((go) => setTimeout(go, 30)); // a large library takes some seconds
    if (zipped) {
      const backup = await booksFromReadest(file);
      if (backup) take(backup, "in this backup", (backup.days ? " A small empty tent is a day of reading, a large filled one a week." : " This backup has no reading days. Readest puts them in since version 0.12.12.") + " A book counts as finished when you marked it so or got past nine tenths of it. If that is wrong, change it in the list.", "No book in this backup was open for ten minutes or marked as finished yet.");
      else take(await booksFromKindle(file), "in this Kindle history", FROM_KINDLE, NOTHING_ON_KINDLE);
    }
    else if (isDatabase(bytes) && isKobo(bytes)) take(booksFromKobo(bytes), "on this Kobo", " A small empty tent is a day of reading, a large filled one a week. A Kobo counts words, not pages, so the pages are an estimate.", "No book on this Kobo was read yet.");
    else if (isDatabase(bytes)) take(booksFromStatistics(bytes), "in these statistics", " A small empty tent is a day of reading, a large filled one a week. A book counts as finished when you have seen nine tenths of its pages. If that is wrong, change it in the list.", "No book in these statistics was open for ten minutes yet.");
    else {
      const text = textOf(bytes), kind = fileOfBookOrbit(text), loans = booksFromLibby(text, Date.now()), sessions = booksFromSessions(text), history = booksFromCrossPoint(text, Date.now() / 1000), reader = booksFromLicorice(text, Date.now() / 1000);
      if (kind) {
        orbit = { ...before, [kind]: text };
        take(booksFromBookOrbit(orbit), "in this export", !orbit.timeline ? " Now open BookOrbit’s timeline as well, and the way through a book gets a tent for each day of reading."
          : " A small empty tent is a day of reading, a large filled one a week." + (orbit.history ? "" : " The timeline has no page counts, so the size of a book is a guess from your hours. Now open BookOrbit’s history as well, and it is right."), "No book in this export was open for ten minutes yet.");
      }
      else if (reader) receive(reader);
      else if (history) take(history, "in this history", " A small empty tent is a day of reading, a large filled one a week. CrossPoint gives no page counts, so the size of a book is a guess from your hours, 50 pages for each. A book counts as finished when you got past nine tenths of it. If that is wrong, change it in the list.", "No book in this history has ten minutes of reading yet.");
      else if (sessions) take(sessions, "in this table", FROM_KINDLE + " This table alone doesn’t say who wrote a book and whether you finished it, so all count as finished. The whole Kindle.zip knows both.", NOTHING_ON_KINDLE);
      else if (loans) take(loans, "in this timeline", " Libby knows what you borrowed, not what you finished, so take out what you didn’t read. It has no page counts, so all islands get the same size until you type them in.", "There is no loan in this Libby timeline. If you had filtered it, export it again without the filter.");
      else take(booksFrom(text, new Date().getFullYear()), "in this file");
    }
  } catch (e) { orbit = before; say(e.message, true); } // the list on the screen is still the old one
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
for (const tick of ["credit", "together", "route", "kinds", "flag"]) $(tick).addEventListener("change", () => changed(0));
$("year").addEventListener("input", () => { year = $("year").value; changed(); });
for (const menu of YEARS) menu.addEventListener("change", () => openYear(menu.value));
$("list").addEventListener("submit", (e) => e.preventDefault());
$("pick").addEventListener("click", () => $("file").click());
for (const part of document.querySelectorAll(".hardcover")) part.hidden = !HARDCOVER;
$("connect").addEventListener("click", async () => { try { location.href = await leave(HARDCOVER, HERE, sessionStorage); } catch { say("This browser doesn’t let the page connect to Hardcover. Its CSV export works, too.", true); } });
$("file").addEventListener("change", () => { openFile($("file").files[0]); $("file").value = ""; });
addEventListener("dragover", (e) => e.preventDefault());
addEventListener("drop", (e) => { e.preventDefault(); if (!guest) openFile(e.dataTransfer.files[0]); });
function add() { const book = { title: "", author: "", pages: 0, status: "complete" }; books.push(book); $("books").append(row(book)); $("books").lastChild.querySelector(".title").focus(); }
$("add").addEventListener("click", add);
$("clear").addEventListener("click", () => { if ((books.length > 1 || undated.length || years?.size > 1) && !confirm("Empty the whole list?")) return; books = []; years = null; undated = []; show(); say("Type a title to begin."); add(); changed(0); });
$("own").addEventListener("click", () => { history.replaceState(null, "", location.pathname); guest = false; start(); });

// ---- taking it along ----
const picture = () => new Promise((good, bad) => {
  const canvas = $("paper"), { width: w, height: h } = canvas, called = name(), file = (what, type) => good(new File([what], called, { type })); // the name of now: packing takes a moment
  if (!readable()) bad(new Error("To protect you, this browser hides the picture from the page, so the file would be blank. Allow it with the small icon next to the address and press the button again, or take a screenshot."));
  else if (made.panel) file(bmpOf(canvas.getContext("2d").getImageData(0, 0, w, h).data, w, h, made.night), "image/bmp");
  else canvas.toBlob((b) => (b ? file(b, "image/png") : bad(new Error("This browser couldn’t make a file of the picture. Take a screenshot instead."))), "image/png");
});
const prepare = (mine = turn) => picture().then((file) => { if (mine === turn) ready = file; });
const name = () => made.panel ? "sleep.bmp" : `books-${(year.trim() || "chart").replace(/[^\p{L}\p{N}]+/gu, "-")}.png`;
$("save").addEventListener("click", async () => {
  let file = ready;
  try { file ??= await picture(); } catch (e) { $("done").textContent = e.message; return; }
  const a = Object.assign(document.createElement("a"), { href: URL.createObjectURL(file), download: file.name });
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 30000);
  $("done").innerHTML = (file.name === "sleep.bmp" ? "Saved. Copy <code>sleep.bmp</code> to the top folder of the SD card. " + (made.panel || "") : "Saved.") + ' Portolan is open source, <a href="https://github.com/wesleysmyth/portolan.koplugin">the code is on GitHub</a>.';
});
if (navigator.canShare?.({ files: [new File([""], "a.png", { type: "image/png" })] })) {
  $("share").hidden = false;
  $("share").addEventListener("click", async () => { if (!ready) prepare().catch((e) => { $("done").textContent = e.message; }); else try { await navigator.share({ files: [ready] }); } catch (e) { if (e.name !== "AbortError") $("done").textContent = "Sharing didn’t work here. Save the picture instead."; } });
}
$("link").addEventListener("click", async () => {
  let link = "", copied;
  const making = pack(year, books.filter((b) => b.title.trim()), $("together").checked, $("route").checked, $("kinds").checked, $("flag").checked).then((c) => location.href.split("#")[0] + "#c=" + c);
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
  if (!guest) try { kept = remembered(); kept = { ...kept, ...clean(kept.year, kept.books, 5000) }; } catch { kept = null; }
  $("together").checked = kept?.together === true; $("route").checked = kept?.route === true; $("kinds").checked = kept?.kinds === true; $("flag").checked = kept?.flag === true;
  if (kept?.books?.length || kept?.undated?.length || kept?.years?.some?.((y) => y?.[1]?.length)) {
    year = kept.year; books = kept.books; days = kept.days ?? null;
    if (PAPERS[kept.paper]) paper = kept.paper;
    if (SIZES[kept.size]) size = kept.size;
    if (kept.credit === false) $("credit").checked = false;
    try { years = kept.years ? new Map(kept.years.map(([y, list]) => [String(y), clean(y, list, 5000).books])) : null; } catch { years = null; }
    try { undated = clean("", kept.undated, 5000).books; } catch { undated = []; } // an older version of this page kept none
    try { theirs = new Map(kept.theirs); } catch { theirs = new Map(); }
    if (years) { if (years.has(year)) books = years.get(year); listYears(); }
    if (!guest) say("This is the list you had here last time.");
  } else { year = CLASSICS.year; books = structuredClone(CLASSICS.books); }
  if (broken) say("The chart in this link can’t be read. Maybe a piece of the link is missing.", true);
  show(); redraw();
}
addEventListener("hashchange", () => { guest = false; start().then(fromReader); });
start().then(fromReader).then(fromHardcover);
