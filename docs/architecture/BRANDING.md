# Ani — Brand and Design System

## The mark

A leaning, mitered **A** with a yuzu crossbar. The letterform is stroked, not
filled, so the counter stays open and the diagonal reads as motion; the whole
mark leans 2% to the right so it never sits like a static type specimen. The
crossbar is the only colour in the mark and it overshoots the right leg
slightly, which keeps the symbol from looking like a stock geometric monogram.

Design rules the mark follows:

- No text in the icon; the symbol carries the name.
- No play triangle and no rounded-square frame — the platform supplies the
  squircle.
- One accent only. Bone artwork on ink; yuzu crossbar.
- Legible at 24 px (the legs stay separated down to the 29 pt watch glyph).

## Palette

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `aniCanvas` | `#08090C` | `#F5F3EC` | Page background |
| `aniSurface` | `#12141A` | `#FFFFFF` | Cards, rows, controls |
| `aniSurfaceRaised` | `#1B1F27` | `#ECE9E0` | Chips, skeletons |
| `aniHairline` | `#252A34` | `#DED9CC` | 0.5 pt separators |
| `aniInk` | `#F2F3EE` | `#111318` | Primary text |
| `aniAccent` (yuzu) | `#C8FF4D` | `#C8FF4D` | Single accent |
| `aniOnAccent` | `#0A0C08` | `#0A0C08` | Text on yuzu |

Yuzu is a fill colour only: text on it is always ink, which keeps contrast
above 12:1. Nothing else in the interface is coloured — states are expressed
with weight, surface and hairlines instead of competing hues.

## Type

System fonts at Dynamic Type text styles (`AniType.*`): `display` for the
featured title, `title` for section headers, `headline`, `body` for synopsis,
`caption` for metadata, `label` (rounded, semibold) for eyebrows, chips and
score badges, `mono` for air times. No custom typeface: it keeps Dynamic Type,
VoiceOver pronunciation and every locale correct for free.

## Space and shape

- Gutter 20 pt, rail spacing 12 pt, section spacing 34 pt.
- Poster corner 12 pt; panels 12–16 pt; chips are capsules.
- One border weight (0.5 pt hairline) and one accent border for the
  watched/selected state.
- Rails scroll horizontally with edge padding equal to the gutter, so artwork
  bleeds off-screen instead of ending in a box.

## Components (`Ani/DesignSystem/DesignSystem.swift`)

`AnimeCard` — poster, score badge, title, metadata.
`HeroFeature` — 16:9 banner fading into the canvas, eyebrow, title, facts,
synopsis, single Watch action.
`BannerImage` — aspect-driven artwork (height comes from the ratio, never from
its content).
`RailSection`, `SectionHeader`, `MediaRow`, `MetaChip`, `ProgressBar`,
`StatusView` (loading / empty / failure with retry), `EpisodeCell` in the
details feature.

## Icon pipeline

`AniOS/tools/generate_brand_assets.swift` draws every asset with CoreGraphics —
no external design tools, fully reproducible:

```sh
swift AniOS/tools/generate_brand_assets.swift
```

| Output | Location | Notes |
| --- | --- | --- |
| iOS / iPadOS 1024 | `AniOS/Resources/Assets.xcassets/AppIcon.appiconset/` | Full-bleed square, no alpha |
| macOS 16–1024 | `AniOS/Branding/macos/` | Squircle with 8.5% margin, `Contents.json` per size |
| tvOS 1280×768 + layered @2x/@1x | `AniOS/Branding/tvos/` | 16:9 art kit |
| watchOS marketing + all sizes | `AniOS/Branding/watchos/` | Full-bleed circle crop safe |
| Android mipmaps 48–192 | `AniOS/Branding/android/mipmap-*` | Legacy square |
| Android adaptive foreground | `AniOS/Branding/android/adaptive` | Transparent, 66% safe zone |
| Masters | `AniOS/Branding/master/` | 1024 dark + light |
| Preview sheet | `AniOS/Branding/preview/ani-icon-preview.png` | Size ramp on light and dark |

The preview sheet is regenerated with the same command and is the reference for
review; the per-platform folders are ready for the targets that exist today
(iOS) and for the macOS/tvOS/watchOS targets when they are added.

## Motion and accessibility

- Transitions use `.snappy` on state changes, 0.2–0.25 s; nothing animates
  indefinitely except the system progress indicator.
- Every interactive element has a label; artwork is `.accessibilityHidden`
  and the card carries a composed label (`title. metadata`).
- Section headers carry `.isHeader`; score badges are read as part of the card
  label rather than as separate text.
- Reduced Motion: no custom animation runs when the system asks for reduced
  motion beyond standard navigation transitions.
