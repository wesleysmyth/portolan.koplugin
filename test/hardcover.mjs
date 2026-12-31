// usage: node --test test/hardcover.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { arrive, booksFromHardcover, leave } from "../hardcover.js";
import { pack, unpack } from "../lists.js";

const HERE = "https://page.example/portolan/", ISSUER = "https://api.hardcover.app";
const by = (...names) => names.map(([name, contribution = null]) => ({ contribution, author: { name } }));
const read = (started_at, finished_at, more) => ({ started_at, finished_at, finished_at_precision: 1, paused_at: null, progress_pages: null, edition: null, ...more });
const entry = (status_id, title, contributions, pages, user_book_reads, edition = null) => ({ status_id, book: { title, pages, contributions }, edition, user_book_reads });
const LIBRARY = [
  entry(3, "The Trial", by(["Breon Mitchell", "Translator"], ["Franz Kafka"]), 255, [read("2024-05-01", "2024-05-09"), read("2026-01-02", "2026-01-20", { edition: { pages: 240 } })], { pages: 300 }),
  entry(3, "Emma", by(["Jane Austen"]), 474, [read(null, "2026-02-01"), read("2026-06-01", "2026-06-09")]),
  entry(3, "Long Ago", by(["A. Writer"]), 300, [read(null, null)]),
  entry(3, "Some Time", by(["A. Writer"]), 300, []),
  entry(5, "Ulysses", by(["James Joyce"]), 783, [read("2026-02-01", null, { progress_pages: 60 })], { pages: 800 }),
  entry(4, "Middlemarch", by(["George Eliot"]), 800, [read("2026-03-01", null, { paused_at: "2026-04-01", progress_pages: 200 })]),
  entry(2, "Moby-Dick", [], null, [read("2025-11-01", "2025-12-01"), read("2025-12-20", null)]),
];

test("each reading gets its year, a book read twice in one year only one island", () => {
  const { years, undated } = booksFromHardcover(LIBRARY, 2026);
  assert.deepEqual(years.get("2024"), [{ title: "The Trial", author: "Franz Kafka", pages: 300, status: "complete" }]);
  assert.deepEqual(years.get("2025"), [{ title: "Moby-Dick", author: "", pages: 0, status: "complete" }]);
  assert.deepEqual(years.get("2026"), [
    { title: "The Trial", author: "Franz Kafka", pages: 240, status: "complete" },
    { title: "Ulysses", author: "James Joyce", pages: 800, status: "abandoned", read: 0.075 },
    { title: "Middlemarch", author: "George Eliot", pages: 800, status: "paused", read: 0.25 },
    { title: "Emma", author: "Jane Austen", pages: 474, status: "complete" },
    { title: "Moby-Dick", author: "", pages: 0, status: "reading" }]);
  assert.deepEqual(undated, [{ title: "Long Ago", author: "A. Writer", pages: 300, status: "complete" }, { title: "Some Time", author: "A. Writer", pages: 300, status: "complete" }]);
});
test("how far somebody got travels with a link, so a friend sees the same chart", async () => {
  const books = booksFromHardcover(LIBRARY, 2026).years.get("2026");
  assert.deepEqual((await unpack(await pack("2026", books))).books, books);
});

const shelf = () => { const kept = new Map(); return { kept, getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, String(v)), removeItem: (k) => kept.delete(k) }; };
// Hardcover as its documentation describes it: https://docs.hardcover.app/api/oauth
function hardcover({ library = LIBRARY, broken = false } = {}) {
  const log = [], given = {};
  const answer = (status, body) => ({ ok: status === 200, status, json: async () => body });
  return { log, given, fetch: async (url, { method, headers, body }) => {
    log.push(new URL(url).pathname); assert.equal(method, "POST");
    if (url === ISSUER + "/oauth2/token") {
      const sent = Object.fromEntries(new URLSearchParams(body));
      if (sent.code !== "the-code" || sent.grant_type !== "authorization_code" || sent.client_id !== given.client_id || sent.redirect_uri !== given.redirect_uri || createHash("sha256").update(sent.code_verifier).digest("base64url") !== given.code_challenge)
        return answer(400, { error: "invalid_grant", error_description: "nope" });
      return answer(200, { access_token: "hc_at_1", refresh_token: "hc_rt_1", expires_in: 604800 });
    }
    if (url === ISSUER + "/v1/graphql") {
      assert.equal(headers.authorization, "Bearer hc_at_1");
      if (broken) return answer(200, { errors: [{ message: "Request timeout" }] });
      const { query, variables } = JSON.parse(body), many = +/limit: (\d+)/.exec(query)[1];
      return answer(200, { data: { me: [{ user_books: library.slice(variables.offset, variables.offset + many) }] } });
    }
    if (url === ISSUER + "/oauth2/revoke") { assert.equal(new URLSearchParams(body).get("token"), "hc_at_1"); return answer(200, {}); }
    throw new Error("unexpected " + url);
  } };
}
async function depart(server) { // what the browser does between the two visits of the page
  const store = shelf(), url = new URL(await leave("page-id", HERE, store)), asked = Object.fromEntries(url.searchParams);
  Object.assign(server.given, asked);
  return { store, url, asked, back: (more) => "?" + new URLSearchParams({ code: "the-code", state: asked.state, iss: ISSUER, ...more }) };
}

