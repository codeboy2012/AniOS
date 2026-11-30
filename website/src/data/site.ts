export const SITE = {
  name: "AniOS",
  tagline: "A native Ani.pm client for iPhone, iPad and Mac.",
  description:
    "AniOS is an independent, native SwiftUI client for Ani.pm: browse, search, keep a local library and watch in the official player. No account, no telemetry.",
  repo: "https://github.com/codeboy2012/AniOS",
  issues: "https://github.com/codeboy2012/AniOS/issues",
  license: "https://github.com/codeboy2012/AniOS/blob/main/LICENSE",
  developer: "codeboy2012",
  bundleID: "com.anipm.anios",
  minOS: "17.0",
  category: "entertainment",
} as const;

/// The origin every absolute URL is built from. Set SITE_ORIGIN when building
/// for a preview or a custom domain. The default is where the GitHub Pages
/// workflow publishes the site, and is documented as not yet live.
export const SITE_ORIGIN = (
  import.meta.env.SITE_ORIGIN ||
  process.env.SITE_ORIGIN ||
  "https://codeboy2012.github.io/AniOS"
).replace(/\/$/, "");

// A GitHub Pages project site includes /<repo> in its origin. Absolute URLs
// must keep that prefix; new URL("/x", SITE_ORIGIN) would discard it.
const parsedOrigin = new URL(SITE_ORIGIN);
export const SITE_BASE = parsedOrigin.pathname.replace(/\/$/, "");

export const url = (input: string): string =>
  `${parsedOrigin.origin}${SITE_BASE}${input.startsWith("/") ? input : `/${input}`}`;

export const NAV = [
  { href: "/features/", label: "Features" },
  { href: "/download/", label: "Download" },
  { href: "/platforms/", label: "Platforms" },
  { href: "/releases/", label: "Releases" },
  { href: "/stats/", label: "Stats" },
  { href: "/docs/", label: "Docs" },
] as const;

export type PlatformStatus = "available" | "beta" | "development" | "planned" | "not-supported" | "separate";

export interface Platform {
  id: string;
  name: string;
  symbol: string;
  status: PlatformStatus;
  statusLabel: string;
  summary: string;
  detail: string;
  action?: { label: string; href: string; kind?: "button" | "link" | "disabled" };
}

export const PLATFORMS: Platform[] = [
  {
    id: "iphone",
    name: "iPhone",
    symbol: "iphone",
    status: "available",
    statusLabel: "Available via sideloading",
    summary: "The full app, designed for one hand.",
    detail: "iOS 17 or later. Distributed as an unsigned IPA; AltStore, SideStore or LiveContainer signs it with your Apple ID.",
    action: { label: "Get the IPA", href: "/download/#ios" },
  },
  {
    id: "ipad",
    name: "iPad",
    symbol: "ipad",
    status: "available",
    statusLabel: "Available via sideloading",
    summary: "Top navigation, no sidebar, a real iPad layout.",
    detail: "Same universal build as iPhone. The section bar lives in the top navigation bar and each section keeps its own stack.",
    action: { label: "Get the IPA", href: "/download/#ios" },
  },
  {
    id: "mac",
    name: "macOS",
    symbol: "macbook",
    status: "available",
    statusLabel: "Available, unsigned",
    summary: "Universal 2, native window, no Catalyst.",
    detail: "A signed-and-notarised build needs a Developer ID. The published DMG is ad-hoc signed, so Gatekeeper asks for confirmation on first launch.",
    action: { label: "Download DMG", href: "/download/#macos" },
  },
  {
    id: "appletv",
    name: "Apple TV",
    symbol: "appletv",
    status: "separate",
    statusLabel: "Separate v1.2 app",
    summary: "The existing AniTV companion, not AniOS.",
    detail: "The repository's v1.2 tvOS app is a separate wrapper. Porting the AniOS shell to tvOS is future work and is not claimed here.",
  },
  {
    id: "android",
    name: "Android",
    symbol: "android",
    status: "separate",
    statusLabel: "Existing v1.2 wrapper",
    summary: "A web wrapper, not a native Android app.",
    detail: "The v1.2 APK is unsigned and built from the existing wrapper. AniOS is an Apple-platform project; this site does not present the wrapper as a native Android client.",
  },
  {
    id: "watch",
    name: "Apple Watch",
    symbol: "watch",
    status: "planned",
    statusLabel: "Planned",
    summary: "A companion for progress, not playback.",
    detail: "No watchOS target exists in the repository. Anything shown here would be a design exercise, so there is no download.",
  },
  {
    id: "androidtv",
    name: "Android TV",
    symbol: "tv",
    status: "development",
    statusLabel: "In development",
    summary: "A leanback client is not part of this milestone.",
    detail: "No Android TV module exists. The v1.2 wrapper is phone-shaped and is not advertised for television.",
  },
  {
    id: "wear",
    name: "Wear OS",
    symbol: "watch",
    status: "not-supported",
    statusLabel: "Not supported",
    summary: "No Wear OS target, no plans in this repository.",
    detail: "Playback on a watch would require a provider that exposes media streams; Ani.pm exposes an embed only.",
  },
];
