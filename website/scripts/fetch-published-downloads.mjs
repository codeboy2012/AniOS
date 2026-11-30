#!/usr/bin/env node
/**
 * Restore the versioned IPA/DMG files from the currently published site before
 * a statistics-only Pages deployment.
 *
 * A new GitHub Pages deployment replaces the whole site. Download files are
 * intentionally ignored by Git, so a scheduled refresh can only preserve them
 * by reading the previous deployment. This script fails closed: if any file
 * cannot be restored, the surrounding workflow stops before deploying.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const ORIGIN = (process.env.SITE_ORIGIN || "https://codeboy2012.github.io/AniOS").replace(/\/$/, "");
const releasesFile = path.join(ROOT, "src", "data", "releases.json");
const downloadsDir = path.join(ROOT, "public", "downloads");

if (!fs.existsSync(releasesFile)) {
  console.error(`✗ Missing ${releasesFile}; cannot know which downloads to restore.`);
  process.exit(1);
}

const releases = JSON.parse(fs.readFileSync(releasesFile, "utf8")).releases ?? [];
const names = new Set();
for (const release of releases) {
  for (const file of [release.ipa, release.dmg]) {
    if (file?.name) names.add(file.name);
  }
}

if (names.size === 0) {
  console.error("✗ No IPA or DMG names are recorded in releases.json.");
  process.exit(1);
}

fs.mkdirSync(downloadsDir, { recursive: true });

for (const name of names) {
  if (path.basename(name) !== name) {
    console.error(`✗ Refusing a download name with path components: ${name}`);
    process.exit(1);
  }
  const target = path.join(downloadsDir, name);
  if (fs.existsSync(target) && fs.statSync(target).size > 0) {
    console.log(`• Keeping the local ${name}`);
    continue;
  }
  const url = `${ORIGIN}/downloads/${encodeURIComponent(name)}`;
  const response = await fetch(url, { cache: "no-store", redirect: "follow" });
  if (!response.ok) {
    console.error(
      `✗ Could not restore ${name} from ${url} (HTTP ${response.status}). ` +
        "A published site with both current channels is required before a stats-only deployment.",
    );
    process.exit(1);
  }
  const bytes = Buffer.from(await response.arrayBuffer());
  if (bytes.length === 0) {
    console.error(`✗ ${url} returned an empty file.`);
    process.exit(1);
  }
  fs.writeFileSync(target, bytes);
  console.log(`✓ Restored ${name} (${bytes.length.toLocaleString("en-US")} bytes)`);
}

console.log(`✓ ${names.size} download file${names.size === 1 ? "" : "s"} ready for validation.`);
