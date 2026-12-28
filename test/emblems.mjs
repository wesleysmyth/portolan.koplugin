// usage: node --test test/emblems.mjs
// That the emblems look like the plugin's and lie where it puts them is checked by same.mjs. Here: what the chart relies on.
import { test } from "node:test";
import assert from "node:assert/strict";
import { draw } from "../core.js";
import { EMBLEMS } from "../emblems.js";
import { KINDS } from "../kinds.js";

test("every kind of book has an emblem, and there is none without a kind", () => {
  assert.deepEqual(Object.keys(EMBLEMS).sort(), Object.keys(KINDS).sort());
  assert.equal(EMBLEMS.toString, undefined);
});
test("an emblem says how much room it takes, also before it is drawn", () => {
  for (const [kind, emblem] of Object.entries(EMBLEMS)) {
    const reached = [], ink = { fill: (shape) => reached.push(...shape), line: (x1, y1, x2, y2) => reached.push([x1, y1], [x2, y2]), disc: (x, y, r) => reached.push([x - r, y - r], [x + r, y + r]) };
    const box = emblem(ink, 100, 100, 40), wide = Math.max(box[2] - box[0], box[3] - box[1]);
    assert.deepEqual(emblem(null, 100, 100, 40), box, kind);
    assert.ok(reached.length && reached.every(([x, y]) => x >= box[0] && y >= box[1] && x <= box[2] && y <= box[3]), kind);
    assert.ok(wide > 32 && wide < 52, `${kind} is ${wide} wide`);
  }
});
const measure = (text, px) => text.length * px / 2;
const chart = (...kinds) => draw({ year: "2026", part: 1, parts: 1, pages: 900, days: 9, books: kinds.map((kind, i) => ({ title: "Book " + i, author: "A", pages: 300, read: 1, days: 3, status: "complete", current: false, ...(kind && { kind }) })) }, 758, 1024, measure);
test("a book gets an emblem only if its kind is known, and nothing makes room for it", () => {
  const without = chart(null, null, null), some = chart(null, "love", "toString");
  assert.deepEqual(without.emblems, []);
  assert.deepEqual(some.emblems.map((e) => e.book.title), ["Book 1"]);
  assert.deepEqual(some.texts, without.texts);
});
