import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import Ajv from "ajv";

const here = path.dirname(fileURLToPath(import.meta.url));
const schemaDir = path.join(here, "..", "schema");
const ajv = new Ajv({ allErrors: true, strict: false });

const altSchema = JSON.parse(fs.readFileSync(path.join(schemaDir, "altstore-source.schema.json"), "utf8"));
const sideSchema = JSON.parse(fs.readFileSync(path.join(schemaDir, "sidestore-source.schema.json"), "utf8"));
const validateAlt = ajv.compile(altSchema);
const validateSide = ajv.compile(sideSchema);

export const CHANNEL_BUNDLES = {
  stable: "com.anipm.anios",
  beta: "com.anipm.anios.beta",
};

const sha256 = (file) =>
  new Promise((resolve, reject) => {
    const hash = crypto.createHash("sha256");
    fs.createReadStream(file)
      .on("data", (chunk) => hash.update(chunk))
      .on("error", reject)
      .on("end", () => resolve(hash.digest("hex")));
  });

const formatAjv = (validator) =>
  (validator.errors ?? [])
    .map((e) => `${e.instancePath || "/"} ${e.message}${e.params ? ` ${JSON.stringify(e.params)}` : ""}`)
    .join("; ");

const isIsoDate = (value) => typeof value === "string" && !Number.isNaN(Date.parse(value));
const latestFor = (releases, channel) =>
  releases
    .filter((r) => (r.channel ?? "stable") === channel)
    .sort((a, b) => Date.parse(b.date) - Date.parse(a.date) || b.build.localeCompare(a.build))[0];

/**
 * Validates the generated manifests against their schemas and the release data
 * they describe. Returns an array of human-readable errors; an empty array
 * means the files are safe to publish.
 */
