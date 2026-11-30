# Authentication and accounts

Status: **no third-party sign-in is possible; AniOS ships an explicit
account-unavailable state.**

## 1. What Ani.pm publishes

The official developer documentation (<https://ani.pm/developers>) describes:

- an open catalogue API under `/api/partner/v1` that needs **no key** for public
  reads;
- a player embed under `/embed/ani/{anilistId}` that needs **no account**;
- optional application keys for server-side use;
- an authenticated surface for the **application developer**, not the viewer.

Three sentences in that documentation decide this feature:

> “The embed reads no ani.pm account.”

> “No viewer data crosses between your page and ani.pm.”

> App keys are for your server; secret keys must never be shipped in a client.

There is no OAuth authorisation endpoint, no device-code flow, no token or
refresh endpoint, no logout/revocation endpoint, and no viewer profile endpoint.
The paths that do require authentication (`/me`, `/usage`, `/analytics*`) return
the **developer’s** usage of their own application key. They are not a viewer
account and cannot be reached safely from an app on someone’s device.

## 2. Options considered

| Option | Verdict |
| --- | --- |
| OAuth / OIDC via the system browser | Not offered by Ani.pm. Nothing to integrate against. |
| Embedded web sign-in collecting Ani.pm credentials | Rejected: would be an undocumented password flow, and the docs say no viewer session crosses into the embed. |
| Reading website cookies from a `WKWebView` | Rejected: outside the documented API, brittle, and would expose credentials the service never intended a client to hold. |
| Developer app key shipped in the app | Rejected: the documentation forbids shipping a secret; it would also expose the developer’s analytics. |
| Local-only library | Adopted. |

## 3. What the app actually does

- **No account screen.** The former Settings → Account placeholder was removed
  in 2.2; an unavailable sign-in screen is not user control. About links to the
  selected host’s developer documentation instead.
- **No form.** There is no username/password field, no “Sign in” button, no
  hidden endpoint, and no cookie jar for Ani.pm.
- **No fake session.** Nothing in the UI claims to be signed in, and favourites
  or history are never described as synchronised.
- **Local data only.** Favourites, viewing history, resume points, search
  history and settings are JSON files under Application Support. The device can
  be labelled for the viewer’s own reference; that label is cosmetic and is
  never transmitted.
- **Export instead of sync.** Settings → Privacy/Advanced can export the library
  and settings as JSON through the system share sheet. The viewer moves the file
  themselves.
- **Clear paths.** “Clear all local data”, “Clear viewing history”, “Clear
  favourites”, “Clear search history” and “Reset all settings” are real actions,
  each behind a confirmation unless the viewer turned confirmations off.

## 4. Security properties

- No credential, token or cookie is stored, logged or transmitted, because the
  app never obtains one.
- Diagnostics record method, path, status, byte count and duration only, never a
  query string or a full page URL. Titles are redacted when that preference is
  on.
- The player web view is restricted to Ani.pm frame hosts plus the selected
  host; non-Ani.pm navigation is either asked about or opened in the system
  browser according to the viewer’s policy.
- No analytics SDK, no telemetry, no third-party dependency.

## 5. If Ani.pm adds viewer accounts

The app is structured so this can be added without touching screens:

1. A `SessionStore` would own tokens in the Keychain (never `UserDefaults`).
2. `DomainConfiguration` would gain the authorisation and token paths so a
   domain switch moves them with everything else.
3. `AccountView` would render signed-in/signed-out states and the current error,
   replacing the unavailable state.
4. Library writes would gain an optional remote merge, still keeping the local
   file as the source of truth when offline.

Until the service documents such a flow, none of that is implemented, and the
UI does not pretend otherwise.
