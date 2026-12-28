// Twenty small emblems, one for each kind of book. They are drawn with the pen of the coast: it presses harder on the side away from the light.
// A port of portolan/emblems.lua. EMBLEMS.love(ink, x, y, size) draws a heart around x, y, about as large as the size, and returns the box that it fills. Without ink it only returns the box.
// The points of the drawings are parts of the size, and y grows downwards.
const { sin, cos, PI: pi, sqrt, max, min } = Math;

// Passes everything on to the ink, if there is any, and keeps the box that it fills.
function tracer(ink, x, y) {
  const box = [x, y, x, y];
  const reach = (x, y, r) => { box[0] = min(box[0], x - r); box[1] = min(box[1], y - r); box[2] = max(box[2], x + r); box[3] = max(box[3], y + r); };
  return {
    box,
    fill(shape, tone) { for (const p of shape) reach(p[0], p[1], 0.5); ink?.fill(shape, tone); },
    line(x1, y1, x2, y2, thick, tone) { const r = max(1, thick) / 2 + 0.5; reach(x1, y1, r); reach(x2, y2, r); ink?.line(x1, y1, x2, y2, thick, tone); },
    disc(x, y, r, tone) { reach(x, y, r + 0.5); ink?.disc(x, y, r, tone); },
  };
}

// [x1, y1, x2, y2, ...] as a shape
function points(flat) {
  const shape = [];
  for (let i = 0; i < flat.length; i += 2) shape.push([flat[i], flat[i + 1]]);
  return shape;
}

// A soft line through all the points, or around them if it is closed.
function curve(flat, closed) {
  const p = points(flat), line = [], n = p.length;
  const get = (i) => p[closed ? (i + n) % n : max(0, min(n - 1, i))];
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const a = get(i - 1), b = get(i), c = get(i + 1), d = get(i + 2);
    for (let k = 0; k <= 7; k++) {
      const t = k / 8;
      line.push([0, 1].map((j) => 0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t ** 2 + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3)));
    }
  }
  if (!closed) line.push(p[n - 1]);
  return line;
}

// A part of an ellipse, which may be turned.
function arc(x, y, rx, ry, from, to, turn = 0) {
  const line = [], c = cos(turn), s = sin(turn);
  for (let k = 0; k <= 36; k++) {
    const a = from + (to - from) * k / 36, ex = cos(a) * rx, ey = sin(a) * ry;
    line.push([x + ex * c - ey * s, y + ex * s + ey * c]);
  }
  return line;
}

const circle = (x, y, r) => arc(x, y, r, r, 0, 2 * pi).slice(0, -1); // without the last, the same point as the first

class Pen {
  constructor(ink, x, y, size, turn) { this.ink = ink; this.x = x; this.y = y; this.size = size; this.cos = cos(turn); this.sin = sin(turn); }
  at(p) { return [this.x + (p[0] * this.cos - p[1] * this.sin) * this.size, this.y + (p[0] * this.sin + p[1] * this.cos) * this.size]; }
  solid(shape, tone = 0) { this.ink.fill(shape.map((p) => this.at(p)), tone); }
  dot(x, y, r, tone = 0) { const p = this.at([x, y]); this.ink.disc(p[0], p[1], max(0.7, r * this.size), tone); }
  // A white shape. Its line is thin towards the light at the top left and strong away from it.
  body(shape) {
    this.solid(shape, 255);
    const onPaper = shape.map((p) => this.at(p));
    let area = 0;
    onPaper.forEach((p, i) => { const q = onPaper[(i + 1) % onPaper.length]; area = area + p[0] * q[1] - q[0] * p[1]; });
    const thin = max(0.85, 0.026 * this.size), thick = max(1.4, 0.058 * this.size);
    onPaper.forEach((p, i) => {
      const q = onPaper[(i + 1) % onPaper.length], dx = q[0] - p[0], dy = q[1] - p[1], long = sqrt(dx * dx + dy * dy);
      if (long > 0) {
        const away = (dy * 0.8 - dx * 0.6) / long * (area > 0 ? 1 : -1);
        this.ink.line(p[0], p[1], q[0], q[1], thin + (thick - thin) * max(0, away));
      }
    });
  }
  // A stroke with its thickness at the beginning, in the middle and at the end.
  stroke(line, from, middle, to = from, tone) {
    for (let i = 0; i < line.length - 1; i++) {
      const t = (i + 0.5) / (line.length - 1), tip = t < 0.5 ? from : to, p = this.at(line[i]), q = this.at(line[i + 1]);
      this.ink.line(p[0], p[1], q[0], q[1], max(0.8, (tip + (middle - tip) * sin(t * pi)) * this.size), tone);
    }
  }
  line(...flat) { this.stroke(points(flat), 0.03, 0.03); }
}

