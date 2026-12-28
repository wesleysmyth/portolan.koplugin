import assert from "node:assert/strict";
import test from "node:test";
import { bmpOf } from "../bmp.js";

// Opens a file the way the reader does: https://github.com/crosspoint-reader/crosspoint-reader/blob/2.1.0/lib/GfxRenderer/Bitmap.cpp
// `plain`: every colour in the table is one of the four greys of the panel. Then it draws the picture as it is, without looking for dots to scatter.
function open(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.length), long = (at) => view.getInt32(at, true), short = (at) => view.getUint16(at, true);
  assert.equal(String.fromCharCode(bytes[0], bytes[1]), "BM");
  const [size, from, head, w, high, planes, bits, packed, colours] = [long(2), long(10), long(14), long(18), long(22), short(26), short(28), long(30), long(46) || 256], h = Math.abs(high), line = Math.floor((w * bits + 31) / 32) * 4;
  assert.deepEqual({ planes, bits, packed, size, from, end: from + line * h }, { planes: 1, bits: 8, packed: 0, size: bytes.length, from: 14 + head + colours * 4, end: bytes.length });
  const table = Array.from({ length: colours }, (_, i) => { const [b, g, r] = bytes.subarray(14 + head + i * 4); return (77 * r + 150 * g + 29 * b) >> 8; });
  const rows = Array.from({ length: h }, (_, y) => [...bytes.subarray(from + (high < 0 ? y : h - 1 - y) * line).subarray(0, w)].map((i) => table[i]));
  return { w, h, rows, plain: table.every((grey) => [0, 85, 170, 255].includes(grey)) };
}
const pixels = (greys) => new Uint8ClampedArray(greys.flat().flatMap((v) => [v, v, v, 255]));
const seen = (greys, night) => open(bmpOf(pixels(greys), greys[0].length, greys.length, night)).rows;

test("the reader draws the file as it is, without scattering dots", () => {
  const { w, h, plain } = open(bmpOf(new Uint8ClampedArray(480 * 800 * 4).fill(255), 480, 800));
  assert.deepEqual([w, h, plain], [480, 800, true]);
});

test("every point keeps its place, also where a line has to be filled up to four bytes", () => {
  for (const w of [1, 2, 3, 4, 5]) {
    const greys = Array.from({ length: 3 }, (_, y) => Array.from({ length: w }, (_, x) => [0, 85, 170, 255][(x + y) % 4]));
    assert.deepEqual(seen(greys), greys);
  }
});

test("the pale lines of the compass stay, on white paper and on black", () => { // the nearest of four greys would be the paper itself
  assert.deepEqual(seen([[0, 60, 150, 228, 250, 255]]), [[0, 85, 170, 170, 255, 255]]);
  assert.deepEqual(seen([[255, 195, 105, 27, 5, 0]], true), [[255, 170, 85, 85, 0, 0]]);
});

test("a browser that adds a little noise to what the page reads makes no spots", () => {
  assert.deepEqual(seen([[254, 255, 253, 1, 0, 2]]), [[255, 255, 255, 0, 0, 0]]);
  assert.deepEqual(seen([[254, 255, 253, 1, 0, 2]], true), [[255, 255, 255, 0, 0, 0]]);
});
