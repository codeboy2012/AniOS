#!/usr/bin/env node
/**
 * Validates both published manifests, the release data and every current IPA.
 *
 *   node scripts/validate-source.mjs
 *   SITE_ORIGIN=https://example.com node scripts/validate-source.mjs
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { checkSource } from "./lib/validate.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const origin = (process.env.SITE_ORIGIN || "https://codeboy2012.github.io/AniOS").replace(/\/$/, "");
const read = (file) => {
  if (!fs.existsSync(file)) {
    console.error(`✗ Missing ${file}`);
    process.exit(1);
  }
  return JSON.parse(fs.readFileSync(file, "utf8"));
};

const alt = read(path.join(root, "public", "apps.json"));
const side = read(path.join(root, "public", "apps-sidestore.json"));
const release = read(path.join(root, "src", "data", "releases.json"));

const errors = await checkSource({ alt, side, release, origin, requireAllChannels: true });

if (errors.length > 0) {
  console.error(`✗ ${errors.length} validation error${errors.length === 1 ? "" : "s"}:`);
  for (const error of errors) console.error(`  - ${error}`);
  process.exit(1);
}

const newest = (channel) =>
  release.releases
    .filter((item) => item.channel === channel)
    .sort((a, b) => Date.parse(b.date) - Date.parse(a.date) || b.build.localeCompare(a.build))[0];

console.log("✓ Manifests match both schemas");
console.log("✓ Two independent apps: stable and pre-release");
for (const channel of ["stable", "beta"]) {
  const item = newest(channel);
  console.log(
    `✓ ${channel.padEnd(6)}: ${item.bundleId} · ${item.version} (${item.build}) · iOS ${item.minOS}+`,
  );
  console.log(`  ${item.ipa.name}: ${item.ipa.size.toLocaleString("en-US")} bytes`);
  console.log(`  SHA-256 ${item.ipa.sha256} verified against the file`);
}
console.log(`✓ Source URLs use ${origin}`);
