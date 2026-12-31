#!/usr/bin/env node
// Builds the repository index used by the "ps5repo" in-game mod.
//
// The BeamNG game client talks to api.beamng.com, which only serves the mod
// LISTING to logged-in (Steam/PSN/Xbox) sessions. The public mod pages on
// www.beamng.com however carry everything needed to browse the repository and
// the official download endpoint (s1/v4/download/mods/<id>/<version>/<file>)
// serves the original zip without a login. This script walks the public pages
// and writes one JSON file the game reads locally.
//
// Usage:  node build-repo-index.mjs [--limit N] [--concurrency 6] [--rate 400] [--out index/repo-index.json]
//         --limit N        only crawl N mods (for a quick test index)
//         --concurrency N parallel workers (all share one request rate)
//         --rate MS       minimum milliseconds between two requests (default 400)

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const args = Object.fromEntries(process.argv.slice(2).map((a, i, arr) => a.startsWith("--") ? [a.slice(2), arr[i + 1]?.startsWith("--") ? true : arr[i + 1]] : null).filter(Boolean));
const LIMIT = parseInt(args.limit || "0", 10);
const CONCURRENCY = parseInt(args.concurrency || "6", 10);
const OUT = path.resolve(args.out || path.join(here, "..", "index", "repo-index.json"));
const CACHE = path.join(here, "..", "index", ".cache");
const DEBUG_DIR = path.join(here, "..", "index", "_debug");
const UA = { "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36" };

// Forum resource categories = in-game repository category ids (ui/modules/repository/repository.js).
// CAT_URL: categories to crawl. 2 = the forum's parent "Vehicles" category, meant to
// cover Air/Props/Boats/Configurations; NOT yet verified that the parent listing
// includes the sub-categories (the forum blocked the crawler before that was tested).
// Each resource's real category is read from its own page, so a wrong hint is harmless.
const CATEGORIES = { 3: "Land", 4: "Air", 5: "Props", 6: "Boats", 14: "Configurations", 8: "Scenarios", 9: "Terrains, Levels, Maps", 10: "User Interface Apps", 13: "Sounds", 15: "License Plates", 7: "Mods of Mods", 12: "Skins" };
const NAME_TO_ID = Object.fromEntries(Object.entries(CATEGORIES).map(([k, v]) => [v, +k]));
const CAT_URL = { 2: "vehicles.2", 3: "land.3", 8: "scenarios.8", 9: "terrains-levels-maps.9", 10: "user-interface-apps.10", 13: "sounds.13", 15: "license-plates.15", 7: "mods-of-mods.7", 12: "skins.12" };

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
fs.mkdirSync(CACHE, { recursive: true });

// One request every RATE_MS ms for the whole run (all workers share it). The
// forum blocks an address for about an hour after a few hundred quick requests.
const RATE_MS = parseInt(args.rate || "400", 10);
let lastRequest = 0;
const throttle = async () => {
  const wait = lastRequest + RATE_MS - Date.now();
  if (wait > 0) await sleep(wait);
  lastRequest = Date.now();
};

async function get(url, tries = 4) {
  for (let i = 0; i < tries; i++) {
    await throttle();
    try {
      const r = await fetch(url, { headers: UA, redirect: "follow" });
      if (r.status === 429 || r.status >= 500) { await sleep(1500 * (i + 1)); continue; }
      return r;
    } catch (e) {
      await sleep(1000 * (i + 1));
    }
  }
  throw new Error("failed: " + url);
}

