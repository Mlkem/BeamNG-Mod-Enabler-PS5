// Writes a small hand-made test index (mods whose repository data was resolved
// before the forum rate-limited the crawler). Used to test the in-game bridge
// without waiting for the full crawl. Usage: node make-test-index.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
const here = path.dirname(fileURLToPath(import.meta.url));
const mods = [
  { i: "MHWCXRY7O", r: 37306, t: "Skeleton Coast", a: "Murokmakto", c: 9, d: 164077, g: 5, p: "", v: "1.31", s: "755 MB", l: Date.UTC(2026, 2, 9) / 1000, m: "Very large desert map with multiple towns, lots of stuff to explore & BeamNGs longest highway", h: 98778, ver: "74519", f: "skeleton_coast_1_31.zip" },
  { i: "M6HC5J9SV", r: 40939, t: "West Coast USA - Street Circuits", a: "krpiiiii", c: 9, d: 7580, g: 0, p: "", v: "", s: "77 MB", l: 0, m: "Street circuits on the West Coast USA map", h: 0, ver: "76570", f: "tbd_wc_streetcircuits.zip" },
  { i: "M4RPC6EU7", r: 410, t: "Barstow Font", a: "Googlefluff", c: 12, d: 11542, g: 0, p: "", v: "", s: "1 MB", l: 0, m: "Alternative dashboard font for the Gavril Barstow", h: 0, ver: "830", f: "barstow_font_Googlefluff.zip" },
].map((m) => ({ ...m, l: Math.floor(m.l) }));
const out = { built: new Date().toISOString().slice(0, 10), source: "www.beamng.com/resources (public mod pages) - test index", mods };
const dst = path.join(here, "..", "src", "ps5repo", "ps5repo", "index.json");
fs.mkdirSync(path.dirname(dst), { recursive: true });
fs.writeFileSync(dst, JSON.stringify(out));
console.log("wrote", dst, mods.length, "mods");
