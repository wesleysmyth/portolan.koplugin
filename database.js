// Reads a SQLite database without a database engine: whole tables are all it takes, and only those that are asked for.
// The format: https://www.sqlite.org/fileformat2.html

export class Told extends Error {} // made for reading; everything else that goes wrong means a damaged file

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

// Map(name of a table -> function that goes through its rows). It may be given the columns that are wanted, and one that is wanted as bytes, whatever its type says.
export function tablesOf(bytes) {
  const whole = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), size = whole.getUint16(16) === 1 ? 65536 : whole.getUint16(16), usable = size - bytes[20];
  if (size < 512 || size & (size - 1) || usable < 480) throw new Error("damaged");
  const letters = new TextDecoder(["utf-8", "utf-8", "utf-16le", "utf-16be"][whole.getUint32(56)] || "utf-8", { ignoreBOM: true });
  let view = whole, at = 0; // where the reading goes on
  function varint() {
    let v = 0;
    for (let i = 0; i < 8; i++) { const b = view.getUint8(at++); v = v * 128 + (b & 127); if (b < 128) return v; }
    return v * 256 + view.getUint8(at++);
  }
  function value(type, skipped, asBytes) {
    if (type === 10 || type === 11) throw new Error("damaged"); // SQLite never writes these
    const from = at, long = type > 11 ? (type - (type & 1 ? 13 : 12)) / 2 : [0, 1, 2, 3, 4, 6, 8, 8, 0, 0][type];
    at += long;
    if (skipped) return null;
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
    if (at > view.byteLength) throw new Error("damaged");
    return type & 1 && !asBytes ? letters.decode(piece) : piece;
  }
  function record(count, wanted, raw) { // the first so many values
    const from = at, end = from + varint(), types = [];
    while (at < end && types.length < count) types.push(varint());
    at = end;
    const values = types.map((type, i) => value(type, !wanted[i], i === raw));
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
  function* rows(root, count, wanted = Array(count).fill(true), raw = -1) { // [number of the row, values]
    const seen = new Set(), ways = [root], most = usable - 35, least = Math.floor((usable - 12) * 32 / 255) - 23;
    while (ways.length) {
      const page = ways.pop(), start = (page - 1) * size, head = start + (page === 1 ? 100 : 0), kind = whole.getUint8(head), cells = whole.getUint16(head + 3);
      if (seen.has(page) || (kind !== 5 && kind !== 13)) throw new Error("damaged");
      seen.add(page);
      if (kind === 5) {
        ways.push(whole.getUint32(head + 8));
        for (let i = cells - 1; i >= 0; i--) ways.push(whole.getUint32(start + whole.getUint16(head + 12 + 2 * i)));
      } else for (let i = 0; i < cells; i++) {
        view = whole; at = start + whole.getUint16(head + 8 + 2 * i);
        const long = varint(), number = varint(), some = least + (long - least) % (usable - 4);
        if (long > bytes.length) throw new Error("damaged");
        if (long > most) gather(long, some <= most ? some : least);
        yield [number, record(count, wanted, raw)];
      }
    }
  }
  const tables = new Map();
  for (const [, [type, name, , root, sql]] of [...rows(1, 5)]) if (type === "table" && root && sql) tables.set(name, function* (names, bytesOf) {
    const columns = columnsOf(sql), wanted = columns.map((c) => !names || names.includes(c.name)), count = wanted.lastIndexOf(true) + 1, raw = columns.findIndex((c) => c.name === bytesOf);
    for (const [number, values] of rows(root, count, wanted, raw)) yield Object.fromEntries(columns.slice(0, count).map((c, i) => [c.name, c.isRow ? values[i] ?? number : values[i]]).filter((_, i) => wanted[i]));
  });
  return tables;
}