const strip = (s) => (s ?? "").replace(/<[^>]+>/g, "").replace(/&#0?39;/g, "'").replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/\s+/g, " ").trim();
const unescapeHtml = (s) => strip(s);

// ---------- phase 1: enumerate resources per category ----------
async function listCategory(catId) {
  const items = new Map();
  const base = `https://www.beamng.com/resources/categories/${CAT_URL[catId]}/`;
  const first = await (await get(base)).text();
  const total = parseInt(first.match(/Page 1 of (\d+)/)?.[1] ?? "1", 10);
  const pages = [first];
  await poolArr(Array.from({ length: total - 1 }, (_, i) => i + 2), CONCURRENCY, async (p) => {
    pages[p - 1] = await (await get(base + `?page=${p}`)).text();
  });
  for (const html of pages) {
    for (const m of html.matchAll(/<li class="resourceListItem[^"]*"[\s\S]*?<\/li>/g)) {
      const it = m[0];
      const id = it.match(/<li class="resourceListItem[^"]*" id="resource-(\d+)">/)?.[1];
      if (!id || items.has(id)) continue;
      // the title link; resources with a prefix have a prefix link first inside the <h3>
      const titleMatch = it.match(/<h3 class="title">[\s\S]*?<a\s+href="(resources\/(?!categories\/)[^"]+)">([^<]+)<\/a>/);
      if (!titleMatch) continue;
      items.set(id, {
        id: +id,
        // the forum needs the real page address (resources/<name>.<id>/), not just the number
        href: titleMatch[1],
        title: unescapeHtml(titleMatch[2]),
        tag: unescapeHtml(it.match(/<div class="tagLine">\s*([\s\S]*?)<\/div>/)?.[1]),
        author: unescapeHtml(it.match(/<a href="resources\/authors\/[^"]*">([^<]+)<\/a>/)?.[1]),
        prefix: unescapeHtml(it.match(/<span class="prefix[^"]*">([^<]+)<\/span>/)?.[1]),
        rating: parseFloat(it.match(/class="ratings" title="([\d.]+)"/)?.[1] ?? "0"),
        downloads: parseInt((it.match(/<dt>Downloads:<\/dt>\s*<dd>([\d,]+)/)?.[1] ?? "0").replace(/,/g, ""), 10),
        updated: parseInt(it.match(/class="resourceUpdated"[\s\S]*?data-time="(\d+)"/)?.[1] ?? "0", 10),
        updatedText: it.match(/class="resourceUpdated"[\s\S]*?DateTime" title="([^"]+)"/)?.[1],
        catHint: catId,
      });
    }
  }
  console.log(`  cat ${catId}: ${total} pages, ${items.size} resources`);
  return [...items.values()];
}

// ---------- phase 2: per-resource page + file name ----------
async function resolve(item) {
  const cacheFile = path.join(CACHE, `${item.id}.json`);
  if (fs.existsSync(cacheFile)) {
    try { const c = JSON.parse(fs.readFileSync(cacheFile, "utf8")); if (c.file || c.skip) return c; } catch {}
  }
  if (!item.href) throw new Error("no page link for resource " + item.id);
  const html = await (await get(`https://www.beamng.com/${item.href}`)).text();
  // A real resource page always carries a resource icon and an <h1> title. Anything
  // else (block page, error page) is a fetch failure: retry later, do not cache a skip.
  if (!/resourceIcon|resource_icons\//.test(html) || !/<h1>/.test(html)) {
    // keep one copy of the page for inspection (index/_debug, uploaded by the workflow)
    fs.mkdirSync(DEBUG_DIR, { recursive: true });
    if (fs.readdirSync(DEBUG_DIR).length < 3) fs.writeFileSync(path.join(DEBUG_DIR, `unexpected-${item.id}.html`), html);
    throw new Error("unexpected page for resource " + item.id + " (" + html.length + " bytes)");
  }
  fs.mkdirSync(DEBUG_DIR, { recursive: true });
  if (!fs.readdirSync(DEBUG_DIR).some((f) => f.startsWith("page-"))) fs.writeFileSync(path.join(DEBUG_DIR, `page-${item.id}.html`), html);
  const tagid = html.match(/Unique ID:<\/dt>\s*<dd[^>]*>([A-Z0-9]+)/)?.[1];
  const dl = html.match(/href="([^"]*\/download\?version=(\d+))"/);
  const ver = dl?.[2];
  const catName = unescapeHtml(html.match(/<a href="[^"]*resources\/categories\/[^"]*"[^>]*>([^<]+)<\/a>/)?.[1]);
  const author = item.author || unescapeHtml(html.match(/<dl class="author">[\s\S]*?<dd>\s*<a[^>]*>([^<]+)<\/a>/)?.[1]);
  const rec = {
    ...item,
    author,
    tagid: tagid || null,
    ver: ver || null,
    category: NAME_TO_ID[catName] ?? item.catHint,
    catName,
    downloads: parseInt((html.match(/Total Downloads:<\/dt>\s*<dd>([\d,]+)/)?.[1] ?? "0").replace(/,/g, ""), 10) || item.downloads,
    rating: parseFloat(html.match(/class="ratings" title="([\d.]+)"/)?.[1] ?? "0") || item.rating,
    version: unescapeHtml(html.match(/<h1>[\s\S]*?<span class="muted">([^<]+)<\/span>/)?.[1]),
    sizeText: html.match(/<small class="minorText">([\d.]+ [KMGT]B)/)?.[1] ?? "",
    thread: parseInt(html.match(/threads\/[^"]*?\.(\d+)\//)?.[1] ?? "0", 10),
    desc: unescapeHtml(html.match(/<meta name="description" content="([^"]*)"/)?.[1]),
  };
  if (tagid && ver) {
    await throttle();
    const h = await fetch(`https://www.beamng.com/${dl[1].replace(/&amp;/g, "&")}`, { method: "HEAD", headers: UA, redirect: "manual" });
    const loc = h.headers.get("location");
    rec.file = loc?.match(/\/mods\/[^?]*\/([^?/]+)/)?.[1] ?? null;
    rec.cdnPath = loc ? decodeURIComponent(loc.split(".com/")[1].split("?")[0]) : null;
  }
  rec.skip = !tagid || !ver || !rec.file;
  fs.writeFileSync(cacheFile, JSON.stringify(rec));
  return rec;
}

async function pool(items, n, fn) {
  let i = 0, done = 0;
  const workers = Array.from({ length: n }, async () => {
    while (i < items.length) {
      const idx = i++;
      try { await fn(items[idx]); } catch (e) { process.stdout.write(`\n  ! ${items[idx].id}: ${e.message}\n`); }
      done++;
      if (done % 25 === 0) process.stdout.write(`  resolved ${done}/${items.length}\r`);
    }
  });
  await Promise.all(workers);
  process.stdout.write("\n");
}

async function poolArr(arr, n, fn) {
  let i = 0;
  await Promise.all(Array.from({ length: n }, async () => {
    while (i < arr.length) { const idx = i++; await fn(arr[idx]); }
  }));
}

async function main() {
  const t0 = Date.now();
  console.log("phase 1: listing categories");
  const all = new Map();
  for (const cat of Object.keys(CAT_URL).map(Number)) {
    for (const it of await listCategory(cat)) if (!all.has(it.id)) all.set(it.id, it);
  }
  let items = [...all.values()];
  console.log(`  ${items.length} resources listed`);
  if (LIMIT) items = items.slice(0, LIMIT);
  console.log(`phase 2: resolving ${items.length} resources (concurrency ${CONCURRENCY})`);
  await pool(items, CONCURRENCY, async (it) => { await resolve(it); });
  const mods = items.map((it) => path.join(CACHE, `${it.id}.json`)).filter((f) => fs.existsSync(f)).map((f) => JSON.parse(fs.readFileSync(f, "utf8"))).filter((r) => !r.skip);
  const toUnix = (s) => { const t = Date.parse(s?.replace(/ at /, " ")); return isNaN(t) ? 0 : Math.floor(t / 1000); };
  const out = {
    built: new Date().toISOString().slice(0, 10),
    source: "www.beamng.com/resources (public mod pages)",
    mods: mods.map((r) => ({
      i: r.tagid, r: r.id, t: r.title, a: r.author, c: r.category, d: r.downloads, g: r.rating,
      p: r.prefix ?? "", v: r.version ?? "", s: r.sizeText, l: r.updated || toUnix(r.updatedText), m: r.desc || r.tag, h: r.thread,
      ver: r.ver, f: r.file,
    })).sort((a, b) => b.d - a.d),
  };
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, JSON.stringify(out));
  // the build date on its own, so the game can skip the download when it has this build already
  fs.writeFileSync(OUT + ".stamp", out.built + "\n");
  const mb = (fs.statSync(OUT).size / 1048576).toFixed(2);
  console.log(`done: ${out.mods.length} mods with repository ids -> ${OUT} (${mb} MB) in ${Math.round((Date.now() - t0) / 1000)}s`);
  const skipped = items.length - out.mods.length;
  if (skipped) console.log(`  ${skipped} listed resources have no in-game repository entry (skipped)`);
}

main().catch((e) => { console.error(e); process.exit(1); });
