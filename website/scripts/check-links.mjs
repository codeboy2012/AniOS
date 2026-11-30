#!/usr/bin/env node
/**
 * Scans the built site for broken internal links and missing local assets.
 * External links are reported but not fetched; custom app schemes are ignored.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const dist = path.join(root, "dist");
const siteOrigin = (process.env.SITE_ORIGIN || "https://codeboy2012.github.io/AniOS").replace(/\/$/, "");
const siteBase = new URL(siteOrigin).pathname.replace(/\/$/, "");

if (!fs.existsSync(dist)) {
  console.error("✗ dist/ does not exist; run npm run build first");
  process.exit(1);
}

const files = [];
const walk = (dir) => {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full);
    else if (entry.name.endsWith(".html")) files.push(full);
  }
};
walk(dist);

const exists = (urlPath) => {
  let clean = decodeURIComponent(urlPath.split("?")[0].split("#")[0]);
  if (siteBase && (clean === siteBase || clean.startsWith(`${siteBase}/`))) {
    clean = clean.slice(siteBase.length) || "/";
  }
  const target = path.join(dist, clean);
  if (fs.existsSync(target)) {
    const stat = fs.statSync(target);
    if (stat.isDirectory()) return fs.existsSync(path.join(target, "index.html"));
    return true;
  }
  return fs.existsSync(path.join(target, "index.html"));
};

const broken = [];
const external = new Set();
let checked = 0;

for (const file of files) {
  const html = fs.readFileSync(file, "utf8");
  const page = `/${path.relative(dist, file).replace(/index\.html$/, "")}`;
  for (const match of html.matchAll(/\s(?:href|src)="([^"]+)"/g)) {
    const href = match[1].trim();
    if (!href || href.startsWith("#") || href.startsWith("mailto:") || href.startsWith("data:")) continue;
    if (/^[a-z][a-z0-9+.-]*:/i.test(href)) {
      if (!href.startsWith("http")) continue; // altstore://, sidestore://, livecontainer://
      external.add(href);
      continue;
    }
    if (href.startsWith("//")) continue;
    const resolved = href.startsWith("/") ? href : new URL(href, `https://local${page}`).pathname;
    checked += 1;
    if (!exists(resolved)) broken.push(`${page} → ${href}`);
  }
}

if (broken.length > 0) {
  console.error(`✗ ${broken.length} broken internal link${broken.length === 1 ? "" : "s"}:`);
  for (const item of broken) console.error(`  - ${item}`);
  process.exit(1);
}

console.log(`✓ ${checked} internal links and assets resolve across ${files.length} HTML pages`);
console.log(`  ${external.size} unique external links were not fetched`);
