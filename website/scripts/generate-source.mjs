#!/usr/bin/env node
/**
 * Generates the AniOS source manifests and release data from a real IPA.
 *
 *   CHANNEL=stable IPA_PATH=../AniOS/dist/AniOS-2.0-unsigned.ipa \
 *   SITE_ORIGIN=https://example.com node scripts/generate-source.mjs
 *
 *   CHANNEL=beta IPA_PATH=../AniOS/dist/AniOS-2.1-beta-unsigned.ipa \
 *   ARTIFACTS_DIR=/tmp/release-assets node scripts/generate-source.mjs
 *
 * One source document lists two independent apps: AniOS (stable) and AniOS
 * Pre-Release (beta). Each run replaces only the entry for its channel and
 * keeps the other channel and its history. Files are staged, validated against
 * both schemas and the artifacts on disk, and only then moved into place.
 */
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { checkSource, sha256 } from "./lib/validate.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const origin = (process.env.SITE_ORIGIN || "https://codeboy2012.github.io/AniOS").replace(/\/$/, "");
const rawChannel = (process.env.CHANNEL || "stable").toLowerCase();
const CHANNEL = rawChannel === "prerelease" || rawChannel === "pre-release" ? "beta" : rawChannel;
if (!["stable", "beta"].includes(CHANNEL)) {
  console.error(`✗ Unknown CHANNEL '${rawChannel}' (expected stable or beta)`);
  process.exit(2);
}

const CHANNELS = {
  stable: {
    bundle: "com.anipm.anios",
    sourceName: "AniOS",
    displayName: "AniOS Stable",
    icon: "/icon-1024.png",
    tint: "#C8FF4D",
    subtitle: "Stable channel · recommended",
    description:
      "AniOS is a native SwiftUI client for Ani.pm: browse, search, keep a local library and watch in the player. No account, no analytics. This is the stable channel; the IPA is unsigned, so your sideloader signs it with your own Apple ID.",
    notes: [
      "Native SwiftUI shell with the AniOS ink, bone and yuzu palette.",
      "Universal iPhone and iPad layout, with top navigation on iPad.",
      "Player reliability, resume position and episode switching.",
    ],
  },
  beta: {
    bundle: "com.anipm.anios.beta",
    sourceName: "AniOS Pre-Release",
    displayName: "AniOS Beta",
    icon: "/icon-beta-1024.png",
    tint: "#FFB15B",
    subtitle: "Pre-release channel · may be unstable",
    description:
      "Pre-release AniOS builds for testing: beta, development and release-candidate work. This app uses com.anipm.anios.beta, installs alongside AniOS Stable and keeps separate settings and library data. It may contain bugs, unfinished features or regressions. The IPA is unsigned; your sideloader signs it with your own Apple ID.",
    notes: [
      "First pre-release build of the 2.1 development line.",
      "Separate beta packaging: distinct bundle identifier, display name and icon, so it can sit next to AniOS Stable.",
      "Shares the 2.0 native shell; testing channel only, so expect unfinished changes and bugs.",
      "No App Store or TestFlight channel exists.",
    ],
  },
};

const meta = CHANNELS[CHANNEL];
const expectedBundle = meta.bundle;
const ipaPath = path.resolve(
  process.env.IPA_PATH ||
    path.join(root, "..", "AniOS", "dist", CHANNEL === "beta" ? "AniOS-2.1-beta-unsigned.ipa" : "AniOS-2.0-unsigned.ipa"),
);
const dmgPath = process.env.DMG_PATH ? path.resolve(process.env.DMG_PATH) : null;
const artifactsDir = process.env.ARTIFACTS_DIR ? path.resolve(process.env.ARTIFACTS_DIR) : null;
const expectedVersion = (process.env.VERSION || "").replace(/^v/, "").split("-")[0] || null;
const expectedBuild = process.env.BUILD || null;

const fail = (message) => {
  console.error(`\n✗ ${message}\n`);
  process.exit(1);
};

if (!fs.existsSync(ipaPath)) fail(`IPA not found: ${ipaPath}\n  Build one with AniOS/tools/make_ipa.sh ${CHANNEL}`);

const entries = execFileSync("unzip", ["-Z1", ipaPath], { encoding: "utf8" })
  .split("\n")
  .filter(Boolean);
