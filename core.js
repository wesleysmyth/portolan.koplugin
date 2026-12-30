// Portolan's drawing, the same as in the KOReader plugin: a book gets the same island here and on an e-reader.
// A port of portolan/{dice,contour,ink,isle,layout,title,stamps,chart}.lua, and emblems.js of emblems.lua. test/same.mjs compares the two, point for point.
// The order of the dice must never change, or somebody's islands change with it.
// Only sin and cos differ in the last digit from one machine to the next. For one book in some hundreds that moves the way across a little.
import { EMBLEMS } from "./emblems.js";

const { floor, ceil, max, min, sqrt, abs, sin, cos, PI: pi } = Math;
const pow = Math.pow;
const mod = (a, b) => a - floor(a / b) * b; // Lua's %, which never goes below zero for a positive b

// ---- dice ----
const utf8 = new TextEncoder();
export function hash(text) {
  let h = 5381;
  for (const byte of utf8.encode(text)) h = ((h << 5) + h) ^ byte;
  return h | 0;
}
export function dice(seed) {
  let s = seed !== 0 ? seed | 0 : 1;
  const roll = () => {
    s ^= s << 13; s ^= s >>> 17; s ^= s << 5;
    return (s >>> 0) / 4294967296;
  };
  for (let i = 0; i < 8; i++) roll();
  return roll;
}
function noise(roll) {
  const grid = new Float64Array(1024);
  for (let i = 0; i < 1024; i++) grid[i] = roll();
  return (x, y) => {
    const ix = floor(x), iy = floor(y);
    let fx = x - ix, fy = y - iy;
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
    const left = ix & 31, right = (ix + 1) & 31, up = (iy & 31) * 32, down = ((iy + 1) & 31) * 32;
    const a = grid[up + left], b = grid[up + right], c = grid[down + left], d = grid[down + right];
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
  };
}

// ---- contour ----
const JOINS = [null,
  [[1, 4]], [[2, 1]], [[2, 4]], [[3, 2]], [[1, 4], [3, 2]], [[3, 1]], [[3, 4]],
  [[4, 3]], [[1, 3]], [[2, 1], [4, 3]], [[2, 3]], [[4, 2]], [[1, 2]], [[4, 1]]];
function cross(side, x, y, i, wide, tl, tr, bl, br) {
  if (side === 1) return [x + tl / (tl - tr), y, i * 2];
  if (side === 2) return [x + 1, y + tr / (tr - br), (i + 1) * 2 + 1];
  if (side === 3) return [x + bl / (bl - br), y + 1, (i + wide) * 2];
  return [x, y + tl / (tl - bl), i * 2 + 1];
}
function cell(grid, wide, x, y, visit) {
  const i = y * wide + x, tl = grid[i], tr = grid[i + 1], bl = grid[i + wide], br = grid[i + wide + 1];
  const kind = (tl > 0 ? 1 : 0) + (tr > 0 ? 2 : 0) + (br > 0 ? 4 : 0) + (bl > 0 ? 8 : 0);
  if (kind === 0 || kind === 15) return;
  for (const [from, to] of JOINS[kind]) {
    const [ax, ay, a] = cross(from, x, y, i, wide, tl, tr, bl, br), [bx, by, b] = cross(to, x, y, i, wide, tl, tr, bl, br);
    visit(ax, ay, bx, by, a, b);
  }
}
function findLoops(grid, wide, high) {
  const after = new Map(), point = new Map(), order = [];
  const visit = (ax, ay, _bx, _by, a, b) => { after.set(a, b); point.set(a, [ax, ay]); order.push(a); };
  for (let y = 0; y <= high - 2; y++) for (let x = 0; x <= wide - 2; x++) cell(grid, wide, x, y, visit);
  const loops = [];
  for (const start of order) if (after.has(start)) {
    const loop = [];
    let at = start;
    while (after.has(at)) { loop.push(point.get(at)); const next = after.get(at); after.delete(at); at = next; }
    loops.push(loop);
  }
  return loops;
}
function areaOf(loop) {
  let sum = 0;
  for (let i = 0; i < loop.length; i++) { const p = loop[i], q = loop[(i + 1) % loop.length]; sum = sum + p[0] * q[1] - q[0] * p[1]; }
  return sum / 2;
}
const up = (a, b) => a - b;
function rowsOf(loops, y1, y2, span) {
  const rows = [];
  for (let y = y1; y <= y2; y++) rows.push([]);
  for (const loop of loops) {
    let p = loop[loop.length - 1];
    for (const q of loop) {
      let from = p, to = q;
      if (from[1] > to[1]) { from = q; to = p; }
      for (let y = max(y1, ceil(from[1])), end = min(y2, ceil(to[1]) - 1); y <= end; y++)
        rows[y - y1].push(from[0] + (y - from[1]) / (to[1] - from[1]) * (to[0] - from[0]));
      p = q;
    }
  }
  for (let y = y1; y <= y2; y++) {
    const xs = rows[y - y1].sort(up);
    for (let i = 0; i + 1 < xs.length; i += 2) { const a = ceil(xs[i]), b = floor(xs[i + 1]); if (a <= b) span(y, a, b); }
  }
}
function inside(loop, x, y) {
  let odd = false, p = loop[loop.length - 1];
  for (const q of loop) {
    if ((p[1] <= y) !== (q[1] <= y) && x < p[0] + (y - p[1]) / (q[1] - p[1]) * (q[0] - p[0])) odd = !odd;
    p = q;
  }
  return odd;
}

// ---- ink ----
class Ink {
  constructor(w, h) { this.w = w; this.h = h; this.px = new Uint8Array(w * h).fill(255); }
  dot(x, y, strength, tone) {
    if (strength <= 0 || x < 0 || y < 0 || x >= this.w || y >= this.h) return;
    if (strength > 1) strength = 1;
    const i = y * this.w + x, was = this.px[i];
    this.px[i] = was + (tone - was) * strength + 0.5;
  }
  line(x1, y1, x2, y2, thick, tone = 0, strength = 1) {
    let r = thick / 2;
    const dx = x2 - x1, dy = y2 - y1, len2 = dx * dx + dy * dy;
    if (r < 0.5) { strength = strength * r * 2; r = 0.5; }
    for (let y = max(0, floor(min(y1, y2) - r)), ye = min(this.h - 1, ceil(max(y1, y2) + r)); y <= ye; y++)
      for (let x = max(0, floor(min(x1, x2) - r)), xe = min(this.w - 1, ceil(max(x1, x2) + r)); x <= xe; x++) {
        let t = len2 > 0 ? ((x - x1) * dx + (y - y1) * dy) / len2 : 0;
        t = t < 0 ? 0 : t > 1 ? 1 : t;
        const ex = x - x1 - t * dx, ey = y - y1 - t * dy, d2 = ex * ex + ey * ey;
        if (d2 < (r + 0.5) * (r + 0.5)) this.dot(x, y, min(1, r + 0.5 - sqrt(d2)) * strength, tone);
      }
  }
  path(shape, thick, tone, strength) {
    for (let i = 1; i < shape.length; i++) this.line(shape[i - 1][0], shape[i - 1][1], shape[i][0], shape[i][1], thick, tone, strength);
  }
  disc(cx, cy, r, tone) {
    for (let y = floor(cy - r), ye = ceil(cy + r); y <= ye; y++) for (let x = floor(cx - r), xe = ceil(cx + r); x <= xe; x++) {
      const dx = x - cx, dy = y - cy;
      this.dot(x, y, r + 0.5 - sqrt(dx * dx + dy * dy), tone);
    }
  }
  bar(x1, y1, x2, y2) {
    x1 = max(0, floor(x1 + 0.5)); y1 = max(0, floor(y1 + 0.5)); x2 = min(this.w - 1, floor(x2 + 0.5)); y2 = min(this.h - 1, floor(y2 + 0.5));
    for (let y = y1; y <= y2; y++) if (x2 >= x1) this.px.fill(0, y * this.w + x1, y * this.w + x2 + 1);
  }
  fill(shape, tone) {
    let x1 = Infinity, y1 = Infinity, x2 = -Infinity, y2 = -Infinity;
    for (const p of shape) { x1 = min(x1, p[0]); y1 = min(y1, p[1]); x2 = max(x2, p[0]); y2 = max(y2, p[1]); }
    x1 = max(0, floor(x1)); x2 = min(this.w - 1, ceil(x2));
    if (x1 > x2) return;
    const cover = new Float32Array(x2 - x1 + 1);
    for (let y = max(0, floor(y1)), ye = min(this.h - 1, ceil(y2)); y <= ye; y++) {
      cover.fill(0);
      for (let layer = 1; layer <= 4; layer++) {
        const level = y - 0.5 + (layer - 0.5) / 4, xs = [];
        let p = shape[shape.length - 1];
        for (const q of shape) {
          if ((p[1] <= level) !== (q[1] <= level)) xs.push(p[0] + (level - p[1]) / (q[1] - p[1]) * (q[0] - p[0]));
          p = q;
        }
        xs.sort(up);
        for (let i = 0; i + 1 < xs.length; i += 2) {
          const a = xs[i], b = xs[i + 1];
          for (let x = max(x1, floor(a)), xe = min(x2, ceil(b)); x <= xe; x++) {
            const part = min(b, x + 0.5) - max(a, x - 0.5);
            if (part > 0) cover[x - x1] = cover[x - x1] + part / 4;
          }
        }
      }
      for (let x = x1; x <= x2; x++) this.dot(x, y, cover[x - x1], tone);
    }
  }
  outline(shape, thick, body = 255) {
    this.fill(shape, body);
    this.path(shape, thick);
    const p = shape[shape.length - 1], q = shape[0];
    this.line(p[0], p[1], q[0], q[1], thick);
  }
}

