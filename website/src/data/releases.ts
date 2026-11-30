import releaseData from "./releases.json";

export type Channel = "stable" | "beta";

export interface ReleaseAsset {
  name: string;
  size: number;
  sha256: string;
  downloadURL: string;
}

export interface Release {
  version: string;
  build: string;
  date: string;
  channel: Channel;
  channelLabel: "Stable" | "Pre-Release";
  name: string;
  summary: string;
  bundleId: string;
  minOS: string;
  signed: boolean;
  status: string;
  ipa: ReleaseAsset;
  dmg?: ReleaseAsset;
  notes: string[];
}

interface ChannelSummary {
  version: string;
  build: string;
  bundleId: string;
  name: string;
}

interface ReleaseData {
  generatedAt: string;
  channels: Partial<Record<Channel, ChannelSummary>>;
  releases: Release[];
}

const data = releaseData as unknown as ReleaseData;

export const releaseInfo = data;
export const generatedAt = data.generatedAt;
export const channels = data.channels;

export const allReleases: Release[] = [...data.releases].sort(
  (a, b) => Date.parse(b.date) - Date.parse(a.date) || b.build.localeCompare(a.build),
);

export const releasesFor = (channel: Channel): Release[] =>
  allReleases.filter((release) => release.channel === channel);

export const latestFor = (channel: Channel): Release | undefined => releasesFor(channel)[0];

export const stableReleases = releasesFor("stable");
export const betaReleases = releasesFor("beta");
export const stable = stableReleases[0];
export const beta = betaReleases[0];

export const channelName = (channel: Channel): string =>
  channel === "stable" ? "AniOS Stable" : "AniOS Pre-Release";

export const channelDescription = (channel: Channel): string =>
  channel === "stable"
    ? "The recommended build for everyday use. Only verified stable releases reach this channel."
    : "Beta, development and release-candidate builds for testing. Expect bugs and unfinished features.";
