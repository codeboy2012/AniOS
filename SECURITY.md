# Security policy

## Supported versions

| Channel | Version | Supported |
| --- | --- | --- |
| Stable | 2.0 | Yes |
| Pre-Release | 2.1 beta | Best effort while it is the current beta |
| Legacy iOS/Android/tvOS | 1.2 | No — preserved release, not actively maintained |

Only the current stable and current pre-release channels receive security
fixes. There is no App Store or TestFlight build.

## Reporting a vulnerability

**Do not open a public issue for a vulnerability.**

Use GitHub's private vulnerability reporting:

1. Open the repository's **Security** tab.
2. Choose **Report a vulnerability**.
3. Include affected channel and version/build, platform and OS version, a
   description of the impact, reproduction steps or a proof of concept, and any
   suggested fix.

If private reporting is unavailable, contact the maintainer through
[github.com/codeboy2012](https://github.com/codeboy2012) and ask for a private
channel **without disclosing the details**. Do not post the vulnerability in an
issue, pull request or discussion.

## What to expect

- Acknowledgement within seven days, when possible.
- An assessment of scope and severity.
- Coordinated disclosure after a fix is available, unless earlier disclosure is
  necessary to protect users.
- Credit in the release notes if you want it.

This is a volunteer project. These are targets, not a commercial service-level
agreement.

## Scope

In scope:

- the AniOS app for iOS, iPadOS and macOS;
- its handling of web content, embed URLs, navigation and local data;
- the website, release manifests and GitHub Actions workflows;
- credential, signing or release-integrity problems in the repository.

Out of scope:

- Ani.pm itself, its catalogue, player, ads or account system;
- AltStore, SideStore, LiveContainer and other third-party tools;
- piracy, DRM circumvention, or attempts to bypass provider access controls;
- issues that require a jailbroken device or a modified sideloader, unless the
  app itself introduces the weakness;
- social engineering and physical access attacks.

## Security model

AniOS has no account, no API key, no analytics and no third-party runtime SDK.
Favourites, history and settings stay on the device. The web view may navigate
its main frame only to allowed Ani.pm hosts; other navigation is cancelled and
offered to the user as an external Safari link. These properties are described
in [`docs/architecture/OVERVIEW.md`](docs/architecture/OVERVIEW.md) and
[`docs/architecture/AUTHENTICATION.md`](docs/architecture/AUTHENTICATION.md).

Every published IPA is unsigned. The sideloader signs it with the user's Apple
ID; this project never asks for, stores or transmits Apple ID credentials,
certificates or provisioning profiles.
