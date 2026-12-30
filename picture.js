// Puts a chart and its letters together as a picture.
import { draw, mostBooks } from "./core.js";
import { sheetOf } from "./lists.js";

const ADDRESS = "wesleysmyth.github.io/portolan.koplugin";
export const PAPERS = { // name, paper, ink, the year on the title plate
  parchment: ["Parchment", [243, 231, 203], [44, 29, 18], "#9d2c1f"], white: ["White", [255, 255, 255], [0, 0, 0], "#000"], night: ["Night", [18, 32, 45], [236, 225, 196], "#e39a7f"],
};
const BLACK = ["Black", [0, 0, 0], [255, 255, 255], "#fff"], LEAST_STRIP = 14;
const font = (px, style) => `${style === "title" ? 700 : 400} ${px}px Chart, "Noto Serif CJK SC", Georgia, serif`; // Chart only has italics. To ask for them would also lean over the letters of every script that has none, like Chinese
const widths = new Map(), ruler = document.createElement("canvas").getContext("2d");
function measure(text, px, style) { // letters grow evenly, so one measurement does for all sizes
  const key = style + text;
  if (!widths.has(key)) { ruler.font = font(100, style); widths.set(key, ruler.measureText(text).width / 100); }
  return widths.get(key) * px;
}

export async function fontsFor({ year, books }) { // each font comes in two files, and the second one only for the letters that need it
  const all = books.map((b) => b.title + b.author).join("") + year + ADDRESS + "·…";
  try { await Promise.all([document.fonts.load(font(20, "name"), all), document.fonts.load(font(20, "title"), all)]); } catch { /* then the chart gets another serif */ }
}

// Some browsers never show a page what it has painted, so that nobody can recognise the device by it. A picture saved there would be blank. Slight noise is fine.
export function readable() {
  const ctx = Object.assign(document.createElement("canvas"), { width: 16, height: 1 }).getContext("2d");
  ctx.fillRect(0, 0, 8, 1);
  return ctx.getImageData(0, 0, 16, 1).data.every((v, i) => i % 4 < 3 || v > 127 === i < 32); // the left half is painted, the right half is empty
}

// panel: the picture is for a small screen without colours. Returns how many books, counted from the last, had room.
export function paint(canvas, { year, books, days = null, together = false, route = false, kinds = false }, w, h, paper, credit, panel = false) {
  const strip = credit ? Math.max(LEAST_STRIP, Math.round(Math.sqrt(w * h) * 0.0165)) : 0, shown = books.slice(-mostBooks(w, h)), [, back, front, red] = !panel ? PAPERS[paper] : paper === "night" ? BLACK : PAPERS.white;
  const map = draw(sheetOf(year, shown, shown.length === books.length ? days : null, together, route, kinds), w, h - strip, measure);
  const picture = new ImageData(w, h - strip), to = new Uint32Array(picture.data.buffer), tones = new Uint32Array(256), bytes = new Uint8Array(tones.buffer);
  for (let v = 0; v < 256; v++) { for (let c = 0; c < 3; c++) bytes[v * 4 + c] = front[c] + (back[c] - front[c]) * v / 255; bytes[v * 4 + 3] = 255; }
  for (let i = 0; i < to.length; i++) to[i] = tones[map.px[i]];
  canvas.width = w; canvas.height = h;
  const ctx = canvas.getContext("2d");
  ctx.fillStyle = `rgb(${back})`; ctx.fillRect(0, 0, w, h);
  ctx.putImageData(picture, 0, 0);
  ctx.textAlign = "center";
  for (const t of map.texts) { ctx.fillStyle = t.style === "title" ? red : `rgb(${front})`; ctx.font = font(t.px, t.style); ctx.fillText(t.text, t.x, t.y + t.px * 0.8); }
  if (strip) { ctx.fillStyle = `rgb(${front})`; ctx.font = font(strip * 0.78, "name"); ctx.fillText(ADDRESS, w / 2, h - strip * 0.62); }
  canvas.setAttribute("aria-label", `A sea chart of the books read in ${year}: ` + shown.map((b) => b.title).join(", "));
  return shown.length;
}