// ---- isle ----
const SIDE = 76, REACH = 1.55, CRUMB = 0.012, WIDEST = 2.1, TALLEST = 1.9, SHORTEST_WAY = 0.75;
function terrain(roll) {
  const rough = noise(roll);
  const turn = (roll() - 0.5) * 1.5, long = 1.02 + roll() * 0.26, wild = 1.9 + roll() * 1.1;
  const c = cos(turn), s = sin(turn), step = 2 * REACH / (SIDE - 1), grid = new Float64Array(SIDE * SIDE).fill(-1);
  for (let iy = 1; iy <= SIDE - 2; iy++) for (let ix = 1; ix <= SIDE - 2; ix++) {
    const x = ix * step - REACH, y = iy * step - REACH, u = (x * c + y * s) / long, v = (y * c - x * s) * long, d2 = u * u + v * v;
    if (d2 < 2.4) {
      const a = x * 2.1 + 16, b = y * 2.1 + 16;
      const r = rough(a, b) * 0.53 + rough(a * 2.1 + 7, b * 2.1) * 0.28 + rough(a * 4.3, b * 4.3 + 5) * 0.14 + rough(a * 8.7 + 3, b * 8.7) * 0.05;
      const steep = max(0, d2 - 0.8);
      grid[iy * SIDE + ix] = 0.62 - d2 * 0.95 - steep * steep * 1.6 + (r - 0.5) * wild;
    }
  }
  return grid;
}
function pieces(loops) {
  const land = [], water = [];
  for (const loop of loops) { const area = areaOf(loop); (area > 0 ? land : water).push({ loop, area: abs(area) }); }
  const larger = (a, b) => b.area - a.area;
  land.sort(larger); water.sort(larger);
  const coast = land[0];
  if (!coast) return null;
  const kept = { coast: coast.loop, islets: [], lakes: [], area: coast.area };
  for (let i = 1; i < min(3, land.length); i++) if (land[i].area > CRUMB * coast.area) { kept.islets.push(land[i].loop); kept.area = kept.area + land[i].area; }
  for (const lake of water) if (lake.area > CRUMB * coast.area && inside(coast.loop, lake.loop[0][0], lake.loop[0][1])) {
    kept.lakes[0] = lake.loop; kept.area = kept.area - lake.area; break;
  }
  return kept;
}
const loopsOf = (shape) => [shape.coast, ...shape.islets, ...shape.lakes];
function rescale(shape) {
  const by = 1 / sqrt(shape.area), middle = (SIDE - 1) / 2, box = [Infinity, Infinity, -Infinity, -Infinity];
  for (const loop of loopsOf(shape)) for (const p of loop) {
    p[0] = (p[0] - middle) * by; p[1] = (p[1] - middle) * by;
    box[0] = min(box[0], p[0]); box[1] = min(box[1], p[1]); box[2] = max(box[2], p[0]); box[3] = max(box[3], p[1]);
  }
  shape.box = box;
}
function findWay(shape, roll) {
  const solid = shape.lakes[0] ? [shape.coast, shape.lakes[0]] : [shape.coast], FINE = 40, [x0, y0, x1, y1] = shape.box;
  const step = max(x1 - x0, y1 - y0) / FINE, dry = new Uint8Array((FINE + 1) * (FINE + 1));
  rowsOf(solid.map((loop) => loop.map((p) => [(p[0] - x0) / step, (p[1] - y0) / step])), 0, FINE,
    (y, a, b) => { for (let x = max(0, a); x <= min(FINE, b); x++) dry[y * (FINE + 1) + x] = 1; });
  const onLand = (x, y) => {
    const ix = floor((x - x0) / step + 0.5), iy = floor((y - y0) / step + 0.5);
    return ix >= 0 && iy >= 0 && ix <= FINE && iy <= FINE && dry[iy * (FINE + 1) + ix] === 1;
  };
  const trulyOnLand = (x, y) => solid.every((loop, i) => inside(loop, x, y) === (i === 0));
  const flip = roll() < 0.5 ? 1 : -1;
  const bend = 0.05 + roll() * 0.07, phase = roll() * 2 * pi;
  const straight = [];
  for (let iy = 4; iy <= FINE - 4; iy += 4) for (let ix = 4; ix <= FINE - 4; ix += 4) {
    const hx = x0 + ix * step, hy = y0 + iy * step;
    if (onLand(hx, hy)) for (let turn = 0; turn <= 11; turn++) {
      const ax = cos(turn * pi / 12) * flip, ay = sin(turn * pi / 12) * flip;
      let back = 0, forth = 0;
      while (onLand(hx - ax * (back + step), hy - ay * (back + step))) back = back + step;
      while (onLand(hx + ax * (forth + step), hy + ay * (forth + step))) forth = forth + step;
      straight.push({ hx, hy, ax, ay, back, forth, order: straight.length });
    }
  }
  straight.sort((a, b) => {
    const la = a.back + a.forth, lb = b.back + b.forth;
    return abs(la - lb) > 1e-9 ? lb - la : a.order - b.order;
  });
  for (const curve of [bend, 0]) for (const w of straight.slice(0, 60)) {
    const shore = (dir, reach) => {
      let near = 0, far = reach + step;
      if (trulyOnLand(w.hx + w.ax * far * dir, w.hy + w.ay * far * dir)) return null;
      for (let i = 0; i < 12; i++) {
        const mid = (near + far) / 2;
        if (trulyOnLand(w.hx + w.ax * mid * dir, w.hy + w.ay * mid * dir)) near = mid; else far = mid;
      }
      return near;
    };
    const back = shore(-1, w.back), forth = shore(1, w.forth);
    if (back === null || forth === null) continue;
    const from = -back, to = forth - (back + forth) * 0.13;
    const at = (t) => {
      const d = from + (to - from) * t, off = curve * sin(t * 2.2 * pi + phase) * min(1, 6 * t, 6 * (1 - t));
      return [w.hx + w.ax * d - w.ay * off, w.hy + w.ay * d + w.ax * off];
    };
    let good = to - from >= SHORTEST_WAY;
    for (let i = 1; good && i <= 60; i++) {
      const [x, y] = at(i / 60), beside = min(0.03, i * 0.002);
      good = trulyOnLand(x, y) && trulyOnLand(x - w.ay * beside, y + w.ax * beside) && trulyOnLand(x + w.ay * beside, y - w.ax * beside);
    }
    if (good) {
      shape.at = at; shape.heading = [w.ax, w.ay];
      shape.along = (x, y) => ((x - w.hx) * w.ax + (y - w.hy) * w.ay - from) / (to - from);
      return true;
    }
  }
  return false;
}
const known = new Map();
export function isleOf(title, author = "") {
  const name = title + "|" + author;
  if (known.has(name)) return known.get(name);
  const roll = dice(hash(name));
  let shape, box;
  do {
    shape = pieces(findLoops(terrain(roll), SIDE, SIDE));
    if (shape) rescale(shape);
    box = shape && shape.box;
  } while (!(box && box[2] - box[0] < WIDEST && box[3] - box[1] < TALLEST && findWay(shape, roll)));
  shape.land = mod(hash(author !== "" ? author : title), 7);
  shape.seed = hash(name);
  known.set(name, shape);
  return shape;
}
export function markOf(shape, way = true) {
  const text = [String(shape.land)], add = ([x, y]) => text.push(x.toFixed(2) + " " + y.toFixed(2));
  shape.coast.forEach(add);
  for (let k = 0; way && k <= 10; k++) add(shape.at(k / 10));
  return (hash(text.join(" ")) >>> 0).toString(16).padStart(8, "0");
}

// ---- layout (arrays count from 1, as in Lua) ----
function setOut(n, w, area, fixed, rows) {
  const wide = area[2] - area[0], tall = area[3] - area[1];
  let taken = 0, sum = 0;
  for (const f of fixed) taken = taken + f[2] - f[0];
  for (let i = 1; i <= n; i++) sum = sum + w[i];
  const share = (taken + sum) / rows, x = new Float64Array(n + 1), y = new Float64Array(n + 1);
  let i = 1, gone = 0;
  for (let row = 1; row <= rows; row++) {
    const first = i;
    let width = row === 1 ? taken : 0;
    while (i <= n && n - i >= rows - row && (row === rows || i === first || gone + width + w[i] / 2 <= share * row)) { width = width + w[i]; i++; }
    gone = gone + width;
    let at = row === 1 ? taken : 0;
    for (let k = first; k <= i - 1; k++) {
      let along = (at + w[k] / 2) / width;
      if (row % 2 === 0) along = 1 - along;
      x[k] = area[0] + along * wide; y[k] = area[1] + (row - 0.5) / rows * tall;
      at = at + w[k];
    }
  }
  return [x, y];
}
function settle(n, w, h, area, fixed, rows) {
  const [left, top, right, bottom] = area, [x, y] = setOut(n, w, area, fixed, rows);
  const hold = (i) => {
    x[i] = max(left + w[i] / 2, min(right - w[i] / 2, x[i]));
    y[i] = max(top + h[i] / 2, min(bottom - h[i] / 2, y[i]));
  };
  for (let i = 1; i <= n; i++) { if (w[i] > right - left || h[i] > bottom - top) return null; hold(i); }
  let before = Infinity;
  for (let round = 1; round <= 400; round++) {
    let overlap = 0;
    for (let i = 1; i <= n; i++) {
      for (const f of fixed) {
        const dx = x[i] - (f[0] + f[2]) / 2, dy = y[i] - (f[1] + f[3]) / 2;
        const ox = (w[i] + f[2] - f[0]) / 2 - abs(dx), oy = (h[i] + f[3] - f[1]) / 2 - abs(dy);
        if (ox > 0 && oy > 0) {
          overlap = overlap + min(ox, oy);
          if (ox < oy) x[i] = x[i] + (dx < 0 ? -ox : ox); else y[i] = y[i] + (dy < 0 ? -oy : oy);
          hold(i);
        }
      }
      for (let j = i + 1; j <= n; j++) {
        const dx = x[j] - x[i], dy = y[j] - y[i], ox = (w[i] + w[j]) / 2 - abs(dx), oy = (h[i] + h[j]) / 2 - abs(dy);
        if (ox > 0 && oy > 0) {
          overlap = overlap + min(ox, oy);
          if (ox < oy) { const by = (dx < 0 ? -ox : ox) * 0.51; x[i] = x[i] - by; x[j] = x[j] + by; }
          else { const by = (dy < 0 ? -oy : oy) * 0.51; y[i] = y[i] - by; y[j] = y[j] + by; }
          hold(i); hold(j);
        }
      }
    }
    if (overlap < 0.005) return [x, y];
    if (round % 40 === 0) { if (overlap > before * 0.6) return null; before = overlap; }
  }
  return null;
}
function pack(items, area, fixed) {
  const n = items.length, wide = area[2] - area[0], tall = area[3] - area[1], w = new Float64Array(n + 1), h = new Float64Array(n + 1);
  let room = wide * tall;
  for (const f of fixed) room = room - (f[2] - f[0]) * (f[3] - f[1]);
  const fill = 0.82 - 0.36 / sqrt(n);
  for (let scale = sqrt(room); scale > 4; scale = scale * 0.96) {
    let used = 0, sumW = 0, sumH = 0;
    for (let i = 1; i <= n; i++) { [w[i], h[i]] = items[i - 1].box(scale); used = used + w[i] * h[i]; sumW = sumW + w[i]; sumH = sumH + h[i]; }
    if (used < room * fill) {
      const ideal = sqrt(n * tall / wide * sumW / sumH);
      for (const off of [0.5, 0, 1]) {
        const found = settle(n, w, h, area, fixed, max(1, min(n, floor(ideal + off))));
        if (found) return { scale, places: items.map((_, k) => [found[0][k + 1] - w[k + 1] / 2, found[1][k + 1] - h[k + 1] / 2]) };
      }
    }
  }
  return null;
}

