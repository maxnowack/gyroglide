# 0013 – The Bridge updates itself with Sparkle

- Status: accepted
- Date: 2026-12-16

## Context

The Bridge is distributed outside the Mac App Store, as a notarized
`Gyroglide.dmg` on GitHub
(`0012-the-bridge-carries-and-installs-the-cad-plugins.md`). Without an
update mechanism a user stays on the version they downloaded, and since
the Bridge carries the CAD plugins, they stay on old plugins too. The user
asked for updates through Sparkle (`plans/BRIDGE_ONBOARDING.md`).

## Decision

- The Bridge embeds Sparkle 2 (Swift package
  `https://github.com/sparkle-project/Sparkle`, up to the next major
  version) and starts `SPUStandardUpdaterController` at launch. It checks
  once a day (`SUEnableAutomaticChecks`, `SUScheduledCheckInterval` in
  `bridge/Bridge-Info.plist`) and offers updates in Sparkle's standard
  window; the menu has **Check for Updates…**.
- The feed is `appcast.xml`, an asset of every GitHub release, read from
  `https://github.com/maxnowack/gyroglide/releases/latest/download/appcast.xml`.
  Each appcast names its own release and links the disk image of that
  tag.
- Updates are signed with an EdDSA key. The public half is
  `SUPublicEDKey` in `bridge/Bridge-Info.plist`; the private half lives in
  the login keychain of the release Mac under the Sparkle account
  `gyroglide`, with a backup in the user's 1Password. `scripts/release.sh`
  signs the disk image with Sparkle's `sign_update` and writes the
  appcast.
- Sparkle compares build numbers: the Bridge's `CURRENT_PROJECT_VERSION`
  is `MAJOR*10000 + MINOR*100 + PATCH` (1.2.0 → 10200), checked by the
  release script.

## Consequences

- A user gets new Bridges, and with them new plugins, without going back
  to GitHub; the Bridge offers the plugin update after it restarts.
- Losing the private key means existing Bridges can no longer verify an
  update; the backup exists for that.
- The Bridge reaches out to GitHub once a day. It sends nothing but the
  request (Sparkle's system profiling stays off), which `docs/PRIVACY.md`
  states.
- 1.0.0 and 1.1.0 have no Sparkle: their users download 1.2.0 once by
  hand.
