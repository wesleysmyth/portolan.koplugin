import { deflateRawSync } from "node:zlib";

// Writes a zip the way servers do: the lengths come after the piece, and in front there are zeros.
export function zip(files, { comment = "", method = 8 } = {}) {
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