// ---- title ----
const S = "[ \\t\\n\\v\\f\\r]", re = (source, flags) => new RegExp(source.replaceAll("~", S), flags);
const trim = (text) => text.replace(re("~+", "g"), " ").replace(/^[ \t\n\v\f\r\-:,;]+/, "").replace(/[ \t\n\v\f\r\-:,;]+$/, "");
const plain = (text) => trim(text.replace(/[A-Z]/g, (c) => c.toLowerCase()).replace(/[!-/:-@[-`{-~ \t\n\v\f\r]+/g, " "));
const HEAD = re("^([^]*?)~+-~+([^]+)$"), LAST = re("^([^]+)~+-~+([^]*?)$");
function withoutAuthor(title, author) {
  if (!author || plain(author) === "") return title;
  let m = HEAD.exec(title);
  if (m && plain(m[1]) === plain(author)) return m[2];
  m = LAST.exec(title);
  if (m && plain(m[2]) === plain(author)) return m[1];
  return title;
}
function withoutBrackets(text, open, close) { // Lua's %b
  let out = "";
  for (let i = 0; i < text.length; i++) {
    if (text[i] === open) {
      let depth = 0, end = -1;
      for (let k = i; k < text.length; k++) { if (text[k] === close) { if (--depth === 0) { end = k; break; } } else if (text[k] === open) depth++; }
      if (end >= 0) { out += " "; i = end; continue; }
    }
    out += text[i];
  }
  return out;
}
export function tidy(title, author) {
  let text = trim((title || "").replace(/[–—]/g, "-").replaceAll("_", " "));
  text = trim(withoutAuthor(text, author && author.replaceAll("_", " ")));
  const bare = trim(withoutBrackets(withoutBrackets(withoutBrackets(text, "(", ")"), "[", "]"), "{", "}"));
  if (bare !== "") text = trim(withoutAuthor(bare, author));
  return text !== "" ? text : "Untitled";
}
function cuts(text) {
  const list = [];
  if (text.includes(" ")) { for (let at = text.indexOf(" "); at >= 0; at = text.indexOf(" ", at + 1)) list.push([text.slice(0, at), text.slice(at + 1)]); }
  else { const marks = Array.from(text); for (let i = 1; i < marks.length; i++) list.push([marks.slice(0, i).join(""), marks.slice(i).join("")]); }
  return list;
}
function wrap(text, measure, room) {
  if (measure(text) <= room) return [text];
  let best = null, width = 0;
  for (const pair of cuts(text)) { const wide = max(measure(pair[0]), measure(pair[1])); if (wide <= room && (!best || wide < width)) { best = pair; width = wide; } }
  return best;
}
const WORDS = re("^([^]*[^ \\t\\n\\v\\f\\r])~+[^ \\t\\n\\v\\f\\r]+$");
function dots(text, measure, room) {
  while (text !== "" && measure(text + "…") > room) { const m = WORDS.exec(text); text = trim(m ? m[1] : Array.from(text).slice(0, -1).join("")); }
  return text + "…";
}
function cutShort(text, measure, room) {
  let found = null;
  for (const pair of cuts(text)) if (measure(pair[0]) <= room) found = pair;
  return found ? [found[0], dots(found[1], measure, room)] : [dots(text, measure, room)];
}
const MAIN = re("^([^]*?)[:;]~");
export function fit(title, author, measure, room) {
  let text = tidy(title, author);
  const lines = wrap(text, measure, room);
  if (lines) return lines;
  const m = MAIN.exec(text), main = trim(m ? m[1] : "");
  if (main !== "") text = main;
  return wrap(text, measure, room) || cutShort(text, measure, room);
}

// ---- stamps ----
const shaped = (x, y, size, ...flat) => { const points = []; for (let i = 0; i < flat.length; i += 2) points.push([x + flat[i] * size, y + flat[i + 1] * size]); return points; };
function limb(ink, line, from, to, pen) {
  const one = [], other = [], last = line.length - 1;
  line.forEach((p, i) => {
    const a = line[max(0, i - 1)], b = line[min(last, i + 1)], dx = b[0] - a[0], dy = b[1] - a[1], d = sqrt(dx * dx + dy * dy), half = (from + (to - from) * i / last) / 2;
    one.push([p[0] - dy / d * half, p[1] + dx / d * half]); other.push([p[0] + dy / d * half, p[1] - dx / d * half]);
  });
  ink.fill([...one, ...other.slice().reverse()], 255);
  ink.path(one, pen); ink.path(other, pen);
  ink.line(one[last][0], one[last][1], other[last][0], other[last][1], pen);
}
function waves(ink, x, y, wide, u) {
  const n = max(2, floor(wide / (9 * u))), step = wide * 2 / n;
  for (let k = 0; k < n; k++) { const a = x - wide + k * step; ink.path([[a, y], [a + step * 0.28, y - 2.2 * u], [a + step * 0.56, y]], 0.9 * u, 40); }
}
const LANDSCAPES = [["peak", "pine"], ["hill", "tree"], ["peak", "tuft"], ["dune", "palm"], ["hill", "pine"], ["house", "tree"], ["peak", "hill"]];
const CREATURES = ["serpent", "whale", "kraken"];
const TALL = 1.45; // a tent, in halves of its width
export const WEEK = 90; // the body of a large tent. A small one is white: on paper this small, nobody tells them apart by their size
// Visits every point of the tents that lies on a paper of w by h.
export function inTents(tents, w, h, visit) {
  for (const { x, y, size } of tents) {
    const top = y - size * TALL;
    for (let py = max(0, ceil(top)); py <= min(h - 1, floor(y)); py++) {
      const half = (py - top) / TALL;
      for (let px = max(0, ceil(x - half)); px <= min(w - 1, floor(x + half)); px++) visit(py * w + px);
    }
  }
}
const Stamps = {
  peak(ink, x, y, size, u, roll) {
    const h = size * (0.95 + roll() * 0.35), wl = size * (0.55 + roll() * 0.2), wr = size * (0.6 + roll() * 0.25), px = x + (roll() - 0.5) * size * 0.2;
    const left = [[x - wl, y]], right = [[px, y - h]];
    for (let k = 1; k <= 3; k++) {
      left.push([x - wl + (px - x + wl) * k / 4 + (roll() - 0.5) * size * 0.09, y - h * k / 4]);
      right.push([px + (x + wr - px) * k / 4 + (roll() - 0.5) * size * 0.09, y - h * (1 - k / 4)]);
    }
    left.push([px, y - h]); right.push([x + wr, y]);
    ink.fill([...left, ...right], 255);
    ink.path(left, 1.1 * u); ink.path(right, 1.7 * u);
    for (let k = 1; k <= 6; k++) {
      const t = k / 7, sx = px + (x + wr - px) * t * 0.96, sy = y - h * (1 - t), l = size * (0.14 + 0.18 * t);
      ink.line(sx, sy, sx - l * 0.55, sy + l, 0.8 * u, 30);
    }
  },
  hill(ink, x, y, size, u, roll) {
    const arc = [], tall = 0.40 + roll() * 0.12;
    for (let k = 0; k <= 10; k++) { const a = pi * k / 10; arc.push([x - cos(a) * size * 0.62, y - sin(a) * size * tall]); }
    ink.fill(arc, 255); ink.path(arc, 1.2 * u);
    for (let k = 1; k <= 3; k++) {
      const a = pi * (0.62 + k * 0.09), sx = x - cos(a) * size * 0.56, sy = y - sin(a) * size * tall * 0.92;
      ink.line(sx, sy, sx - size * 0.05, sy + size * 0.16, 0.8 * u, 40);
    }
  },
  pine(ink, x, y, size, u, roll) {
    const s = size * (0.75 + roll() * 0.25);
    ink.line(x, y - s * 0.2, x, y, 1.1 * u);
    for (let k = 0; k <= 1; k++) {
      const foot = y - s * (0.16 + k * 0.32), half = s * (0.27 - k * 0.07);
      ink.outline([[x - half, foot], [x, foot - s * 0.5], [x + half, foot]], 0.9 * u);
      ink.line(x + half * 0.25, foot - s * 0.28, x + half * 0.55, foot - s * 0.04, 0.9 * u, 30);
    }
  },
  tree(ink, x, y, size, u, roll) {
    const r = size * (0.24 + roll() * 0.06);
    ink.line(x, y - r * 0.9, x, y, 1.2 * u);
    ink.disc(x, y - r * 1.7, r + 0.5 * u, 0); ink.disc(x, y - r * 1.7, r - 0.55 * u, 255);
    ink.line(x + r * 0.35, y - r * 2.2, x + r * 0.5, y - r * 1.4, 0.9 * u, 30);
    ink.line(x + r * 0.05, y - r * 1.8, x + r * 0.15, y - r * 1.2, 0.8 * u, 60);
  },
  palm(ink, x, y, size, u, roll) {
    const lean = (roll() - 0.5) * 0.5, s = size * (0.8 + roll() * 0.2), tx = x + lean * s, ty = y - s * 0.8;
    ink.path([[x, y], [x + lean * s * 0.3, y - s * 0.4], [tx, ty]], 1.3 * u);
    for (let k = -2; k <= 2; k++) {
      const out = k * 0.24 + (k === 0 ? 0.06 : 0);
      ink.path([[tx, ty], [tx + out * s * 0.8, ty - s * (0.2 - abs(k) * 0.035)], [tx + out * s * 1.35, ty + s * (abs(k) * 0.09 - 0.1)]], 1.0 * u);
    }
    ink.line(x - s * 0.18, y, x + s * 0.18, y, 0.9 * u, 40);
  },
  dune(ink, x, y, size, u, roll) {
    const arc = [], tall = size * (0.18 + roll() * 0.08);
    for (let k = 0; k <= 10; k++) arc.push([x + (k / 5 - 1) * size * 0.6, y - sin(pi * pow(k / 10, 1.4)) * tall]);
    ink.path(arc, 1.0 * u);
    for (let k = 1; k <= 4; k++) ink.disc(x + size * (0.02 + k * 0.11), y - tall * (0.62 - k * 0.12), 0.35 * u, 60);
  },
  tuft(ink, x, y, size, u, roll) {
    const s = size * (0.34 + roll() * 0.1);
    for (let k = -2; k <= 2; k++) ink.line(x + k * s * 0.16, y, x + k * s * 0.42, y - s * (1 - abs(k) * 0.2), 0.9 * u, 20);
    ink.line(x - s * 0.9, y, x + s * 0.9, y, 0.8 * u, 60);
  },
  house(ink, x, y, size, u, roll) {
    const s = size * 0.46;
    if (roll() < 0.22) ink.outline(shaped(x, y, s, -0.8, 0, -0.8, -1.3, -0.45, -2.3, -0.1, -1.3, -0.1, 0), 0.9 * u);
    ink.outline(shaped(x, y, s, -0.1, 0, -0.1, -0.7, 1, -0.7, 1, 0), 0.9 * u);
    ink.outline(shaped(x, y, s, -0.25, -0.68, 0.15, -1.25, 0.85, -1.25, 1.15, -0.68), 0.9 * u, 120);
  },
  tent(ink, x, y, size, u, body) {
    ink.outline([[x - size, y], [x, y - size * TALL], [x + size, y]], 1.0 * u, body);
    ink.line(x, y - size * TALL, x + size * 0.12, y, 0.9 * u);
  },
  cross(ink, x, y, size, u) {
    for (const [thick, tone] of [[4.4 * u, 255], [2.3 * u, 0]]) {
      ink.line(x - size, y - size, x + size, y + size, thick, tone); ink.line(x - size, y + size, x + size, y - size, thick, tone);
    }
  },
  flag(ink, x, y, size, u) {
    ink.line(x, y, x, y - size * 1.5, 3.6 * u, 255); ink.line(x, y, x, y - size * 1.5, 1.4 * u);
    ink.fill([[x, y - size * 1.5], [x + size, y - size * 1.15], [x, y - size * 0.8]], 0);
  },
  wreck(ink, x, y, size, u) {
    const tilt = (...flat) => shaped(0, 0, size, ...flat).map(([a, b]) => [x + a * 0.94 - b * 0.34, y + a * 0.34 + b * 0.94]);
    ink.path(tilt(-0.2, -0.2, -0.25, -1.45), 1.4 * u); ink.path(tilt(-0.7, -1.0, 0.25, -1.08), 1.2 * u);
    ink.path(tilt(-0.68, -1.0, -0.55, -0.55, -0.3, -0.7, -0.24, -0.62), 0.9 * u);
    ink.path(tilt(0.45, -0.2, 0.47, -0.75, 0.7, -0.95), 1.3 * u);
    ink.outline(tilt(-1.15, -0.3, -0.7, 0.35, 0.75, 0.35, 1.15, -0.32, 0.75, -0.16, -0.7, -0.16), 1.3 * u);
    ink.path(tilt(-0.9, 0.02, 0.95, 0.02), 0.8 * u, 60);
    ink.fill(tilt(0.1, 0.05, 0.35, 0, 0.42, 0.24, 0.18, 0.28), 0);
    ink.outline(shaped(x, y, size, 0.75, 0.72, 0.95, 0.2, 1.2, 0.05, 1.4, 0.35, 1.55, 0.72), 1.1 * u);
    waves(ink, x, y + size * 0.78, size * 1.5, u);
  },
  ship(ink, x, y, size, u, bow) {
    const at = (...flat) => shaped(0, 0, size, ...flat).map(([a, b]) => [x + a * bow, y + b]);
    ink.fill(at(-1.0, -0.12, -0.72, 0.42, 0.62, 0.42, 1.05, -0.2, 0.7, 0, -0.62, 0, -0.68, -0.12), 0);
    ink.path(at(0.9, -0.12, 1.4, -0.42), 1.1 * u);
    for (const [m, wide] of [[-0.42, 0.4], [0.24, 0.5]]) {
      ink.path(at(m, 0, m, -1.62), 1.1 * u);
      ink.fill(at(m, -1.62, m - 0.34, -1.52, m, -1.42), 0);
      for (let k = 0; k <= 1; k++) {
        const top = -1.38 + k * 0.62, half = wide * (0.72 + k * 0.28);
        ink.outline(at(m - half * 0.85, top, m + half * 0.85, top, m + half * 1.1, top + 0.3, m + half, top + 0.54, m, top + 0.45, m - half, top + 0.54, m - half * 0.8, top + 0.3), 1.0 * u);
      }
    }
    waves(ink, x, y + size * 0.62, size * 1.35, u);
  },
  serpent(ink, x, y, size, u) {
    const hump = (at, r, thick) => {
      const arc = [];
      for (let k = 0; k <= 14; k++) { const a = pi * k / 14; arc.push([x + size * (at - cos(a) * r), y - size * sin(a) * r * 1.15]); }
      limb(ink, arc, thick * size, thick * size, 1.1 * u);
      for (let k = 3; k <= 11; k += 2) {
        const a = pi * k / 14, cx = x + size * (at - cos(a) * (r + thick * 0.2)), cy = y - size * sin(a) * (r + thick * 0.2) * 1.15;
        ink.line(cx, cy, cx + size * 0.05, cy + size * 0.07, 0.8 * u, 50);
      }
    };
    limb(ink, shaped(x, y, size, 1.28, 0.02, 1.34, -0.3, 1.5, -0.5, 1.72, -0.52), 0.15 * size, 0.03 * size, 1.1 * u);
    ink.outline(shaped(x, y, size, 1.66, -0.5, 1.74, -0.78, 1.86, -0.55, 2.02, -0.42, 1.76, -0.42), 1.0 * u);
    hump(0.92, 0.26, 0.17); hump(0.16, 0.34, 0.21);
    const neck = [];
    for (let k = 0; k <= 12; k++) { const t = k / 12; neck.push([x + size * (-0.62 - 0.2 * sin(t * pi * 1.15) - 0.1 * t), y - size * 1.12 * t]); }
    limb(ink, neck, 0.26 * size, 0.16 * size, 1.1 * u);
    for (let k = 1; k <= 9; k += 2) ink.line(neck[k][0] + size * 0.1, neck[k][1] - size * 0.02, neck[k][0] + size * 0.17, neck[k][1] - size * 0.08, 0.9 * u);
    ink.outline(shaped(x, y, size, -0.52, -1.05, -0.5, -1.26, -0.66, -1.36, -0.86, -1.32, -1.16, -1.16, -1.14, -1.08, -0.92, -1.08, -1.1, -0.98, -1.04, -0.92, -0.74, -0.94), 1.1 * u);
    ink.disc(x - size * 0.76, y - size * 1.2, 0.9 * u, 0);
    waves(ink, x + size * 0.3, y + size * 0.1, size * 1.5, u);
  },
  whale(ink, x, y, size, u) {
    ink.outline(shaped(x, y, size, -1.12, 0.02, -1.18, -0.3, -1.02, -0.58, -0.66, -0.76, -0.2, -0.76, 0.28, -0.56, 0.72, -0.26, 0.98, -0.3, 1.1, -0.62,
      0.82, -0.94, 1.02, -0.92, 1.18, -0.8, 1.36, -0.98, 1.56, -1.0, 1.32, -0.62, 1.28, -0.26, 1.06, 0.02), 1.3 * u);
    ink.path(shaped(x, y, size, -1.17, -0.2, -0.9, -0.12, -0.66, -0.2), 1.0 * u);
    ink.disc(x - size * 0.6, y - size * 0.36, 1.1 * u, 0);
    for (let k = 0; k <= 3; k++) ink.path(shaped(x, y, size, -0.9 + k * 0.17, -0.06, -0.85 + k * 0.17, 0.01), 0.8 * u, 50);
    for (const side of [-1, 1]) ink.path(shaped(x, y, size, -0.46, -0.8, -0.46 + side * 0.06, -1.12, -0.46 + side * 0.2, -1.26, -0.46 + side * 0.34, -1.2, -0.46 + side * 0.38, -1.06), 1.0 * u);
    waves(ink, x, y + size * 0.1, size * 1.5, u);
  },
  kraken(ink, x, y, size, u) {
    for (const arm of [[-0.95, 1.0, -1], [-0.35, 1.5, -1], [0.3, 1.35, 1], [0.95, 0.85, 1]]) {
      const line = [];
      let px = x + arm[0] * size, py = y + size * 0.04, heading;
      for (let k = 0; k <= 22; k++) {
        line.push([px, py]);
        const t = k / 22;
        heading = -pi / 2 - arm[2] * 0.35 * sin(t * pi) + arm[2] * 4.4 * pow(max(0, t - 0.35), 1.6);
        px = px + cos(heading) * size * arm[1] / 17; py = py + sin(heading) * size * arm[1] / 17;
      }
      limb(ink, line, 0.26 * size, 0.03 * size, 1.1 * u);
      for (let k = 1; k <= 9; k += 2) ink.disc(line[k][0] - arm[2] * size * 0.04, line[k][1], 0.55 * u, 30);
    }
    waves(ink, x, y + size * 0.1, size * 1.4, u);
  },
  compass(ink, x, y, r, u) {
    for (let k = 0; k <= 71; k++) ink.disc(x + sin(k * pi / 36) * r * 0.78, y - cos(k * pi / 36) * r * 0.78, 0.45 * u, 0);
    for (const star of [[8, 1 / 16, 0.46], [4, 1 / 8, 0.68], [4, 0, 1]]) for (let k = 0; k < star[0]; k++) {
      const a = (star[1] + k / star[0]) * 2 * pi, tip = r * star[2], waist = r * 0.17 * (0.5 + star[2] * 0.5);
      const t = [x + sin(a) * tip, y - cos(a) * tip];
      ink.outline([[x, y], [x + sin(a - pi / 4) * waist, y - cos(a - pi / 4) * waist], t], 0.9 * u);
      ink.outline([[x, y], t, [x + sin(a + pi / 4) * waist, y - cos(a + pi / 4) * waist]], 0.9 * u, 0);
    }
    ink.disc(x, y, r * 0.07, 0); ink.disc(x, y, r * 0.07 - 1.1 * u, 255);
    ink.outline(shaped(x, y - r * 1.02, r * 0.11, 0, 0, -0.7, -0.75, 0, -1.9, 0.7, -0.75), 0.9 * u);
  },
  plate(ink, x1, y1, x2, y2, u) {
    for (const [d, thick] of [[0, 1.7 * u], [3.6 * u, 0.8 * u]]) {
      const r = 8 * u, outline = [];
      for (let corner = 0; corner <= 3; corner++) {
        const right = corner === 1 || corner === 2, low = corner >= 2, cx = right ? x2 - d : x1 + d, cy = low ? y2 - d : y1 + d;
        for (let k = 0; k <= 6; k++) { const a = pi / 2 * (corner + 1) - pi / 2 * k / 6; outline.push([cx + cos(a) * r, cy + sin(a) * r]); }
      }
      ink.outline(outline, thick);
    }
  },
};

// ---- chart ----
const FULL_SHEET = 32, SMALLEST_LETTERS = 13;
const unit = (w, h, n = 0) => sqrt(w * h / (758 * 1024)) * min(1, sqrt(FULL_SHEET / n)); // a crowded year is drawn finer, as if on larger paper
const letters = (n, u) => max(SMALLEST_LETTERS, floor((n <= 8 ? 17.5 : n <= 16 ? 16 : n <= 24 ? 14.5 : 13.4) * u + 0.5));
export function mostBooks(w, h) { const finer = 13.4 * unit(w, h) / SMALLEST_LETTERS; return floor(FULL_SHEET * finer * finer); }

function frame(w, h, u) {
  const ink = new Ink(w, h), m = floor(min(w, h) * 0.055), a = floor(m * 0.3), b = floor(m * 0.52), c = floor(m * 0.68);
  const box = (d, thick) => {
    thick = max(1, floor(thick + 0.5)) - 1;
    ink.bar(d, d, w - 1 - d, d + thick); ink.bar(d, h - 1 - d - thick, w - 1 - d, h - 1 - d);
    ink.bar(d, d, d + thick, h - 1 - d); ink.bar(w - 1 - d - thick, d, w - 1 - d, h - 1 - d);
  };
  const steps = (long) => 2 * floor((long - 2 * b) / (52 * u) / 2 + 0.5) + 1, across = steps(w), down = steps(h);
  for (let k = 0; k < across; k += 2) {
    const x1 = b + (w - 1 - 2 * b) * k / across, x2 = b + (w - 1 - 2 * b) * (k + 1) / across;
    ink.bar(x1, a, x2, b); ink.bar(x1, h - 1 - b, x2, h - 1 - a);
  }
  for (let k = 0; k < down; k += 2) {
    const y1 = b + (h - 1 - 2 * b) * k / down, y2 = b + (h - 1 - 2 * b) * (k + 1) / down;
    ink.bar(a, y1, b, y2); ink.bar(w - 1 - b, y1, w - 1 - a, y2);
  }
  box(a, 1.3 * u); box(b, 1.1 * u); box(c, 2.2 * u);
  return [ink, m];
}
const plural = (n, one, many) => String(floor(n)).replace(/\B(?=(\d{3})+$)/g, ",") + " " + (n === 1 ? one : many);
function planTitle(sheet, x, y, u, measure) {
  const small = max(SMALLEST_LETTERS, floor(12.5 * u + 0.5)), large = floor(38 * u + 0.5);
  const count = [plural(sheet.books.length, "book", "books")]; // a list without pages or days leaves them out
  if (sheet.pages !== null) count.push(plural(sheet.pages, "page", "pages"));
  if (sheet.days !== null) count.push(plural(sheet.days, "day", "days"));
  const lines = [{ text: "A chart of the books read in", px: small, style: "name" }, { text: sheet.year, px: large, style: "title" }, { text: count.join(" · "), px: small, style: "name" }];
  if (sheet.parts > 1) lines.push({ text: `Sheet ${sheet.part} of ${sheet.parts}`, px: small, style: "name" });
  let wide = 0;
  for (const l of lines) wide = max(wide, measure(l.text, l.px, l.style));
  const pad = 13 * u;
  let at = y + pad;
  for (const l of lines) { l.x = floor(x + pad + wide / 2 + 0.5); l.y = floor(at + 0.5); at = at + l.px * (l.style === "title" ? 1.12 : 1.34); }
  return [[x, y, x + wide + 2 * pad, at + pad - small * 0.3], lines];
}
function planBook(book, weight, look, measure) {
  const { u, px } = look, lines = fit(book.title, book.author, (t) => measure(t, px, "name"), look.nameRoom);
  let wide = 0;
  for (const l of lines) wide = max(wide, measure(l, px, "name"));
  const s = book.status !== "abandoned" ? isleOf(book.title, book.author) : null;
  const item = { book, lines, nameW: wide, nameH: lines.length * px * 1.18, shape: s };
  item.plan = (scale) => {
    const plan = { scale: scale * weight };
    let x1, y1, x2, y2, nameY;
    if (s) {
      const k = plan.scale, middle = (s.box[0] + s.box[2]) / 2 * k;
      x1 = s.box[0] * k; y1 = s.box[1] * k; x2 = s.box[2] * k; y2 = s.box[3] * k;
      let low = -Infinity;
      for (const loop of loopsOf(s)) for (const p of loop) if (abs(p[0] * k - middle) < wide / 2 + 4 * u) low = max(low, p[1] * k);
      plan.nameX = middle; nameY = low + 5.5 * u;
    } else {
      x1 = -1.7 * look.wreck; y1 = -1.6 * look.wreck; x2 = 1.7 * look.wreck; y2 = 0.95 * look.wreck;
      plan.nameX = 0; nameY = y2 + 3 * u;
    }
    plan.nameY = nameY;
    x1 = min(x1, plan.nameX - wide / 2); x2 = max(x2, plan.nameX + wide / 2);
    y2 = max(y2, nameY + item.nameH);
    if (book.current && s) {
      const [lx, ly] = s.at(0);
      let away = look.ship * 1.6 + 5 * u, aground;
      do {
        away = away + 4 * u; aground = false;
        plan.shipX = lx * plan.scale - s.heading[0] * away; plan.shipY = ly * plan.scale - s.heading[1] * away;
        for (const loop of loopsOf(s)) for (const p of loop) {
          const x = (p[0] * plan.scale - plan.shipX) / look.ship, y = (p[1] * plan.scale - plan.shipY) / look.ship;
          aground = aground || (x > -1.75 && x < 1.75 && y > -2 && y < 1);
        }
      } while (aground);
      x1 = min(x1, plan.shipX - look.ship * 1.6); x2 = max(x2, plan.shipX + look.ship * 1.6);
      y1 = min(y1, plan.shipY - look.ship * 1.7); y2 = max(y2, plan.shipY + look.ship * 1.1);
    }
    plan.x1 = x1 - look.gap; plan.y1 = y1 - look.gap; plan.x2 = x2 + look.gap; plan.y2 = y2 + look.gap * 0.6;
    return plan;
  };
  item.box = (scale) => { const p = item.plan(scale); return [p.x2 - p.x1, p.y2 - p.y1]; };
  return item;
}
// The compass comes a little after the middle of the voyage. Where an author's books lie together it waits until they are past.
function compassPlace({ books, together }) {
  let at = books.length - floor(books.length * 0.4);
  while (together && at < books.length && books[at].author && books[at].author === books[at - 1].author) at++;
  return at;
}
function planSheet(sheet, w, h, margin, u, measure) {
  const n = sheet.books.length, inner = margin * 0.8, area = [inner, inner, w - 1 - inner, h - 1 - inner];
  const [plate, lines] = planTitle(sheet, inner + 5 * u, inner + 5 * u, u, measure);
  const usual = sheet.books.map((b) => b.pages).sort(up)[floor((n + 1) / 2) - 1];
  for (const tight of [1, 0.8, 0.6, 0.45, 0.3]) {
    const look = { u, px: letters(n, u), ship: (n <= 4 ? 17 : 12.5) * u, wreck: (n <= 4 ? 24 : n <= 24 ? 17 : 14) * u, creature: (n <= 4 ? 34 : 24) * u,
      nameRoom: (n <= 12 ? 175 : 128) * u * tight, gap: (n <= 12 ? 9 : 5.5) * u * tight };
    const items = sheet.books.map((b) => planBook(b, sqrt(max(usual / 3.2, min(usual * 3.2, b.pages)) / usual), look, measure));
    const r = (n <= 4 ? 70 : n <= 8 ? 60 : n <= 24 ? 50 : 40) * u * (0.6 + 0.4 * tight);
    items.splice(compassPlace(sheet), 0, { compass: r, box: () => [r * 2 + 16 * u, r * 2.2 + 16 * u] });
    const found = pack(items, area, [[area[0], area[1], plate[2] + 8 * u, plate[3] + 8 * u]]);
    if (found) return { items, plate, lines, look, ...found };
  }
  throw new Error("This picture is too small for so many books.");
}
function smooth(loop, spacing) {
  for (let i = 0; i < 3; i++) {
    let long = 0;
    const n = loop.length;
    for (let k = 0; k < n; k++) { const p = loop[k], q = loop[(k + 1) % n]; long = long + sqrt((p[0] - q[0]) * (p[0] - q[0]) + (p[1] - q[1]) * (p[1] - q[1])); }
    if (long / n <= spacing) break;
    const finer = [];
    for (let k = 0; k < n; k++) {
      const p = loop[k], q = loop[(k + 1) % n];
      finer.push([p[0] * 0.75 + q[0] * 0.25, p[1] * 0.75 + q[1] * 0.25], [p[0] * 0.25 + q[0] * 0.75, p[1] * 0.25 + q[1] * 0.75]);
    }
    loop = finer;
  }
  return loop;
}
function survey(isles, names, w, h, margin, u) {
  const step = max(2, floor(3.2 * u + 0.5)), gw = ceil(w / step) + 2, gh = ceil(h / step) + 2, size = gw * gh;
  const owner = new Int16Array(size), quiet = new Uint8Array(size), far = new Float64Array(size).fill(1e9), sx = new Float32Array(size), sy = new Float32Array(size), seenAt = new Uint8Array(size);
  isles.forEach((isle, k) => {
    if (!isle.loops) return;
    let low = Infinity, high = -Infinity;
    const loops = isle.loops.map((loop) => loop.map((p) => {
      const x = p[0] / step, y = p[1] / step, seen = isle.known(p[0], p[1]) ? 1 : 0;
      low = min(low, y); high = max(high, y);
      for (let iy = floor(y); iy <= floor(y) + 1; iy++) for (let ix = floor(x); ix <= floor(x) + 1; ix++) {
        const at = iy * gw + ix, dx = ix * step - p[0], dy = iy * step - p[1], d = sqrt(dx * dx + dy * dy);
        if (d < far[at]) { far[at] = d; sx[at] = p[0]; sy[at] = p[1]; seenAt[at] = seen; }
      }
      return [x, y];
    }));
    rowsOf(loops, floor(low), ceil(high), (y, a, b) => { for (let x = a; x <= b; x++) owner[y * gw + x] = k + 1; });
  });
  const hush = (box) => {
    for (let y = max(0, floor(box[1] / step)), ye = min(gh - 1, ceil(box[3] / step)); y <= ye; y++)
      for (let x = max(0, floor(box[0] / step)), xe = min(gw - 1, ceil(box[2] / step)); x <= xe; x++) quiet[y * gw + x] = 1;
  };
  const rim = margin * 0.75;
  hush([0, 0, w, rim]); hush([0, h - rim, w, h]); hush([0, 0, rim, h]); hush([w - rim, 0, w, h]);
  names.forEach(hush);
  const sweep = (from, to, by, neighbours) => {
    for (let y = from; by > 0 ? y <= to : y >= to; y += by) for (let x = by > 0 ? 1 : gw - 2; by > 0 ? x <= gw - 2 : x >= 1; x += by) {
      const i = y * gw + x;
      for (const by2 of neighbours) {
        const j = i + by2;
        if (far[j] < 1e9) {
          const dx = x * step - sx[j], dy = y * step - sy[j], d = sqrt(dx * dx + dy * dy);
          if (d < far[i]) { far[i] = d; sx[i] = sx[j]; sy[i] = sy[j]; seenAt[i] = seenAt[j]; }
        }
      }
    }
  };
  sweep(1, gh - 1, 1, [-1, -gw, -gw - 1, -gw + 1]);
  sweep(gh - 2, 0, -1, [1, gw, gw + 1, gw - 1]);
  const index = (x, y) => { const ix = floor(x / step + 0.5), iy = floor(y / step + 0.5); return ix < 0 || iy < 0 || ix >= gw || iy >= gh ? -1 : iy * gw + ix; };
  return { step, gw, gh, owner, far, quiet, seenAt, hush,
    ownerAt: (x, y) => { const i = index(x, y); return i < 0 ? 0 : owner[i]; },
    farAt: (x, y) => { const i = index(x, y); return i < 0 ? 0 : far[i]; },
    quietAt: (x, y) => { const i = index(x, y); return i < 0 || quiet[i] === 1; } };
}
function drawWinds(ink, map, compass, margin, u) {
  const step = 4 * u, edge = margin * 0.8;
  for (let k = 0; k <= 31; k++) {
    const dx = sin(k * pi / 16), dy = -cos(k * pi / 16);
    for (let d = compass.r * 1.12; ; d = d + step) {
      const x = compass.x + dx * d, y = compass.y + dy * d;
      if (x < edge || y < edge || x > ink.w - 1 - edge || y > ink.h - 1 - edge) break;
      const x2 = x + dx * step, y2 = y + dy * step;
      if (map.ownerAt(x, y) === 0 && map.farAt(x, y) > 26 * u && !map.quietAt(x, y) && !map.quietAt(x2, y2))
        ink.line(x, y, x2, y2, (k % 4 === 0 ? 1.0 : 0.7) * u, k % 4 === 0 ? 165 : 195);
    }
  }
}
function drawRipples(ink, map, u, roll) {
  const { gw, gh, far, owner, quiet, seenAt, step } = map, breaks = noise(roll), level = new Float64Array(gw * gh);
  [[4.6, 70, 1.0, 0.16], [9.4, 110, 0.9, 0.32], [15.2, 145, 0.8, 0.42], [22, 180, 0.8, 0.5]].forEach((ring, at) => {
    const k = at + 1;
    for (let i = 0; i < gw * gh; i++) level[i] = ring[0] * u - far[i];
    const draw = (ax, ay, bx, by) => {
      const x = ax * step, y = ay * step;
      if (breaks(x / (30 * u) + k * 7, y / (12 * u)) > ring[3]) ink.line(x, y, bx * step, by * step, ring[2] * u, ring[1]);
    };
    for (let y = 1; y <= gh - 3; y++) for (let x = 1; x <= gw - 3; x++) {
      const i = y * gw + x, a = level[i] > 0;
      if ((a !== level[i + 1] > 0 || a !== level[i + gw] > 0 || a !== level[i + gw + 1] > 0) && seenAt[i] === 1
        && owner[i] === 0 && owner[i + 1] === 0 && owner[i + gw] === 0 && owner[i + gw + 1] === 0
        && quiet[i] + quiet[i + 1] + quiet[i + gw] + quiet[i + gw + 1] === 0) cell(level, gw, x, y, draw);
    }
  });
}
const DASH = 5.4, STEP = 10;
function drawCoast(ink, isle, u) {
  isle.loops.forEach((loop, at) => {
    const lake = at >= isle.loops.length - isle.shape.lakes.length;
    let walked = 0;
    for (let i = 0; i < loop.length; i++) {
      const p = loop[i], q = loop[(i + 1) % loop.length], dx = q[0] - p[0], dy = q[1] - p[1], long = sqrt(dx * dx + dy * dy);
      if (long > 0) {
        if (isle.known((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)) ink.line(p[0], p[1], q[0], q[1], (lake ? 1.1 : 1.5 + 1.0 * max(0, (dy - dx) / long * 0.7)) * u);
        else {
          const phase = mod(walked, STEP * u);
          for (const dash of [[0, DASH * u - phase], [STEP * u - phase, long]]) {
            const a = dash[0] / long, b = min(dash[1], long) / long;
            if (b > a) ink.line(p[0] + dx * a, p[1] + dy * a, p[0] + dx * b, p[1] + dy * b, 1.1 * u, 90);
          }
        }
      }
      walked = walked + long;
    }
  });
}
const sq = (x) => x * x;
function drawLand(ink, map, isle, n, u) {
  const { shape: s, book, scale } = isle, roll = dice((s.seed + 1) | 0), relief = noise(roll), size = max(8 * u, min(20 * u, scale * 0.19)), route = [];
  for (let k = 0; k <= 30; k++) { const [x, y] = s.at(k / 30); route.push([isle.x + x * scale, isle.y + y * scale]); }
  const kinds = LANDSCAPES[s.land], spots = [], wide = (s.box[2] - s.box[0]) * scale, tall = (s.box[3] - s.box[1]) * scale;
  const dry = (x, y) => map.ownerAt(x, y) === n && map.farAt(x, y) > 2.5 * u;
  for (let tries = floor(max(240, min(2600, wide * tall / (size * size) * 9))); tries > 0; tries--) {
    const x = isle.x + s.box[0] * scale + roll() * wide, y = isle.y + s.box[1] * scale + roll() * tall, rx = (x - isle.x) / scale, ry = (y - isle.y) / scale;
    const high = relief(rx * 2.7 + 9, ry * 2.7 + 9) * 0.55 + relief(rx * 6.1 + 20, ry * 6.1 + 4) * 0.45;
    const kind = high > 0.53 ? kinds[0] : high < 0.46 ? kinds[1] : null, reach = kind === kinds[0] ? 1 : 0.75;
    if (!kind || !(s.along(rx, ry) < book.read - (book.read < 1 ? 0.05 : 0)) || !dry(x, y) || !dry(x - size * 0.6 * reach, y) || !dry(x + size * 0.65 * reach, y)
      || !dry(x, y - size * 0.6 * reach) || !dry(x, y - size * 1.3 * reach)) continue;
    if (route.some((p) => abs(p[0] - x) < size * 0.6 * reach + 3 * u && p[1] - y < 5 * u && p[1] - y > -size * 1.15 * reach - 3 * u)) continue;
    if (spots.some((o) => { const near = size * (kind === o.kind ? 0.88 : 1.05) * (reach < 1 && o.reach < 1 ? 0.8 : 1); return sq(o.x - x) + sq((o.y - y) * 1.5) < near * near; })) continue;
    spots.push({ x, y, kind, reach, size: size * min(1.12, 0.62 + high * 0.75) });
  }
  spots.sort((a, b) => (a.y !== b.y ? a.y - b.y : a.x - b.x));
  for (const p of spots) Stamps[p.kind](ink, p.x, p.y, kinds[0] === p.kind ? p.size : size, u, roll);
}
function lastMark(isle, u) { // where the way through a book ends: a cross or a flag. A large island gets larger marks, by v. The boxes are what is black in them: the cross, or pole and cloth
  const { shape, book, scale } = isle, v = u * max(1, min(1.6, scale / (95 * u))), { flag } = isle, size = (flag ? 9 : 4.6) * v, at = shape.at(book.read), x = isle.x + at[0] * scale, y = isle.y + at[1] * scale;
  return { stamp: flag ? "flag" : "cross", x, y, size, v, boxes: flag ? [[x, y - 1.5 * size, x, y], [x, y - 1.5 * size, x + size, y - 0.8 * size]] : [[x - size, y - size, x + size, y + size]] };
}
function drawWay(ink, isle, u, weekTents) { // adds the tents of the weeks to a list
  const { shape: s, book, scale } = isle, mark = lastMark(isle, u), v = mark.v;
  const at = (t) => { const [x, y] = s.at(t); return [isle.x + x * scale, isle.y + y * scale]; };
  let long = 0, [px, py] = at(0);
  for (let k = 1; k <= 60; k++) { const [x, y] = at(k / 60 * book.read); long = long + sqrt(sq(x - px) + sq(y - py)); px = x; py = y; }
  const many = max(3, floor(long / (5.6 * v)));
  for (let k = 0; k <= many; k++) { const [x, y] = at(k / many * book.read); ink.disc(x, y, 1.9 * v, 255); ink.disc(x, y, 1.05 * v, 0); }
  const room = max(0, floor(long / (13 * v)) - 1), weeks = min(floor(book.days / 7), room), days = min(book.days % 7, room - weeks);
  for (let k = 1; k <= weeks + days; k++) { const [x, y] = at(book.read * k / (weeks + days + 1)), tent = { x, y: y + 1.5 * v, size: (k <= weeks ? 4.8 : 3.1) * v }; Stamps.tent(ink, tent.x, tent.y, tent.size, v, k <= weeks ? WEEK : 255); if (k <= weeks) weekTents.push(tent); }
  Stamps[mark.stamp](ink, mark.x, mark.y, mark.size, v);
}
// How far a point lies outside a box.
const beyond = (box, x, y) => sqrt(sq(max(0, box[0] - x, x - box[2])) + sq(max(0, box[1] - y, y - box[3])));
// ---- the way over the sea from one book to the next ----
const LAND = 400, WRITTEN = 45, OFFING = 13, SHY = 0.22; // what a step costs that should not be taken, where one over the open sea costs 1; closer to the shore than OFFING, each point of nearness adds SHY
function newQueue() { // gives back first whatever was put in with the smallest number, among equals in the same order as the plugin
  const things = [0], numbers = [0];
  let n = 0;
  return {
    put(thing, number) {
      let at = ++n;
      while (at > 1) {
        const above = floor(at / 2);
        if (numbers[above] <= number) break;
        things[at] = things[above]; numbers[at] = numbers[above]; at = above;
      }
      things[at] = thing; numbers[at] = number;
    },
    take() {
      if (n === 0) return -1;
      const first = things[1], thing = things[n], number = numbers[n];
      let at = 1;
      n--;
      while (2 * at <= n) {
        let below = 2 * at;
        if (below < n && numbers[below + 1] < numbers[below]) below++;
        if (numbers[below] >= number) break;
        things[at] = things[below]; numbers[at] = numbers[below]; at = below;
      }
      things[at] = thing; numbers[at] = number;
      return first;
    } };
}
function soften(way, open) { // turns the corners of the grid into bends. A point stays where it is if the bend would leave the open water
  for (let round = 0; round < 3; round++) way = way.map((p, i) => {
    const reach = min(2, i, way.length - 1 - i);
    let x = 0, y = 0;
    for (let k = i - reach; k <= i + reach; k++) { x = x + way[k][0]; y = y + way[k][1]; }
    const q = [x / (2 * reach + 1), y / (2 * reach + 1)];
    return open(q) ? q : p;
  });
  return way;
}
// Returns a function that finds the way from one point to another. The land number `home` is walked across like open sea, all other land is sailed around.
function pilot(map, u) {
  const { gw, gh, owner, quiet, far, step } = map, wide = floor(gw / 2), high = floor(gh / 2), size = wide * high; // four cells of the map are one place here
  const price = new Float64Array(size), land = new Int16Array(size), spent = new Float64Array(size), before = new Int32Array(size), done = new Uint8Array(size);
  for (let y = 0; y < high; y++) for (let x = 0; x < wide; x++) {
    const at = y * wide + x;
    let most = 1;
    for (let cy = 2 * y; cy <= 2 * y + 1; cy++) for (let cx = 2 * x; cx <= 2 * x + 1; cx++) {
      const i = cy * gw + cx;
      if (owner[i] !== 0) { land[at] = owner[i]; most = LAND; }
      most = max(most, quiet[i] === 1 ? WRITTEN : 1 + (OFFING - far[i] / u) * SHY);
    }
    price[at] = floor(most * 64 + 0.5) / 64; // or, between two ways of the same length, the last digit of a sine would decide, and that is another one on every machine
  }
  const cell = (v) => floor(v / step + 0.5), open = (p) => { const i = cell(p[1]) * gw + cell(p[0]); return owner[i] === 0 && quiet[i] === 0; };
  const place = (p) => max(1, min(high - 2, floor(cell(p[1]) / 2))) * wide + max(1, min(wide - 2, floor(cell(p[0]) / 2)));
  return (from, to, home) => {
    const start = place(from), goal = place(to), goalX = goal % wide, goalY = floor(goal / wide), queue = newQueue();
    spent.fill(1e18); done.fill(0);
    spent[start] = 0; before[start] = -1;
    queue.put(start, 0);
    for (let here = queue.take(); here !== -1 && here !== goal; here = queue.take()) {
      if (done[here]) continue; // a place found again on a better way is in the queue twice
      done[here] = 1;
      const x = here % wide, y = floor(here / wide);
      for (let ny = max(1, y - 1); ny <= min(high - 2, y + 1); ny++) for (let nx = max(1, x - 1); nx <= min(wide - 2, x + 1); nx++) {
        const there = ny * wide + nx, total = spent[here] + (home !== 0 && land[there] === home ? 1 : price[there]) * (nx !== x && ny !== y ? 1.4142 : 1);
        if (total < spent[there]) { spent[there] = total; before[there] = here; queue.put(there, total + sqrt(sq(nx - goalX) + sq(ny - goalY))); }
      }
    }
    const back = [];
    for (let at = before[goal]; at > -1 && before[at] > -1; at = before[at]) back.push([(at % wide * 2 + 0.5) * step, (floor(at / wide) * 2 + 0.5) * step]);
    return soften([from, ...back.reverse(), to], open);
  };
}
function drawRoute(ink, map, isles, route, u) {
  const find = pilot(map, u), numbers = new Map(isles.map((isle, k) => [isle.book, k + 1]));
  const place = (isle, t) => { if (!isle.shape) return [isle.x, isle.y]; const [x, y] = isle.shape.at(t); return [isle.x + x * isle.scale, isle.y + y * isle.scale]; };
  const legs = [], all = isles.map((isle) => place(isle, 0)); // the ways through the books begin there, with a dot of their own
  const marks = isles.filter((isle) => isle.shape).flatMap((isle) => lastMark(isle, u).boxes); // of a book barely begun, the flag flies over the water
  const free = (x, y) => map.ownerAt(x, y) === 0 && !map.quietAt(x, y) && map.farAt(x, y) >= 3 * u && !all.some((p) => sq(p[0] - x) + sq(p[1] - y) < sq(5 * u))
    && !marks.some((b) => beyond(b, x, y) < 4.5 * u);
  for (let i = 1; i < route.length; i++) {
    const number = numbers.get(route[i - 1]), here = isles[number - 1], there = isles[numbers.get(route[i]) - 1];
    const way = find(place(here, here.book.read), place(there, 0), here.shape ? number : 0);
    const shore = max(0, way.findLastIndex((p) => map.ownerAt(p[0], p[1]) === number)); // lakes on the way to it are no sea
    const dots = [];
    let behind = 7 * u;
    for (let k = shore + 1; k < way.length; k++) {
      const p = way[k - 1], q = way[k], long = sqrt(sq(q[0] - p[0]) + sq(q[1] - p[1])), pieces = ceil(long / u);
      for (let piece = 1; piece <= pieces; piece++) { // a dot as soon as there is room for one, so that even the shortest crossing shows
        const x = p[0] + (q[0] - p[0]) * piece / pieces, y = p[1] + (q[1] - p[1]) * piece / pieces;
        behind = behind + long / pieces;
        if (behind >= 7 * u && free(x, y)) { ink.disc(x, y, 2.7 * u, 255); ink.disc(x, y, 1.15 * u, 0); all.push([x, y]); dots.push([x, y]); behind = 0; }
      }
    }
    legs.push(dots);
  }
  return legs;
}
// A place for the emblem of each book whose kind is known: in open water beside its name or else below it, and always much closer to that name than to any other.
// Nothing makes room for an emblem. Where there is no such place, the book goes without.
function findBerths(map, isles, boxes, edge, look, w, h) {
  const { u } = look, size = look.px * (isles.length > 16 ? 1.45 : 1.62), taken = [...boxes], found = [];
  const water = 2 * u; // at least so much of it lies between an emblem and anything else
  const openWater = (b) => {
    for (let y = b[1]; y <= b[3] + map.step; y += map.step) for (let x = b[0]; x <= b[2] + map.step; x += map.step) {
      const px = min(x, b[2]), py = min(y, b[3]);
      if (map.ownerAt(px, py) !== 0 || map.farAt(px, py) < 3 * u + 0.71 * map.step) return false; // the shore may be nearer to the point than to the middle of its cell
    }
    return true;
  };
  const fits = (b, isle) => {
    if (b[0] < edge || b[1] < edge || b[2] > w - 1 - edge || b[3] > h - 1 - edge) return false;
    if (taken.some((o) => b[0] < o[2] + water && b[2] > o[0] - water && b[1] < o[3] + water && b[3] > o[1] - water)) return false;
    const x = (b[0] + b[2]) / 2, y = (b[1] + b[3]) / 2, own = beyond(isle.name, x, y);
    return !isles.some((other) => other !== isle && beyond(other.name, x, y) < 1.7 * own) && openWater(b);
  };
  for (const isle of isles) {
    const name = isle.name, emblem = EMBLEMS[isle.book.kind];
    if (!emblem) continue;
    const around = emblem(null, 0, 0, size); // its box, if it stood at 0, 0
    const moored = (x, y) => {
      x = floor(x + 0.5); y = floor(y + 0.5);
      const box = [x + around[0], y + around[1], x + around[2], y + around[3]];
      if (!fits(box, isle)) return false;
      found.push({ book: isle.book, x, y, size, box });
      taken.push(box);
      return true;
    };
    const moor = () => {
      const level = (name[1] + name[3] - around[1] - around[3]) / 2;
      for (let further = 0; further <= 0.45; further += 0.15) for (const lower of [0, 0.2, 0.4, -0.2]) {
        const gap = (0.2 + further) * size, y = level + lower * size;
        if (moored(name[0] - gap - around[2], y) || moored(name[2] + gap - around[0], y)) return;
      }
      for (const aside of [0, -0.25, 0.25]) if (moored((name[0] + name[2]) / 2 + aside * (name[2] - name[0]), name[3] + water + 0.6 - around[1])) return;
    };
    moor();
  }
  return found;
}
function findCreatures(map, boxes, w, h, margin, largest, u, roll) {
  const kinds = [], found = [], edge = margin * 0.8, stride = 3 * map.step;
  CREATURES.forEach((name, i) => kinds.splice(floor(roll() * (i + 1)), 0, name));
  for (const name of kinds) {
    let best = { room: 0 };
    for (let y = edge + 20 * u; y <= h - edge - 20 * u; y += stride) for (let x = edge + 20 * u; x <= w - edge - 20 * u; x += stride) {
      let room = min(x - edge, w - 1 - edge - x, (y - edge) * 1.3, (h - 1 - edge - y) * 1.3, map.farAt(x, y) - 8 * u);
      if (room > best.room && map.ownerAt(x, y) === 0) {
        for (const b of boxes) {
          const dx = max(0, b[0] - x, x - b[2]), dy = max(0, b[1] - y, y - b[3]);
          room = min(room, sqrt(dx * dx + sq(dy * 1.35)) - 3 * u);
          if (room <= best.room) break;
        }
        for (const c of found) room = min(room, sqrt(sq(x - c.atX) + sq(y - c.atY)) - c.room * 1.6);
        if (room > best.room) best = { atX: x, atY: y, room };
      }
    }
    const size = min(largest, best.room / 2.05);
    if (size < 10.5 * u) break;
    best.name = name; best.size = size; best.x = best.atX - size * 0.1; best.y = best.atY + size * 0.5;
    best.box = [best.x - size * 1.75, best.y - size * 1.65, best.x + size * 2.1, best.y + size * 0.4];
    found.push(best);
  }
  return found;
}

// sheet: { year, part, parts, pages, days, books: [{ title, author, pages, read, days, status, current }] }, pages and days may be null. together: an author's books are neighbours.
// route: the same books in the order of reading, for a dotted line over the sea from each to the next. A book that has a kind, one of KINDS, gets an emblem where there is room.
// flagWhenDone: a flag marks the finished books and a cross the others, instead of the other way round.
// measure(text, px, style) gives the width of a text. Returns the grey points and, apart from them, the texts, and where the tents of the weeks stand.
export function draw(sheet, w, h, measure) {
  const u = unit(w, h, sheet.books.length), [ink, margin] = frame(w, h, u), { items, scale, places, plate, lines: texts, look } = planSheet(sheet, w, h, margin, u, measure);
  const isles = [], boxes = [plate], names = [], weeks = [];
  let ship = null, compass = null;
  items.forEach((item, i) => {
    const [left, top] = places[i];
    if (item.compass) {
      const [bw, bh] = item.box();
      compass = { x: left + bw / 2, y: top + bh / 2 + item.compass * 0.1, r: item.compass };
      boxes.push([left, top, left + bw, top + bh]);
      return;
    }
    const plan = item.plan(scale), isle = { book: item.book, shape: item.shape, scale: plan.scale, flag: (item.book.status === "complete") === !!sheet.flagWhenDone, x: left - plan.x1, y: top - plan.y1, box: [left, top, left + plan.x2 - plan.x1, top + plan.y2 - plan.y1] };
    const nx = isle.x + plan.nameX, ny = isle.y + plan.nameY;
    item.lines.forEach((text, k) => texts.push({ text, x: floor(nx + 0.5), y: floor(ny + k * look.px * 1.18 + 0.5), px: look.px, style: "name" }));
    const name = [nx - item.nameW / 2 - 2 * u, ny - 1 * u, nx + item.nameW / 2 + 2 * u, ny + item.nameH];
    names.push(name); boxes.push(name);
    isle.name = name;
    if (item.shape) {
      const s = item.shape, read = item.book.read;
      isle.known = (x, y) => read >= 1 || s.along((x - isle.x) / isle.scale, (y - isle.y) / isle.scale) <= read;
      isle.loops = loopsOf(s).map((loop) => smooth(loop.map((p) => [isle.x + p[0] * isle.scale, isle.y + p[1] * isle.scale]), 3.4 * u));
    } else {
      const r = look.wreck, box = [isle.x - 1.7 * r, isle.y - 1.6 * r, isle.x + 1.7 * r, isle.y + r];
      boxes.push(box); names.push(box);
    }
    if (plan.shipX !== undefined) {
      ship = { x: isle.x + plan.shipX, y: isle.y + plan.shipY, size: look.ship, bow: item.shape.heading[0] >= 0 ? 1 : -1 };
      const box = [ship.x - ship.size * 1.6, ship.y - ship.size * 1.7, ship.x + ship.size * 1.6, ship.y + ship.size];
      boxes.push(box); names.push(box);
    }
    isles.push(isle);
  });
  names.push([plate[0] - 3 * u, plate[1] - 3 * u, plate[2] + 3 * u, plate[3] + 3 * u]);
  names.push([compass.x - compass.r, compass.y - compass.r * 1.2, compass.x + compass.r, compass.y + compass.r]);
  const map = survey(isles, names, w, h, margin, u), roll = dice(hash(sheet.year + sheet.part));
  const creatures = findCreatures(map, boxes, w, h, margin, look.creature, u, roll);
  for (const c of creatures) { map.hush(c.box); boxes.push(c.box); }
  const emblems = findBerths(map, isles, boxes, margin * 0.8, look, w, h);
  for (const e of emblems) map.hush([e.box[0] - 1.5 * u, e.box[1] - 1.5 * u, e.box[2] + 1.5 * u, e.box[3] + 1.5 * u]);
  drawWinds(ink, map, compass, margin, u);
  drawRipples(ink, map, u, roll);
  const route = sheet.route ? drawRoute(ink, map, isles, sheet.route, u) : [];
  isles.forEach((isle, k) => {
    if (isle.shape) { drawLand(ink, map, isle, k + 1, u); drawWay(ink, isle, u, weeks); drawCoast(ink, isle, u); }
    else Stamps.wreck(ink, isle.x, isle.y, look.wreck, u);
  });
  if (ship) Stamps.ship(ink, ship.x, ship.y, ship.size, u, ship.bow);
  for (const c of creatures) Stamps[c.name](ink, c.x, c.y, c.size, u);
  for (const e of emblems) EMBLEMS[e.book.kind](ink, e.x, e.y, e.size);
  Stamps.compass(ink, compass.x, compass.y, compass.r, u);
  Stamps.plate(ink, plate[0], plate[1], plate[2], plate[3], u);
  return { w, h, px: ink.px, texts, isles, route, emblems, weeks, margin };
}