test("the page asks for reading only, and for a new secret each time", async () => {
  const { url, asked } = await depart(hardcover()), again = await depart(hardcover());
  assert.equal(url.origin + url.pathname, "https://hardcover.app/oauth2/authorize");
  assert.deepEqual({ ...asked, state: 0, code_challenge: 0 }, { response_type: "code", client_id: "page-id", redirect_uri: HERE, scope: "read:me:content read:library", code_challenge_method: "S256", state: 0, code_challenge: 0 });
  assert.ok(asked.state.length >= 32 && asked.code_challenge.length === 43 && asked.state !== again.asked.state && asked.code_challenge !== again.asked.code_challenge);
});
test("back from Hardcover: all books are read, the key is given back, nothing is kept", async () => {
  const many = Array.from({ length: 650 }, (_, i) => entry(3, "Book " + i, by(["A. Writer"]), 200, [read(null, "2026-01-01")])), server = hardcover({ library: many });
  const { store, back } = await depart(server);
  assert.equal((await arrive("page-id", back(), HERE, store, server.fetch, 2026)).years.get("2026").length, 650);
  assert.deepEqual(server.log, ["/oauth2/token", "/v1/graphql", "/v1/graphql", "/v1/graphql", "/oauth2/revoke"]);
  assert.equal(store.kept.size, 0);
});
test("the key is given back when reading goes wrong, too", async () => {
  const server = hardcover({ broken: true }), { store, back } = await depart(server);
  await assert.rejects(arrive("page-id", back(), HERE, store, server.fetch, 2026), /Hardcover/);
  assert.equal(server.log.at(-1), "/oauth2/revoke");
});
test("an answer that isn't ours goes nowhere", async () => {
  for (const wrong of [{ state: "another" }, { iss: "https://evil.example" }]) {
    const server = hardcover(), { store, back } = await depart(server);
    await assert.rejects(arrive("page-id", back(wrong), HERE, store, server.fetch, 2026), /try again/i);
    assert.deepEqual(server.log, []);
  }
  const server = hardcover();
  await assert.rejects(arrive("page-id", "?code=the-code&iss=" + ISSUER, HERE, shelf(), server.fetch, 2026), /try again/i, "a visitor who never left");
  assert.deepEqual(server.log, []);
});
test("whoever says no at Hardcover is not told off, and an ordinary visit is none of its business", async () => {
  const { store } = await depart(hardcover());
  assert.equal(await arrive("page-id", "?error=access_denied&state=x", HERE, store, null, 2026), null);
  assert.equal(await arrive("page-id", "", HERE, shelf(), null, 2026), null);
  assert.equal(await arrive("page-id", "?utm_source=mail", HERE, shelf(), null, 2026), null);
});
test("Hardcover may keep the day of giving up as the end of the reading: still a wreck", () => {
  const { years } = booksFromHardcover([entry(5, "Ulysses", by(["James Joyce"]), 783, [read("2024-01-01", "2024-03-01"), read("2026-02-01", "2026-02-20")])], 2026);
  assert.deepEqual([...years].map(([year, [book]]) => [year, book.status]), [["2024", "complete"], ["2026", "abandoned"]]);
});
test("the page says what it does with the library before anybody is sent to Hardcover: their terms (2.1 d) allow the reading only then", () => {
  const open = readFileSync(new URL("../index.html", import.meta.url), "utf8").match(/<section id="open"[^]*?<details/)[0], note = open.match(/<p class="hardcover" hidden>(.*?)<\/p>/)?.[1] ?? "";
  assert.match(open, /id="connect" class="hardcover" hidden/); // the same class shows both, so there is no button without the note
  for (const part of [/may only read/, /which books you read, when and how far/, /in the browser/, /claims no rights/]) assert.match(note, part);
});
