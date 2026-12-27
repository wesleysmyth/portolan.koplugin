// Reads the library of somebody who connects Hardcover (https://docs.hardcover.app/api/oauth). The browser asks Hardcover itself, may only read,
// and gives the key back as soon as it has the books.
const ISSUER = "https://api.hardcover.app", LEFT = "portolan-hardcover", MANY = 250;
const LIBRARY = `query Library($offset: Int!) { me { user_books(where: { status_id: { _in: [2, 3, 4, 5] } }, order_by: { id: asc }, limit: ${MANY}, offset: $offset) {
  status_id edition { pages } book { title pages contributions { contribution author { name } } }
  user_book_reads { started_at finished_at paused_at progress_pages edition { pages } } } } }`;

const letters = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
const secret = () => letters(crypto.getRandomValues(new Uint8Array(32)));

// The address to send the visitor to. `store` has to outlive the way there and back: sessionStorage.
export async function leave(id, here, store) {
  const state = secret(), verifier = secret();
  store.setItem(LEFT, JSON.stringify({ state, verifier }));
  const hash = letters(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier)));
  return "https://hardcover.app/oauth2/authorize?" + new URLSearchParams({ response_type: "code", client_id: id, redirect_uri: here, scope: "read:me:content read:library", state, code_challenge: hash, code_challenge_method: "S256" });
}

// The visitor is back: the same as booksFrom in lists.js, or null for somebody who said no or was never away.
export async function arrive(id, search, here, store, fetch, thisYear) {
  const back = new URLSearchParams(search);
  if (!back.has("code") && !back.has("error")) return null;
  const { state, verifier } = JSON.parse(store.getItem(LEFT) ?? "{}");
  store.removeItem(LEFT);
  if (back.get("error") === "access_denied") return null;
  if (!back.has("code") || !verifier || back.get("state") !== state || back.get("iss") !== ISSUER) throw new Error("Connecting Hardcover didn’t work. Please try again.");
  const ask = async (path, body, headers) => {
    const answer = await fetch(ISSUER + path, { method: "POST", headers, body }).catch(() => null), said = await answer?.json().catch(() => null);
    if (!answer?.ok || !said || said.errors) throw new Error("Hardcover didn’t hand over the list. Please try again in a few minutes, or use its CSV export.");
    return said;
  };
  const { access_token: key } = await ask("/oauth2/token", new URLSearchParams({ grant_type: "authorization_code", code: back.get("code"), redirect_uri: here, client_id: id, code_verifier: verifier }));
  try {
    const library = [];
    for (let part = null; !part || part.length === MANY; library.push(...part))
      part = (await ask("/v1/graphql", JSON.stringify({ query: LIBRARY, variables: { offset: library.length } }), { "content-type": "application/json", authorization: "Bearer " + key })).data.me[0].user_books;
    return booksFromHardcover(library, thisYear);
  } finally { fetch(ISSUER + "/oauth2/revoke", { method: "POST", body: new URLSearchParams({ token: key, token_type_hint: "access_token", client_id: id }) }).catch(() => {}); }
}

const OPEN = { 2: "reading", 4: "paused", 5: "abandoned" }; // 3 is read
export function booksFromHardcover(library, thisYear) {
  const found = [], undated = [];
  for (const { status_id, book, edition, user_book_reads: reads } of library) {
    if (!book.title) continue;
    const status = OPEN[status_id], byEnd = reads.filter((r) => r.finished_at).sort((a, b) => (a.finished_at < b.finished_at ? -1 : 1));
    const open = status && (reads.findLast((r) => !r.finished_at) ?? (status === "abandoned" && byEnd.pop()) ?? {}); // the day of giving up may be kept as the end
    const wrote = book.contributions.find((c) => /^(author)?$/i.test(c.contribution ?? "")) ?? book.contributions[0], islands = new Map(); // one a year
    const island = (status, read) => ({ title: book.title, author: wrote?.author?.name ?? "", pages: Math.min(99999, read?.edition?.pages || edition?.pages || book.pages || 0), status });
    const put = (date, status, read) => {
      const about = island(status, read), { pages } = about, share = status !== "complete" && pages && read.progress_pages ? Math.min(1, Math.round((read.progress_pages / pages) * 1000) / 1000) : null;
      islands.set(date.slice(0, 4), { date, ...about, ...(share !== null && { read: share }) });
    };
    const since = status === "reading" ? thisYear + "-12-32" : open && (open.finished_at || open.paused_at || open.started_at); // what is being read now comes last
    if (since) put(since, status, open);
    for (const r of byEnd) put(r.finished_at, "complete", r);
    if (!status && !byEnd.length) undated.push(island("complete", reads.at(-1)));
    found.push(...islands.values());
  }
  found.sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
  const years = new Map();
  for (const { date, ...book } of found) { const year = date.slice(0, 4); if (!years.has(year)) years.set(year, []); years.get(year).push(book); }
  return { years, undated };
}
