// usage: node --test test/kinds.mjs
// That the table answers like the plugin's, keyword for keyword, is checked by same.mjs. Here: what JavaScript could easily get wrong.
import { test } from "node:test";
import assert from "node:assert/strict";
import { KINDS, kindOf } from "../kinds.js";

test("accents, dashes and capital letters don't hide a word, also outside of ASCII", () => {
  assert.equal(kindOf("POÉSIE"), "poetry");
  assert.equal(kindOf("Science—fiction"), "space");
  assert.equal(kindOf("Zola, Émile, 1840-1902 -- Biography"), "lives");
  assert.equal(kindOf("Church, Frederick Edwin, 1826-1900"), null, "a name is no subject");
});
test("no symbol is better than a guessed one", () => {
  for (const nothing of ["", "Fiction", "to-read", undefined, null]) assert.equal(kindOf(nothing), null, String(nothing));
});
test("twenty kinds, each with a name", () => {
  assert.equal(Object.keys(KINDS).length, 20);
  assert.equal(KINDS.space, "Science fiction");
});
