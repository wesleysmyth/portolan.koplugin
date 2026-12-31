// Looks into a zip file without loading it: a backup with all its books may be larger than the memory. The format: https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT
import { through } from "./lists.js";

const ENTRY = 0x02014b50, END = 0x06054b50, LONGEST = 65535 + 22 + 20; // bytes from the end: a comment, the end itself and what stands before it in a large file
const LARGE = 0xffffffff; // stands where a number has no room

export const isZip = (bytes) => bytes[0] === 80 && bytes[1] === 75 && bytes[2] === 3 && bytes[3] === 4; // "PK"

// Map(name -> function that unpacks it). Goes by the list at the end of the file: in front of a piece its length is often missing.
export async function filesIn(file) {
  const part = async (from, to) => { const view = new DataView(await file.slice(from, to).arrayBuffer()); return { view, short: (at) => view.getUint16(at, true), long: (at) => view.getUint32(at, true), huge: (at) => Number(view.getBigUint64(at, true)) }; };
  const tail = await part(Math.max(0, file.size - LONGEST), file.size), files = new Map();
  let end = tail.view.byteLength - 22;
  while (tail.long(end) !== END) end--; // a comment may follow. Without an end this leaves the file and throws
  let size = tail.long(end + 12), from = tail.long(end + 16);
  if (from === LARGE) { // more than 4 GB
    const at = tail.huge(end - 12), far = await part(at, at + 56);
    size = far.huge(40); from = far.huge(48);
  }
  const { view, short, long } = await part(from, from + size);
  for (let at = 0; at < size;) {
    if (long(at) !== ENTRY) throw new Error("damaged");
    const packed = short(at + 10) === 8, length = long(at + 20), next = at + 46 + short(at + 28), place = long(at + 42);
    files.set(new TextDecoder().decode(new Uint8Array(view.buffer, at + 46, next - at - 46)), async () => {
      const head = await part(place, place + 30), start = place + 30 + head.short(26) + head.short(28), piece = new Uint8Array(await file.slice(start, start + length).arrayBuffer());
      return packed ? through(piece, new DecompressionStream("deflate-raw")) : piece;
    });
    at = next + short(at + 30) + short(at + 32);
  }
  return files;
}