export const EMBLEMS = { __proto__: null }; // no kind called "toString"
function emblem(kind, turn, draw) {
  EMBLEMS[kind] = (ink, x, y, size) => {
    const traced = tracer(ink, x, y);
    draw(new Pen(traced, x, y, size, turn));
    return traced.box;
  };
}

const BOTH = [-1, 1]; // left and right

emblem("crime", 0.5, (pen) => { // a stiletto
  pen.body(points([0, 0.52, -0.055, -0.1, 0.055, -0.1]));
  pen.solid(points([0, 0.52, 0, -0.1, 0.055, -0.1]));
  pen.stroke(curve([-0.2, -0.17, -0.1, -0.115, 0, -0.105, 0.1, -0.115, 0.2, -0.17]), 0.03, 0.06);
  for (const side of BOTH) pen.dot(side * 0.2, -0.175, 0.035);
  pen.stroke(points([0, -0.12, 0, -0.24, 0, -0.38]), 0.04, 0.085);
  pen.dot(0, -0.43, 0.06);
  pen.dot(-0.012, -0.44, 0.02, 255);
});

emblem("space", 0, (pen) => { // a planet, its ring behind and in front of it
  pen.stroke(arc(0, 0, 0.56, 0.15, pi, 2 * pi, -0.4), 0.02, 0.03);
  pen.body(circle(0, 0, 0.29));
  pen.solid(curve([0.1, -0.27, 0.25, -0.13, 0.285, 0.02, 0.2, 0.19, 0.04, 0.285, 0.13, 0.12, 0.16, -0.08], true));
  pen.stroke(arc(0, 0, 0.56, 0.15, pi, 0, -0.4), 0.02, 0.1);
  pen.dot(-0.36, -0.36, 0.03);
  pen.dot(0.4, 0.36, 0.022);
});

emblem("magic", 0, (pen) => { // a tower out of a fairy tale
  pen.body(points([-0.13, 0.5, -0.115, -0.02, 0.115, -0.02, 0.13, 0.5]));
  pen.solid(points([0.05, 0.5, 0.05, -0.02, 0.115, -0.02, 0.13, 0.5]));
  pen.body(points([-0.17, 0.02, -0.17, -0.08, 0.17, -0.08, 0.17, 0.02]));
  pen.body(curve([-0.22, -0.08, -0.09, -0.2, 0, -0.44, 0.09, -0.2, 0.22, -0.08]));
  pen.solid(curve([0.02, -0.08, 0.03, -0.25, 0, -0.44, 0.09, -0.2, 0.22, -0.08]));
  pen.line(0, -0.42, 0, -0.58);
  pen.solid(curve([0, -0.58, 0.1, -0.6, 0.22, -0.55, 0.12, -0.52, 0, -0.5]));
  pen.solid(points([-0.065, 0.27, -0.065, 0.17, -0.035, 0.13, -0.005, 0.17, -0.005, 0.27]));
});

emblem("horror", 0, (pen) => { // a bat
  const half = curve([0, -0.1, 0.03, -0.1, 0.06, -0.2, 0.085, -0.06, 0.17, -0.07, 0.27, -0.13, 0.33, -0.27, 0.45, -0.2, 0.54, -0.06, 0.58, 0.14]);
  for (const b of [[0.58, 0.14, 0.4, 0.05, 0.4, 0.17], [0.4, 0.17, 0.27, 0.06, 0.24, 0.19], [0.24, 0.19, 0.12, 0.08, 0.07, 0.19], [0.07, 0.19, 0.04, 0.24, 0, 0.33]]) { // the skin between two fingers
    for (let k = 0; k <= 8; k++) {
      const t = k / 8, p = (1 - t) ** 2, q = 2 * t * (1 - t), r = t * t;
      half.push([p * b[0] + q * b[2] + r * b[4], p * b[1] + q * b[3] + r * b[5]]);
    }
  }
  for (let i = half.length - 1; i >= 0; i--) half.push([-half[i][0], half[i][1]]);
  pen.solid(half);
});

emblem("love", 0, (pen) => { // a heart
  const heart = [];
  for (let k = 0; k <= 47; k++) {
    const a = k * pi / 24;
    heart.push([sin(a) ** 3 * 0.44, -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)) / 16 * 0.44 - 0.02]);
  }
  pen.body(heart);
  pen.solid(curve([0.14, -0.33, 0.31, -0.34, 0.43, -0.2, 0.38, 0, 0.2, 0.24, 0, 0.42, 0.13, 0.2, 0.26, -0.02, 0.27, -0.2], true));
  pen.stroke(curve([-0.31, -0.12, -0.29, -0.2, -0.2, -0.25]), 0.02, 0.035);
});

