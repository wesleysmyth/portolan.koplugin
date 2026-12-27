// Looks into a zip file: what is in it, and each piece only when it is asked for. The format: https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT
import { through } from "./lists.js";

const ENTRY = 0x02014b50, END = 0x06054b50;

export const isZip = (bytes) => bytes[0] === 80 && bytes[1] === 75 && bytes[2] === 3 && bytes[3] === 4; // "PK"

// Map(name -> function that unpacks it). Goes by the list at the end of the file: in front of a piece its length is often missing.
export function filesIn(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), short = (at) => view.getUint16(at, true), long = (at) => view.getUint32(at, true), files = new Map();
  let end = bytes.length - 22;
  while (long(end) !== END) end--; // a comment may follow. Without an end this leaves the file and throws
  for (let left = short(end + 10), at = long(end + 16); left > 0; left--) {
    if (long(at) !== ENTRY) throw new Error("damaged");
    const packed = short(at + 10) === 8, size = long(at + 20), next = at + 46 + short(at + 28), from = long(at + 42);
    files.set(new TextDecoder().decode(bytes.subarray(at + 46, next)), async () => {
      const start = from + 30 + short(from + 26) + short(from + 28), piece = bytes.subarray(start, start + size);
      return packed ? through(piece, new DecompressionStream("deflate-raw")) : piece;
    });
    at = next + short(at + 30) + short(at + 32);
  }
  return files;
}
