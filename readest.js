// Reads a backup of Readest. In it library.json knows how far a book was read and how it ended, and statistics.json when which page was open.
// https://github.com/readest/readest/blob/v0.12.36/apps/readest-app/src/services/backupService.ts
import { HEARD } from "./bookorbit.js";
import { pagesFor, WORTH_A_MAP, writer } from "./crosspoint.js";
import { Told } from "./database.js";
import { textOf } from "./lists.js";
import { tidy, yearsOf } from "./statistics.js";
import { filesIn } from "./zip.js";

const STATUS = { finished: "complete", abandoned: "paused" }; // on the screen "abandoned" is called "On hold"
const isSound = (b) => /^(OPDSAUDIO|BOOKORBIT|M4B)$/.test(b.format) || (b.format === "ABS" && (b.absMediaType ?? b.metadata?.absMediaType) !== "ebook"); // audiobooks have seconds where others have pages
const FAR_ENOUGH = 0.9; // the last tenth is often notes and advertising
const TURNED = /^((?:(?:le|la|de|du|van|von|der) )*[^\s,]+), ([^,]+)$/i; // "Le Guin, Ursula K.", as some files have it, but not "Neil Gaiman, Terry Pratchett"
const endOf = (b) => (b.readingStatus === "finished" && b.readingStatusUpdatedAt / 1000) || undefined; // when somebody marked it so, in seconds

// Returns { years: Map(year -> books in the order of reading), undated, days: whether it says when somebody read }, or null if this is another zip file.
export async function booksFromReadest(file) {
  let files;
  try { files = await filesIn(file); } catch { return null; }
  if (!files.has("library.json") && !files.has("settings.json")) return null;
  if (!files.has("library.json")) throw new Told("This backup of Readest has only the settings. Make another one with “Library” ticked.");
  try {
    const open = async (name) => JSON.parse(textOf(await files.get(name)())), library = new Map((await open("library.json")).map((b) => [b.hash, b])), days = files.has("statistics.json");
    const { books, events } = days ? await open("statistics.json") : { books: [], events: [] }, last = new Map(events.map((e) => [e.bookMd5, e])); // they are in the order of reading
    for (const { bookMd5: hash, title, authors: author } of books) if (!library.has(hash)) library.set(hash, { hash, title, author });
    const rows = [...library.values()].map((book) => {
      const { hash: id, title, author, progress, pageCount, duration, readingStatus } = book, sound = isSound(book), { page, totalPages } = last.get(id) || {}, [at, all] = progress || [page, totalPages];
      return { id, title, authors: writer(tidy(author).split("\n")[0].replace(TURNED, "$2 $1")), pages: sound ? pagesFor((duration || all || 0) * HEARD, 1) : all || pageCount, total_read_pages: sound ? 0 : at, status: STATUS[readingStatus] || (at / all >= FAR_ENOUGH ? "complete" : ""), ended: endOf(book) };
    });
    const later = new Map(), isLater = (e) => e.startTime > endOf(library.get(e.bookMd5)); // who looks something up in a finished book has not read it again
    for (const e of events) if (isLater(e)) later.set(e.bookMd5, (later.get(e.bookMd5) || 0) + e.duration);
    return { ...yearsOf(rows, events.filter((e) => !isLater(e) || later.get(e.bookMd5) >= WORTH_A_MAP).map((e) => ({ id_book: e.bookMd5, start_time: e.startTime, duration: e.duration }))), days };
  } catch { throw new Error("This backup of Readest is damaged or was copied only in part. Make another one."); }
}