const payloadApps = [...new Set(entries.map((e) => e.match(/^Payload\/([^/]+\.app)\//)?.[1]).filter(Boolean))];
if (payloadApps.length !== 1) fail(`IPA must contain exactly one Payload/*.app (found ${payloadApps.length})`);
const plistEntry = `Payload/${payloadApps[0]}/Info.plist`;
if (!entries.includes(plistEntry)) fail(`Info.plist missing from ${payloadApps[0]}`);

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "anios-plist-"));
let info;
try {
  const plistPath = path.join(tmp, "Info.plist");
  fs.writeFileSync(plistPath, execFileSync("unzip", ["-p", ipaPath, plistEntry]));
  info = JSON.parse(execFileSync("plutil", ["-convert", "json", "-o", "-", plistPath], { encoding: "utf8" }));
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}

const version = String(info.CFBundleShortVersionString ?? "");
const build = String(info.CFBundleVersion ?? "");
const bundleId = String(info.CFBundleIdentifier ?? "");
const minOS = String(info.MinimumOSVersion ?? "17.0");
if (bundleId !== expectedBundle) {
  fail(`Bundle identifier is ${bundleId}, expected ${expectedBundle} for the ${CHANNEL} channel`);
}
if (!/^\d+(\.\d+){1,2}$/.test(version)) fail(`Invalid CFBundleShortVersionString: ${version}`);
if (!/^\d+$/.test(build)) fail(`Invalid CFBundleVersion: ${build}`);
if (expectedVersion && version !== expectedVersion) fail(`IPA version ${version} does not match requested ${expectedVersion}`);
if (expectedBuild && build !== expectedBuild) fail(`IPA build ${build} does not match requested ${expectedBuild}`);

const size = fs.statSync(ipaPath).size;
const digest = await sha256(ipaPath);
const ipaName = `AniOS-${version}${CHANNEL === "beta" ? "-beta" : ""}-unsigned.ipa`;
const downloads = path.join(root, "public", "downloads");
fs.mkdirSync(downloads, { recursive: true });
fs.copyFileSync(ipaPath, path.join(downloads, ipaName));

const releasesPath = path.join(root, "src", "data", "releases.json");
const previous = fs.existsSync(releasesPath)
  ? JSON.parse(fs.readFileSync(releasesPath, "utf8"))
  : { generatedAt: new Date().toISOString(), releases: [] };
if (!Array.isArray(previous.releases)) fail("Existing releases.json has no releases array");
const previousRelease = previous.releases.find((r) => r.channel === CHANNEL && r.version === version);

let notes;
if (process.env.RELEASE_NOTES_FILE && fs.existsSync(process.env.RELEASE_NOTES_FILE)) {
  const raw = fs.readFileSync(process.env.RELEASE_NOTES_FILE, "utf8").slice(0, 8000);
  notes = raw
    .split("\n")
    .map((line) => line.replace(/^#{1,6}\s*/, "").replace(/^[-*]\s+/, "").trim())
    .filter((line) => line.length > 2 && !/^full changelog/i.test(line))
    .slice(0, 20);
}
if (!notes || notes.length === 0) notes = previousRelease?.notes ?? meta.notes;

const date = (process.env.RELEASE_DATE || previousRelease?.date || new Date().toISOString()).slice(0, 10);
if (Number.isNaN(Date.parse(date))) fail(`Release date is not a valid date: ${date}`);
const downloadURL = `${origin}/downloads/${ipaName}`;

let dmg = null;
if (CHANNEL === "stable") {
  if (dmgPath && fs.existsSync(dmgPath)) {
    const dmgName = `Ani-${version}.dmg`;
    fs.copyFileSync(dmgPath, path.join(downloads, dmgName));
    dmg = {
      name: dmgName,
      size: fs.statSync(path.join(downloads, dmgName)).size,
      sha256: await sha256(path.join(downloads, dmgName)),
      downloadURL: `${origin}/downloads/${dmgName}`,
    };
  } else if (previousRelease?.dmg) {
    dmg = previousRelease.dmg;
  }
}

const release = {
  version,
  build,
  date,
  channel: CHANNEL,
  channelLabel: CHANNEL === "stable" ? "Stable" : "Pre-Release",
  name: CHANNEL === "stable" ? `AniOS ${version}` : `AniOS Pre-Release ${version}`,
  summary:
    previousRelease?.summary ??
    (CHANNEL === "stable"
      ? "The native Ani.pm client, rebuilt for iPhone, iPad and Mac."
      : "Pre-release builds for testing the next AniOS development line."),
  bundleId,
  minOS,
  signed: false,
  status: "verified",
  ipa: { name: ipaName, size, sha256: digest, downloadURL },
  ...(dmg ? { dmg } : {}),
  notes,
};

// Replace only this channel/version. Every other release, including the other
// channel, is kept exactly as it was.
const releases = [
  release,
  ...previous.releases.filter((r) => !(r.channel === CHANNEL && r.version === version)),
].sort((a, b) => Date.parse(b.date) - Date.parse(a.date) || b.version.localeCompare(a.version));

const byChannel = (channel) =>
  releases
    .filter((r) => (r.channel ?? "stable") === channel)
    .sort((a, b) => Date.parse(b.date) - Date.parse(a.date) || b.build.localeCompare(a.build));

const channelSummary = {};
for (const channel of ["stable", "beta"]) {
  const latest = byChannel(channel)[0];
  if (latest) {
    channelSummary[channel] = {
      version: latest.version,
      build: latest.build,
      bundleId: latest.bundleId,
      name: CHANNELS[channel].displayName,
    };
  }
}

// Copy the other channel's IPA supplied by CI (each deployment must contain
// both files because a new Pages deployment replaces the previous one).
if (artifactsDir && fs.existsSync(artifactsDir)) {
  for (const item of releases) {
    const assets = [item.ipa.name, ...(item.dmg ? [item.dmg.name] : [])];
    for (const name of assets) {
      const source = path.join(artifactsDir, name);
      if (fs.existsSync(source) && !fs.existsSync(path.join(downloads, name))) {
        fs.copyFileSync(source, path.join(downloads, name));
      }
    }
  }
}

const screenshots = [
  { imageURL: `${origin}/screenshots/iphone-home.png`, width: 1206, height: 2622 },
  { imageURL: `${origin}/screenshots/ipad-home.png`, width: 2388, height: 1668 },
];

const descriptionFor = (channel) => CHANNELS[channel].description;

const buildAltApp = (channel) => {
  const history = byChannel(channel);
  const latest = history[0];
  const versions = history.map((r) => ({
    version: r.version,
    buildVersion: r.build,
    date: new Date(`${r.date}T12:00:00Z`).toISOString(),
    localizedDescription: r.notes.join("\n\n"),
    downloadURL: r.ipa.downloadURL,
    size: r.ipa.size,
    minOSVersion: r.minOS,
  }));
  return {
    name: CHANNELS[channel].sourceName,
    bundleIdentifier: CHANNELS[channel].bundle,
    developerName: "codeboy2012",
    subtitle: CHANNELS[channel].subtitle,
    localizedDescription: descriptionFor(channel),
    iconURL: `${origin}${CHANNELS[channel].icon}`,
    tintColor: CHANNELS[channel].tint,
    category: "entertainment",
    screenshots,
    versions,
    version: latest.version,
    versionDate: versions[0].date,
    versionDescription: latest.notes.join("\n\n"),
    downloadURL: latest.ipa.downloadURL,
    size: latest.ipa.size,
  };
};

const buildSideApp = (channel) => {
  const history = byChannel(channel);
  return {
    name: CHANNELS[channel].sourceName,
    bundleIdentifier: CHANNELS[channel].bundle,
    developerName: "codeboy2012",
    subtitle: CHANNELS[channel].subtitle,
    localizedDescription: descriptionFor(channel),
    iconURL: `${origin}${CHANNELS[channel].icon}`,
    tintColor: CHANNELS[channel].tint,
    screenshotURLs: screenshots.map((s) => s.imageURL),
    versions: history.map((r) => ({
      version: r.version,
      date: new Date(`${r.date}T12:00:00Z`).toISOString(),
      localizedDescription: r.notes.join("\n\n"),
      downloadURL: r.ipa.downloadURL,
      size: r.ipa.size,
      minOSVersion: r.minOS,
    })),
  };
};

const appChannels = ["stable", "beta"].filter((channel) => byChannel(channel).length > 0);
const alt = {
  name: "AniOS",
  identifier: "com.anipm.anios.source",
  subtitle: "Stable and pre-release AniOS channels",
  description:
    "Two independent AniOS applications: AniOS Stable for everyday use and AniOS Pre-Release for testing. Both use separate bundle identifiers, install alongside each other and keep separate data. AniOS is an independent client for Ani.pm; builds are unsigned and signed by your sideloader with your own Apple ID.",
  iconURL: `${origin}/icon-1024.png`,
  headerURL: `${origin}/og.png`,
  website: `${origin}/`,
  tintColor: "#C8FF4D",
  nsfw: false,
  featuredApps: appChannels.map((channel) => CHANNELS[channel].bundle),
  news: [],
  apps: appChannels.map(buildAltApp),
};

const side = {
  name: "AniOS",
  identifier: alt.identifier,
  sourceURL: `${origin}/apps-sidestore.json`,
  apps: appChannels.map(buildSideApp),
};

const nextReleaseData = {
  generatedAt: new Date().toISOString(),
  channels: channelSummary,
  releases,
};

const errors = await checkSource({
  alt,
  side,
  release: nextReleaseData,
  origin,
  requireAllChannels: false,
});
if (errors.length > 0) fail(`Generated source failed validation; previous files kept.\n  - ${errors.join("\n  - ")}`);

const writeAtomic = (file, value) => {
  const temporary = `${file}.tmp-${process.pid}`;
  fs.writeFileSync(temporary, `${JSON.stringify(value, null, 2)}\n`);
  fs.renameSync(temporary, file);
};

writeAtomic(path.join(root, "public", "apps.json"), alt);
writeAtomic(path.join(root, "public", "apps-sidestore.json"), side);
writeAtomic(releasesPath, nextReleaseData);

console.log(`✓ ${CHANNEL} source generated and validated`);
console.log(`  App       : ${meta.displayName} ${version} (${build}) — ${bundleId}`);
console.log(`  IPA       : ${path.join(downloads, ipaName)}`);
console.log(`  Size      : ${size.toLocaleString("en-US")} bytes`);
console.log(`  SHA-256   : ${digest}`);
console.log(`  Apps      : ${appChannels.join(", ")}`);
console.log(`  Manifests : public/apps.json, public/apps-sidestore.json`);
if (dmg) console.log(`  DMG       : ${dmg.name} (${dmg.size.toLocaleString("en-US")} bytes)`);
