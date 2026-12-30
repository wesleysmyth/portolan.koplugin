// Is a chart drawn here the same as one drawn by the plugin? usage: node same.mjs FOLDER (written by dump.lua)
import { readFileSync } from "node:fs";
import { draw, fit, isleOf, markOf } from "../core.js";
import { kindOf } from "../kinds.js";
const folder = process.argv[2], { charts, islands, titles, keywords } = JSON.parse(readFileSync(folder + "/index.json", "utf8"));
const measure = (text, px) => { let n = 0; for (const c of text) n += Buffer.byteLength(c) > 2 ? 1 : 0.5; return n * px; };
let bad = 0, tentsOfWeeks = 0;
const drawn = new Set(); // the kinds whose emblem is on some chart
const { abs } = Math, check = (ok, what) => { if (!ok) bad++; console.log((ok ? "same  " : "OTHER ") + what); };
for (const c of charts) {
  if (!/^[\w-]+$/.test(c.name)) throw new Error("strange name");
  const start = performance.now(), map = draw({ ...c.sheet, together: c.sheet.authors_together, flagWhenDone: c.sheet.flag_when_done, route: c.sheet.route?.map((i) => c.sheet.books[i]) }, c.w, c.h, measure), ms = performance.now() - start, want = readFileSync(`${folder}/${c.name}.grey`);
  let points = 0, worst = 0;
  for (let i = 0; i < want.length; i++) if (want[i] !== map.px[i]) { points++; worst = Math.max(worst, Math.abs(want[i] - map.px[i])); }
  const texts = JSON.stringify(c.texts.map((t) => [t.text, t.x, t.y, t.px, t.style])) === JSON.stringify(map.texts.map((t) => [t.text, t.x, t.y, t.px, t.style]));
  let dots = c.dots.length ? `; ${c.dots.flat().length} dots at sea` : "";
  const leg = c.dots.findIndex((l, i) => l.length !== map.route[i].length || l.some(([x, y], k) => abs(x - map.route[i][k][0]) + abs(y - map.route[i][k][1]) > 1e-6));
  if (leg >= 0) { const k = c.dots[leg].findIndex(([x, y], k) => !map.route[leg][k] || abs(x - map.route[leg][k][0]) + abs(y - map.route[leg][k][1]) > 1e-6); dots += `, leg ${leg + 1} is another from dot ${k + 1} on: ${c.dots[leg][k]} here ${map.route[leg][k]}`; }
  const numbers = (e, book) => [book, e.x, e.y, e.size, ...e.box], theirs = c.emblems.map((e) => numbers(e, e.book)), mine = map.emblems.map((e) => numbers(e, c.sheet.books.indexOf(e.book)));
  const emblems = theirs.length === mine.length && theirs.every((e, i) => e.every((v, k) => abs(v - mine[i][k]) < 1e-6));
  for (const e of map.emblems) drawn.add(e.book.kind);
  if (c.sheet.books.some((b) => b.kind)) dots += `; emblems ${emblems ? `same, ${mine.length} for ${c.sheet.books.length} books` : `DIFFER: ${theirs.length} there, ${mine.length} here`}`;
  const tents = c.weeks.length === map.weeks.length && c.weeks.every((t, i) => abs(t.x - map.weeks[i].x) + abs(t.y - map.weeks[i].y) + abs(t.size - map.weeks[i].size) < 1e-6);
  dots += `; ${tents ? "same" : "OTHER"} tents of weeks, ${c.weeks.length}`; tentsOfWeeks += c.weeks.length;
  check(want.length === map.px.length && points === 0 && texts && emblems && tents, `${c.name}: ${points} of ${want.length} points differ, by ${worst} at most; texts ${texts ? "same" : "DIFFER"}${dots}; ${ms.toFixed(0)} ms`);
}
check(tentsOfWeeks > 100, `${tentsOfWeeks} tents of weeks on all charts`);
check(drawn.size === 20, `${drawn.size} of 20 kinds have their emblem on some chart`);
const coast = islands.filter(([t, a, mark]) => markOf(isleOf(t, a), false) !== mark), way = islands.filter(([t, a, , mark]) => markOf(isleOf(t, a)) !== mark);
check(coast.length === 0, `${islands.length - coast.length} of ${islands.length} coasts` + (coast.length ? ", first: " + JSON.stringify(coast[0]) : ""));
check(way.length <= islands.length / 100, `${islands.length - way.length} of ${islands.length} ways across (a few may differ: sin and cos end in another digit)`);
const wrong = titles.filter(([t, a, room, lines]) => JSON.stringify(fit(t, a, (x) => measure(x, 16), room)) !== JSON.stringify(lines));
check(wrong.length === 0, `${titles.length - wrong.length} of ${titles.length} titles` + (wrong.length ? ", first: " + JSON.stringify([wrong[0], fit(wrong[0][0], wrong[0][1], (x) => measure(x, 16), wrong[0][2])]) : ""));
const other = keywords.filter((k) => kindOf(k.keywords) !== (k.kind ?? null));
check(keywords.length > 300 && other.length === 0, `${keywords.length - other.length} of ${keywords.length} kinds from keywords` + (other.length ? ", first: " + JSON.stringify([other[0], kindOf(other[0].keywords)]) : ""));
process.exit(bad ? 1 : 0);
