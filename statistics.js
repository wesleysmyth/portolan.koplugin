// Reads the reading statistics of KOReader, a SQLite database, without a database engine: whole tables are all it takes.
// The format: https://www.sqlite.org/fileformat2.html

const DAMAGED = "This file is damaged or was copied only in part. Copy it again while KOReader is closed.";
class Told extends Error {} // made for reading; everything else that goes wrong means a damaged file

export const isDatabase = (bytes) => new TextDecoder().decode(bytes.subarray(0, 16)) === "SQLite format 3\0";

// The columns of a table, from the words it was made with.
function columnsOf(sql) {
  const parts = [""];
  let depth = 0, quote = "";
  for (const c of sql.slice(sql.indexOf("(") + 1, sql.lastIndexOf(")")).replace(/--.*$/gm, "")) {
    if (quote) { if (c === quote) quote = ""; }
    else if (/["'`[]/.test(c)) quote = c === "[" ? "]" : c;
    else if (c === "(") depth++;
    else if (c === ")") depth--;
    else if (c === "," && !depth) { parts.push(""); continue; }
    parts[parts.length - 1] += c;
  }
  return parts.filter((p) => !/^\s*(constraint|primary|unique|check|foreign)\b/i.test(p)).map((p) => {
    const [, name = "", rest] = /^\s*("(?:[^"]|"")*"|`[^`]*`|\[[^\]]*\]|[^\s(]+)([^]*)$/.exec(p) || [];
    return { name: /^["`[]/.test(name) ? name.slice(1, -1).replaceAll('""', '"') : name, isRow: /^\s*integer\s+primary\s+key/i.test(rest) };
  });
}

// Map(name of a table -> function that goes through its rows)
export function tablesOf(bytes) {
  const whole = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), size = whole.getUint16(16) === 1 ? 65536 : whole.getUint16(16), usable = size - bytes[20];
  if (size < 512 || size & (size - 1) || usable < 480) throw new Told(DAMAGED);
  const letters = new TextDecoder(["utf-8", "utf-8", "utf-16le", "utf-16be"][whole.getUint32(56)] || "utf-8", { ignoreBOM: true });
  let view = whole, at = 0; // where the reading goes on
  function varint() {
    let v = 0;
    for (let i = 0; i < 8; i++) { const b = view.getUint8(at++); v = v * 128 + (b & 127); if (b < 128) return v; }
    return v * 256 + view.getUint8(at++);
  }
  function value(type) {
    if (type === 10 || type === 11) throw new Told(DAMAGED); // SQLite never writes these
    const from = at, long = type > 11 ? (type - (type & 1 ? 13 : 12)) / 2 : [0, 1, 2, 3, 4, 6, 8, 8, 0, 0][type];
    at += long;
    switch (type) {
      case 0: return null;
      case 1: return view.getInt8(from);
      case 2: return view.getInt16(from);
      case 3: return view.getInt8(from) * 65536 + view.getUint16(from + 1);
      case 4: return view.getInt32(from);
      case 5: return view.getInt16(from) * 2 ** 32 + view.getUint32(from + 2);
      case 6: return Number(view.getBigInt64(from));
      case 7: return view.getFloat64(from);
      case 8: return 0;
      case 9: return 1;
    }
    const piece = new Uint8Array(view.buffer, view.byteOffset + from, long);
    if (at > view.byteLength) throw new Told(DAMAGED);
    return type & 1 ? letters.decode(piece) : piece;
  }
  function record(count) { // the first so many values
    const from = at, end = from + varint(), types = [];
    while (at < end && types.length < count) types.push(varint());
    at = end;
    const values = types.map(value);
    while (values.length < count) values.push(null); // the column was added later
    return values;
  }
  function gather(long, here) { // a long row goes on in other pages: brings it together
    const all = new Uint8Array(long);
    all.set(bytes.subarray(at, at + here));
    for (let next = whole.getUint32(at + here), done = here; done < long; ) {
      const from = (next - 1) * size, some = Math.min(long - done, usable - 4);
      next = whole.getUint32(from);
      all.set(bytes.subarray(from + 4, from + 4 + some), done); done += some;
    }
    view = new DataView(all.buffer); at = 0;
  }
  function* rows(root, count) { // [number of the row, values]
    const seen = new Set(), ways = [root], most = usable - 35, least = Math.floor((usable - 12) * 32 / 255) - 23;
    while (ways.length) {
      const page = ways.pop(), start = (page - 1) * size, head = start + (page === 1 ? 100 : 0), kind = whole.getUint8(head), cells = whole.getUint16(head + 3);
      if (seen.has(page) || (kind !== 5 && kind !== 13)) throw new Told(DAMAGED);
      seen.add(page);
      if (kind === 5) {
        ways.push(whole.getUint32(head + 8));
        for (let i = cells - 1; i >= 0; i--) ways.push(whole.getUint32(start + whole.getUint16(head + 12 + 2 * i)));
      } else for (let i = 0; i < cells; i++) {
        view = whole; at = start + whole.getUint16(head + 8 + 2 * i);
        const long = varint(), number = varint(), some = least + (long - least) % (usable - 4);
        if (long > bytes.length) throw new Told(DAMAGED);
        if (long > most) gather(long, some <= most ? some : least);
        yield [number, record(count)];
      }
    }
  }
  const tables = new Map();
  for (const [, [type, name, , root, sql]] of [...rows(1, 5)]) if (type === "table" && root && sql) tables.set(name, function* () {
    const columns = columnsOf(sql);
    for (const [number, values] of rows(root, columns.length)) yield Object.fromEntries(columns.map((c, i) => [c.name, c.isRow ? values[i] ?? number : values[i]]));
  });
  return tables;
}

// What follows does the same as logbook.lua and source.lua of the plugin. The one thing missing is the mark "finished" or "on hold", which KOReader keeps beside the books.
const WORTH_A_MAP = 600, MOST_PAGES = 0.9;
const tidy = (text) => (text || "").replace(/[ \t]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/^[ \t-\r]+|[ \t-\r]+$/g, "");
function dayOf(seconds) { // 20261231, or 0 for a damaged time
  const d = new Date(seconds * 1000), year = d.getFullYear();
  return year > 0 && year < 10000 ? year * 10000 + d.getMonth() * 100 + 100 + d.getDate() : 0;
}

function read(bytes) {
  const tables = tablesOf(bytes), byId = new Map(), byName = new Map();
  if (tables.has("book") && tables.has("page_stat") && !tables.has("page_stat_data")) throw new Told("This file is from a very old version of KOReader. Open it once in a newer one, then it can be read here.");
  if (!tables.has("book") || !tables.has("page_stat_data")) throw new Told("This is a database, but not KOReader’s reading statistics. The right file is called statistics.sqlite3.");
  for (const row of tables.get("book")()) {
    const title = tidy(row.title), author = tidy(row.authors === "N/A" ? "" : row.authors), name = title + "\n" + author;
    if (!byName.has(name)) byName.set(name, { title, author, on: new Set(), seconds: 0, last: -Infinity, share: 0, entries: [] });
    const book = byName.get(name), entry = { book, row, last: 0 };
    book.entries.push(entry); byId.set(row.id, entry);
  }
  for (const { id_book, start_time, duration } of tables.get("page_stat_data")()) {
    const entry = byId.get(id_book), day = entry && dayOf(start_time);
    if (!day) continue;
    entry.book.on.add(day); entry.book.seconds += duration;
    entry.last = Math.max(entry.last, start_time); entry.book.last = Math.max(entry.book.last, start_time);
  }
  const kept = [...byName.values()].filter((b) => b.seconds >= WORTH_A_MAP).sort((a, b) => a.last - b.last || (a.title < b.title ? -1 : 1)), years = new Map();
  kept.forEach(({ title, author, on, last, entries }, i) => {
    const newest = entries.reduce((best, e) => (e.last > best.last ? e : best)).row, year = String(Math.floor(dayOf(last) / 10000));
    const share = Math.max(0, ...entries.filter((e) => e.row.pages > 0).map((e) => Math.min(1, e.row.total_read_pages / e.row.pages))), done = share >= MOST_PAGES;
    if (!years.has(year)) years.set(year, []);
    years.get(year).push({ title, author, pages: Math.max(1, newest.pages || 1), status: done ? "complete" : i === kept.length - 1 ? "reading" : "paused", read: done ? 1 : share, on: [...on].sort((a, b) => a - b) });
  });
  return years;
}

// Returns { years: Map(year -> books in the order of reading), undated: 0 } like booksFrom in lists.js.
export function booksFromStatistics(bytes) {
  try { return { years: read(bytes), undated: 0 }; } catch (e) { throw e instanceof Told ? e : new Error(DAMAGED); }
}
