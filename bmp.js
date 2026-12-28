// Writes the sleep picture for pocket readers with CrossPoint. Their panel has four greys. A picture in its size that holds nothing but these four
// is drawn as it is. One with more greys gets scattered dots instead, and two thirds of the points in the palest coasts are lost: https://github.com/crosspoint-reader/crosspoint-reader/blob/2.1.0/lib/GfxRenderer/Bitmap.cpp
const HEAD = 54, TABLE = 1024;
const inFour = (grey) => (grey < 43 ? 0 : grey < 128 ? 85 : grey < 232 ? 170 : 255); // a hairline is nearly as pale as the paper, so only the palest greys become paper

// pixels: red, green, blue and alpha of each point, as a canvas gives them. night: the paper is black.
export function bmpOf(pixels, w, h, night = false) {
  const line = (w + 3) & ~3, from = HEAD + TABLE, bytes = new Uint8Array(from + line * h), view = new DataView(bytes.buffer), long = (at, v) => view.setUint32(at, v, true);
  bytes.set([66, 77]); long(2, bytes.length); long(10, from); // "BM"
  long(14, 40); long(18, w); long(22, h); bytes[26] = 1; bytes[28] = 8; long(34, line * h);
  for (let grey = 0; grey < 256; grey++) bytes.fill(night ? 255 - inFour(255 - grey) : inFour(grey), HEAD + 4 * grey, HEAD + 4 * grey + 3); // so each point can keep its own grey
  for (let y = 0, i = 0; y < h; y++) for (let x = 0, to = from + (h - 1 - y) * line; x < w; x++, i += 4) bytes[to + x] = (77 * pixels[i] + 150 * pixels[i + 1] + 29 * pixels[i + 2]) >> 8; // the lowest line comes first
  return bytes;
}