emblem("adventure", 0, (pen) => { // an anchor
  pen.stroke(arc(0, -0.43, 0.075, 0.075, 0, 2 * pi), 0.035, 0.035);
  pen.stroke(points([0, -0.35, 0, 0, 0, 0.46]), 0.05, 0.075, 0.06);
  pen.stroke(points([-0.22, -0.25, 0, -0.25, 0.22, -0.25]), 0.035, 0.06);
  pen.stroke(curve([-0.38, 0.14, -0.31, 0.32, -0.16, 0.44, 0, 0.49, 0.16, 0.44, 0.31, 0.32, 0.38, 0.14]), 0.03, 0.1);
  for (const side of BOTH) {
    pen.dot(side * 0.23, -0.25, 0.032);
    pen.solid(points([side * 0.42, 0.03, side * 0.26, 0.19, side * 0.35, 0.2, side * 0.45, 0.24]));
  }
});

emblem("history", 0, (pen) => { // an hourglass
  pen.body(curve([-0.24, -0.4, -0.22, -0.2, -0.05, -0.03, -0.05, 0.03, -0.22, 0.2, -0.24, 0.4, 0.24, 0.4, 0.22, 0.2, 0.05, 0.03, 0.05, -0.03, 0.22, -0.2, 0.24, -0.4], true));
  pen.solid(curve([-0.21, 0.4, -0.15, 0.27, 0, 0.18, 0.15, 0.27, 0.21, 0.4]));
  pen.solid(curve([-0.16, -0.2, 0, -0.17, 0.16, -0.2, 0.06, -0.08, 0, 0, -0.06, -0.08]));
  pen.line(0, 0, 0, 0.2);
  for (const y of [-0.45, 0.45]) pen.stroke(points([-0.31, y, 0, y, 0.31, y]), 0.07, 0.085);
});

emblem("war", 0, (pen) => { // two sabres
  for (const side of BOTH) {
    pen.stroke(curve([side * 0.42, -0.46, side * 0.3, -0.16, side * 0.08, 0.12, side * -0.22, 0.33]), 0.012, 0.075, 0.06);
    pen.stroke(curve([side * -0.2, 0.18, side * -0.12, 0.3, side * -0.17, 0.42]), 0.03, 0.05);
    pen.stroke(points([side * -0.2, 0.32, side * -0.29, 0.4, side * -0.37, 0.47]), 0.05, 0.075);
    pen.dot(side * -0.385, 0.48, 0.045);
  }
});

emblem("travel", 0, (pen) => { // a balloon
  pen.body(curve([0, -0.52, 0.21, -0.45, 0.32, -0.26, 0.28, -0.05, 0.1, 0.17, -0.1, 0.17, -0.28, -0.05, -0.32, -0.26, -0.21, -0.45], true));
  pen.solid(curve([0.02, -0.515, 0.11, -0.4, 0.14, -0.22, 0.11, -0.03, 0.04, 0.17, 0.1, 0.17, 0.28, -0.05, 0.32, -0.26, 0.21, -0.45], true));
  pen.stroke(curve([0, -0.52, -0.12, -0.38, -0.15, -0.2, -0.11, 0, -0.04, 0.17]), 0.02, 0.03);
  for (const side of BOTH) pen.line(side * 0.09, 0.18, side * 0.07, 0.36);
  pen.solid(points([-0.095, 0.35, 0.095, 0.35, 0.075, 0.5, -0.075, 0.5]));
});

emblem("children", 0.35, (pen) => { // a kite
  pen.body(points([0, -0.52, 0.25, -0.2, 0, 0.2, -0.25, -0.2]));
  pen.solid(points([0, -0.52, 0.25, -0.2, 0, -0.2]));
  pen.solid(points([0, -0.2, -0.25, -0.2, 0, 0.2]));
  pen.line(0, -0.52, 0, 0.2);
  pen.line(-0.25, -0.2, 0.25, -0.2);
  pen.stroke(curve([0, 0.2, 0.07, 0.29, -0.03, 0.38, 0.06, 0.47, 0.18, 0.52]), 0.025, 0.03);
  for (const bow of [[0.05, 0.29], [0, 0.41]]) {
    const x1 = bow[0] - 0.075, y1 = bow[1] - 0.045, x2 = bow[0] + 0.075, y2 = bow[1] + 0.045;
    pen.solid(points([x1, y1, x2, y2, x2, y1, x1, y2]));
  }
});