export async function checkSource({
  alt,
  side,
  release,
  origin,
  ipaPath,
  requireAllChannels = false,
}) {
  const errors = [];

  if (!validateAlt(alt)) errors.push(`AltStore schema: ${formatAjv(validateAlt)}`);
  if (!validateSide(side)) errors.push(`SideStore schema: ${formatAjv(validateSide)}`);

  if (!release || !Array.isArray(release.releases) || release.releases.length === 0) {
    errors.push("Release data has no releases");
    return errors;
  }

  const releases = release.releases;
  const channels = ["stable", "beta"].filter((channel) => latestFor(releases, channel));
  if (requireAllChannels) {
    for (const channel of ["stable", "beta"]) {
      if (!channels.includes(channel)) errors.push(`Release data has no ${channel} channel`);
    }
  }

  const expectedApps = new Set(channels.map((channel) => CHANNEL_BUNDLES[channel]));
  const altApps = alt?.apps ?? [];
  const sideApps = side?.apps ?? [];
  const altBundles = altApps.map((a) => a.bundleIdentifier);
  const sideBundles = sideApps.map((a) => a.bundleIdentifier);

  if (new Set(altBundles).size !== altBundles.length) errors.push("AltStore manifest repeats a bundle identifier");
  if (new Set(sideBundles).size !== sideBundles.length) errors.push("SideStore manifest repeats a bundle identifier");
  for (const bundle of expectedApps) {
    if (!altBundles.includes(bundle)) errors.push(`AltStore manifest is missing ${bundle}`);
    if (!sideBundles.includes(bundle)) errors.push(`SideStore manifest is missing ${bundle}`);
  }
  for (const bundle of altBundles) {
    if (!expectedApps.has(bundle)) errors.push(`AltStore manifest has an unexpected app ${bundle}`);
  }
  for (const bundle of sideBundles) {
    if (!expectedApps.has(bundle)) errors.push(`SideStore manifest has an unexpected app ${bundle}`);
  }
  if (alt?.identifier !== side?.identifier) errors.push("Source identifiers differ between manifests");
  if (!/^https:\/\//.test(alt?.iconURL ?? "")) errors.push("Source icon URL is not HTTPS");

  for (const name of altApps.map((a) => a.name)) {
    if (!name.trim()) errors.push("AltStore app has an empty name");
  }
  if (channels.length === 2) {
    const names = new Set(altApps.map((a) => a.name));
    if (names.size !== altApps.length) errors.push("Stable and pre-release apps must have distinct names");
  }

  for (const channel of channels) {
    const expectedBundle = CHANNEL_BUNDLES[channel];
    const latest = latestFor(releases, channel);
    if (latest.bundleId !== expectedBundle) {
      errors.push(`${channel} release has bundle ${latest.bundleId}, expected ${expectedBundle}`);
    }

    const altApp = altApps.find((a) => a.bundleIdentifier === expectedBundle);
    const sideApp = sideApps.find((a) => a.bundleIdentifier === expectedBundle);
    if (!altApp || !sideApp) continue;

    const history = releases
      .filter((r) => (r.channel ?? "stable") === channel)
      .sort((a, b) => Date.parse(b.date) - Date.parse(a.date) || b.build.localeCompare(a.build));

    const altVersion = altApp.versions?.[0];
    const sideVersion = sideApp.versions?.[0];
    if (!altVersion || !sideVersion) {
      errors.push(`${channel} app has no version entries`);
      continue;
    }

    if (altVersion.version !== latest.version) {
      errors.push(`${channel} AltStore version is ${altVersion.version}, expected ${latest.version}`);
    }
    if (altVersion.buildVersion !== latest.build) {
      errors.push(`${channel} AltStore buildVersion is ${altVersion.buildVersion}, expected ${latest.build}`);
    }
    if (sideVersion.version !== latest.version) {
      errors.push(`${channel} SideStore version is ${sideVersion.version}, expected ${latest.version}`);
    }
    for (const [label, version] of [
      ["AltStore", altVersion],
      ["SideStore", sideVersion],
    ]) {
      if (!isIsoDate(version.date)) errors.push(`${channel} ${label} date is not ISO-8601`);
      if (!Number.isInteger(version.size) || version.size <= 0) {
        errors.push(`${channel} ${label} size is not a positive integer`);
      }
      if (!version.downloadURL.startsWith(`${origin}/downloads/`)) {
        errors.push(`${channel} ${label} download URL is outside ${origin}`);
      }
      if (!version.downloadURL.endsWith(".ipa")) errors.push(`${channel} ${label} download URL does not end in .ipa`);
      if (!version.downloadURL.endsWith(latest.ipa.name)) {
        errors.push(`${channel} ${label} download URL does not name the release IPA`);
      }
      if (version.size !== latest.ipa.size) errors.push(`${channel} ${label} size does not match release data`);
    }
    if (latest.ipa.downloadURL !== altVersion.downloadURL) {
      errors.push(`${channel} release IPA URL differs from the AltStore manifest`);
    }
    if (release.channels?.[channel]?.version !== latest.version) {
      errors.push(`release.channels.${channel} does not equal the newest ${channel} version`);
    }
    if (release.channels?.[channel]?.build !== latest.build) {
      errors.push(`release.channels.${channel} does not equal the newest ${channel} build`);
    }

    const altPairs = altApp.versions.map((v) => `${v.version}+${v.buildVersion}`);
    const expectedPairs = history.map((r) => `${r.version}+${r.build}`);
    if (altPairs.join(",") !== expectedPairs.join(",")) {
      errors.push(`${channel} AltStore version history does not match the release history`);
    }
    if (new Set(altPairs).size !== altPairs.length) errors.push(`${channel} AltStore history repeats a version/build pair`);

    const sideVersions = sideApp.versions.map((v) => v.version);
    if (new Set(sideVersions).size !== sideVersions.length) {
      errors.push(`${channel} SideStore history repeats a version (its schema has no build number)`);
    }
    if (sideVersions.join(",") !== history.map((r) => r.version).join(",")) {
      errors.push(`${channel} SideStore version history does not match the release history`);
    }

    for (const version of altApp.versions) {
      const record = history.find((r) => r.version === version.version);
      if (record && version.date !== new Date(`${record.date}T12:00:00Z`).toISOString()) {
        errors.push(`${channel} AltStore date for ${version.version} does not match release data`);
      }
    }

    if (!/^https:\/\//.test(altApp.iconURL ?? "")) errors.push(`${channel} app icon URL is not HTTPS`);
    for (const shot of altApp.screenshots ?? []) {
      const image = typeof shot === "string" ? shot : shot.imageURL;
      if (!image.startsWith(`${origin}/`)) errors.push(`${channel} screenshot URL is outside ${origin}: ${image}`);
    }

    if (latest.dmg) {
      const dmgPath = path.join(here, "..", "..", "public", "downloads", latest.dmg.name);
      if (!fs.existsSync(dmgPath)) {
        errors.push(`${channel} DMG is missing at ${dmgPath}`);
      } else {
        if (fs.statSync(dmgPath).size !== latest.dmg.size) errors.push(`${channel} DMG size does not match release data`);
        if ((await sha256(dmgPath)) !== latest.dmg.sha256) errors.push(`${channel} DMG SHA-256 does not match release data`);
      }
    }

    // The latest artifact must exist and match both the checksum and byte size.
    const expectedPath = path.join(here, "..", "..", "public", "downloads", latest.ipa.name);
    const resolvedPath = ipaPath && path.basename(ipaPath) === latest.ipa.name ? ipaPath : expectedPath;
    if (!fs.existsSync(resolvedPath)) {
      errors.push(`${channel} IPA is missing at ${resolvedPath}`);
    } else {
      const stat = fs.statSync(resolvedPath);
      if (stat.size !== latest.ipa.size) {
        errors.push(`${channel} IPA size ${stat.size} does not match release data ${latest.ipa.size}`);
      }
      const digest = await sha256(resolvedPath);
      if (digest !== latest.ipa.sha256) {
        errors.push(`${channel} IPA SHA-256 ${digest} does not match release data ${latest.ipa.sha256}`);
      }
    }
  }

  return errors;
}

export { sha256 };
