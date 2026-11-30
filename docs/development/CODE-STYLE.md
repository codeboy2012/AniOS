# Code style

These rules describe the code that exists. Prefer matching a nearby file over
introducing a new pattern.

## Swift

- Types and protocols: `UpperCamelCase`; functions, properties and enum cases:
  `lowerCamelCase`.
- Name files after their primary declaration. A view model belongs beside its
  feature, not in a generic `Helpers` folder.
- Keep `App` for lifecycle and composition, `Core` for models, networking,
  services, settings, storage and utilities, `Features` for user-facing flows,
  and `DesignSystem` for shared visual primitives.
- Use `async`/`await` and structured concurrency. Do not add a third-party
  concurrency or networking library.
- Model API responses as typed `Codable` values. Do not pass raw dictionaries
  through feature code.
- Fail visibly and specifically: distinguish offline, no source, player error and
  timeout. Avoid a generic "something went wrong" where the app can know more.
- Keep platform differences at the app shell or a focused adapter. Do not spread
  `#if os(...)` through unrelated views.
- Do not create a second owner for playback, history or settings state.
- Add a unit test for pure logic and state transitions. Live integration tests
  remain opt-in.
- Four-space indentation, one declaration per file where practical, no
  unexplained abbreviations.

## TypeScript and Astro

- Components and layouts: `UpperCamelCase` files; route files follow Astro's
  lowercase route names.
- Data modules: lowercase, descriptive names (`site.ts`, `releases.ts`).
- Prefer typed helpers and `as const` for fixed site metadata.
- `src/data/releases.json` is the only release data source; pages must read the
  helpers, not hardcode versions.
- Keep design tokens in `src/styles/global.css`; avoid one-off colors and spacing
  when an existing token fits.
- Imports: Node built-ins, external packages, then local modules, separated by a
  blank line where the file already does so.
- Two-space indentation. Run `npm run check` and `npm run verify` for changes.

## Kotlin and Android (legacy v1.2)

Follow standard Kotlin and Android conventions: four-space indentation,
`UpperCamelCase` classes, `lowerCamelCase` members, resource names in
`snake_case`. Do not restructure the legacy project as part of an unrelated fix.

## Shell scripts

- Start with `#!/usr/bin/env bash` and `set -euo pipefail`.
- Resolve paths from the script location, not the caller's working directory.
- Quote variables; use arrays for argument lists.
- Validate channel and input values; exit non-zero with a clear message.
- Never default to destructive cleanup outside the project's own build output.
- Document prerequisites and outputs at the top of the script.
- Keep executable bits on scripts and use LF line endings.

## Documentation

- Write in plain language and state what was actually verified.
- Separate current behavior from future plans; label legacy projects.
- Use relative links between repository documents.
- Do not claim device, sideloader or deployment verification that did not happen.
- Keep one authoritative document per topic and link to it instead of copying.
- Markdown may keep intentional line breaks; trailing whitespace is otherwise
  removed by `.editorconfig`.

## Generated files

Do not hand-edit:

- `AniOS/AniOS.xcodeproj/project.pbxproj`;
- icon catalogues produced by the brand generators;
- `website/public/apps.json` and `apps-sidestore.json`;
- `website/public/downloads/`;
- build output, IPAs and DMGs.

Change the generator or source asset, then regenerate.