emblem("humour", 0, (pen) => { // a jester's cap
  pen.body(curve([-0.2, 0.3, -0.2, 0.05, -0.33, -0.12, -0.5, 0.02, -0.42, -0.25, -0.2, -0.32, -0.02, -0.12]));
  pen.solid(curve([0.2, 0.3, 0.2, 0.05, 0.33, -0.12, 0.5, 0.02, 0.42, -0.25, 0.2, -0.32, 0.02, -0.12]));
  pen.body(curve([-0.15, 0.3, -0.13, 0, -0.08, -0.25, 0.05, -0.47, 0.13, -0.2, 0.16, 0.05, 0.15, 0.3]));
  for (const bell of [[-0.5, 0.07], [0.5, 0.07], [0.05, -0.5]]) pen.dot(bell[0], bell[1], 0.055);
  pen.body(curve([-0.26, 0.3, 0, 0.25, 0.26, 0.3, 0.26, 0.42, 0, 0.37, -0.26, 0.42], true));
});

emblem("poetry", 0, (pen) => { // a lyre
  for (let k = -1; k <= 1; k++) pen.line(k * 0.075, -0.34, k * 0.055, 0.24);
  for (const side of BOTH) {
    pen.stroke(curve([side * 0.06, 0.32, side * 0.27, 0.2, side * 0.3, -0.02, side * 0.18, -0.24, side * 0.22, -0.44, side * 0.34, -0.46, side * 0.33, -0.36]), 0.05, 0.085, 0.03);
  }
  pen.stroke(points([-0.23, -0.34, 0, -0.34, 0.23, -0.34]), 0.045, 0.045);
  pen.solid(curve([-0.13, 0.24, 0, 0.21, 0.13, 0.24, 0.09, 0.37, 0, 0.4, -0.09, 0.37], true));
  pen.stroke(points([-0.17, 0.48, 0, 0.46, 0.17, 0.48]), 0.05, 0.075);
  pen.line(0, 0.38, 0, 0.46);
});

emblem("lives", 0, (pen) => { // a quill
  pen.body(curve([0.4, -0.52, 0.42, -0.3, 0.3, -0.05, 0.1, 0.13, -0.13, 0.22, -0.18, 0.05, -0.08, -0.18, 0.12, -0.39], true));
  pen.solid(curve([0.4, -0.52, 0.42, -0.3, 0.3, -0.05, 0.1, 0.13, -0.13, 0.22, 0.05, -0.02, 0.24, -0.27], true));
  pen.solid(points([0.13, 0.13, 0.1, 0.03, 0.2, 0.05]), 255);
  pen.stroke(curve([0.36, -0.46, 0.14, -0.17, -0.12, 0.2, -0.36, 0.5]), 0.02, 0.05, 0.03);
  pen.solid(points([-0.2, 0.27, -0.26, 0.33, -0.39, 0.54, -0.22, 0.38]));
});

emblem("art", 0, (pen) => { // a palette and a brush
  pen.body(curve([-0.44, 0.06, -0.38, -0.18, -0.14, -0.31, 0.16, -0.29, 0.4, -0.12, 0.42, 0.1, 0.27, 0.17, 0.16, 0.2, 0.17, 0.32, 0.02, 0.4, -0.24, 0.35], true));
  for (const paint of [[-0.27, 0.05], [-0.17, -0.13], [0.04, -0.18], [0.24, -0.08]]) pen.dot(paint[0], paint[1], 0.055);
  pen.stroke(arc(-0.06, 0.2, 0.075, 0.055, 0, 2 * pi), 0.03, 0.03);
  pen.stroke(points([-0.02, 0.17, 0.24, -0.2, 0.44, -0.48]), 0.1, 0.1);
});

emblem("nature", -0.5, (pen) => { // a leaf, which leans to the other side than the quill and the kite
  pen.body(curve([0, -0.52, 0.17, -0.3, 0.23, -0.05, 0.14, 0.17, 0, 0.29, -0.14, 0.17, -0.23, -0.05, -0.17, -0.3], true));
  pen.solid(curve([0, -0.52, 0.17, -0.3, 0.23, -0.05, 0.14, 0.17, 0, 0.29, 0.01, 0], true));
  for (let k = 0; k <= 2; k++) { // its veins, black on the white half and white on the black one
    const low = 0.18 - k * 0.17, high = 0.05 - k * 0.16, out = 0.15 - k * 0.02;
    pen.stroke(points([0, low, -out, high]), 0.025, 0.025);
    pen.stroke(points([0.02, low, out, high]), 0.03, 0.03, 0.03, 255);
  }
  pen.stroke(curve([0, -0.45, 0, 0, 0, 0.3, -0.05, 0.52]), 0.02, 0.045);
});

emblem("science", 0, (pen) => { // a flask
  pen.body(curve([-0.075, -0.42, -0.075, -0.12, -0.24, 0.02, -0.31, 0.2, -0.22, 0.41, 0, 0.49, 0.22, 0.41, 0.31, 0.2, 0.24, 0.02, 0.075, -0.12, 0.075, -0.42]));
  pen.solid(curve([-0.3, 0.17, -0.15, 0.21, 0, 0.16, 0.15, 0.13, 0.3, 0.17, 0.22, 0.41, 0, 0.49, -0.22, 0.41], true));
  pen.stroke(points([-0.13, -0.45, 0, -0.45, 0.13, -0.45]), 0.06, 0.07);
  pen.dot(-0.08, 0.3, 0.035, 255);
  pen.dot(0.06, 0.24, 0.024, 255);
  pen.dot(0.02, 0.04, 0.03);
});

emblem("technology", 0, (pen) => { // a cogwheel
  const wheel = [];
  for (let k = 0; k <= 7; k++) {
    for (const corner of [[-0.31, 0.33], [-0.19, 0.46], [0.19, 0.46], [0.31, 0.33]]) {
      const a = k * pi / 4 + corner[0];
      wheel.push([cos(a) * corner[1], sin(a) * corner[1]]);
    }
  }
  pen.body(wheel);
  const shadow = [...arc(0, 0, 0.24, 0.24, -1.1, 2), ...arc(0, 0, 0.31, 0.31, 2, -1.1)];
  pen.solid(shadow);
  pen.body(circle(0, 0, 0.13));
});

emblem("thought", 0, (pen) => { // a candle
  pen.body(points([-0.085, 0.34, -0.085, -0.12, 0.085, -0.12, 0.085, 0.34]));
  pen.solid(points([0.03, 0.34, 0.03, -0.12, 0.085, -0.12, 0.085, 0.34]));
  pen.line(0, -0.12, 0, -0.2);
  pen.body(curve([0, -0.52, 0.085, -0.32, 0.055, -0.2, 0, -0.17, -0.055, -0.2, -0.085, -0.32], true));
  pen.body(curve([-0.31, 0.32, 0, 0.36, 0.31, 0.32, 0.2, 0.46, 0, 0.49, -0.2, 0.46], true));
  pen.stroke(arc(0.35, 0.36, 0.075, 0.075, -2.4, 2.2), 0.03, 0.045);
  for (const side of BOTH) {
    pen.line(side * 0.17, -0.34, side * 0.27, -0.36);
    pen.line(side * 0.15, -0.46, side * 0.22, -0.54);
  }
});

emblem("society", 0, (pen) => { // a pair of scales
  pen.stroke(points([0, -0.44, 0, 0, 0, 0.44]), 0.04, 0.06, 0.06);
  pen.stroke(curve([-0.38, -0.28, -0.2, -0.36, 0, -0.33, 0.2, -0.36, 0.38, -0.28]), 0.025, 0.055);
  pen.dot(0, -0.47, 0.045);
  pen.stroke(points([-0.2, 0.47, 0, 0.45, 0.2, 0.47]), 0.06, 0.08);
  for (const side of BOTH) {
    const x = side * 0.36;
    pen.line(x, -0.28, x - 0.15, 0.1);
    pen.line(x, -0.28, x + 0.15, 0.1);
    pen.solid(curve([x - 0.18, 0.09, x + 0.18, 0.09, x + 0.1, 0.19, x - 0.1, 0.19]));
  }
});

emblem("western", 0, (pen) => { // a horseshoe
  const shoe = curve([-0.2, 0.46, -0.31, 0.22, -0.37, -0.08, -0.25, -0.38, 0, -0.48, 0.25, -0.38, 0.37, -0.08, 0.31, 0.22, 0.2, 0.46]);
  shoe.push(...curve([0.08, 0.42, 0.17, 0.18, 0.21, -0.06, 0.14, -0.25, 0, -0.32, -0.14, -0.25, -0.21, -0.06, -0.17, 0.18, -0.08, 0.42]));
  pen.body(shoe);
  for (const side of BOTH) {
    for (const nail of [[0.2, 0.3], [0.27, 0.08], [0.27, -0.15], [0.15, -0.34]]) pen.dot(side * nail[0], nail[1], 0.03);
  }
});
