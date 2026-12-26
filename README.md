# HackDigest

Hacker News, in your language — a reader built for people who don't read
English comfortably enough to enjoy HN raw.

[![CI](https://github.com/turlamai-labs/hackdigest/actions/workflows/ci.yml/badge.svg)](https://github.com/turlamai-labs/hackdigest/actions/workflows/ci.yml) [![License](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)

**English** · [中文](README.zh-CN.md)

Hacker News is arguably the best tech front page on the internet — and for
hundreds of millions of developers, a wall of English. HackDigest tears that
wall down: every story, article TL;DR, and comment thread, translated and
digested on demand.

## Start here

All client features are free with your own model key; provider charges apply. Hosted translation is not open for purchase. Desktop previews for macOS, Windows and Linux on Glaze. All three platforms run the native transport by default (HTTP stays the explicit dev adapter) and the release pipeline runs a packaged native selftest on every platform; secret-storage parity is still pending (#2).

[Installation, first use, privacy, backup and recovery](docs/USER-GUIDE.md) · [简体中文](docs/USER-GUIDE.zh-CN.md)

## Download

Grab the latest build from
[Product page](https://hackdigest.jrtx.site/) — installers are served through `dl.jrtx.site`, with [GitHub Releases](https://github.com/turlamai-labs/hackdigest/releases/latest) as the fallback and the source of release notes —
every asset is built from source by GitHub CI and launch-smoke-tested on all
three platforms:

| Platform | Artifacts |
|---|---|
| macOS (Apple Silicon / Intel) | `hackdigest-<version>-macos-<arch>.dmg` + portable `.zip` (both architectures) |
| Linux (x64 / arm64) | `hackdigest-<version>-linux-<arch>`: `.tar.gz` + `.deb` + `.rpm` + `.AppImage` + `.flatpak` + portable `.zip` — every format on both architectures |
| Windows 10/11 (x64) | `hackdigest-<version>-windows-x64.msi` + portable `.zip` |

Every release includes one checked `SHA256SUMS` covering all versioned binaries and the Ed25519-signed `update-manifest.json`. Individual checksum sidecars remain CI artifacts; duplicate versionless installers are not published.

> The current release workflow requires Developer ID signing and notarization for tagged macOS releases. Older artifacts may be ad-hoc signed; consult the release's verification status. Windows MSI remains unsigned and may trigger SmartScreen. Verify the official download and checksum before running it; do not disable system-wide protections.

Translation and digests need an LLM API key — set one in Settings (GLM,
DeepSeek, Qwen, Kimi, OpenAI, or a local Ollama; all OpenAI-compatible).

Updates are built in as of v0.3.0: on startup the app fetches an
Ed25519-signed update manifest from GitHub Releases, and portable installs
on macOS and Windows swap themselves in place (with an automatic relaunch).
On Linux the app downloads the archive and reveals it in the file manager
for a hand extraction — the family rule for archive installs. Installer
channels (DMG / MSI / deb / rpm) point you at the Releases page instead:
the app cannot rewrite those without elevation.

## Keyboard-first

HN veterans get their muscle memory back: **j/k** move the selection,
**Enter/o** open, **s** bookmark, **t** translate the selected title,
**r** refresh, **1–6** switch feeds, **/** search. On a story page:
**←/u** back, **t** translate, **Shift+T** translate all comments,
**d** AI digest. Press **?** anytime for the cheat sheet.

## The three digests

1. **Story digest** — the linked article (often 5,000 words of English)
   condensed to a few paragraphs in your language.
2. **Thread digest** — the real gold of HN is the comments. A thread with
   800 replies becomes the top arguments on each side, who said what, and
   where the community landed.
3. **Daily digest** — this morning's front page as a two-minute read in your
   language, before you decide what's worth opening.

## Command line

`racket cli/main.rkt` is a small one-shot companion to the app for scripts
and agents. Every command prints one JSON object and exits 0 on success,
1 on failure, 2 on a usage error.

```sh
racket cli/main.rkt fetch --feed top --limit 30 --output stories.json
racket cli/main.rkt digest stories.json --lang en --top 10
racket cli/main.rkt operations
```

`fetch` reads a Hacker News feed (top / new / best / ask / show / job) and
writes the story list; `digest` turns such a file into a deterministic,
offline front-page summary (totals, top stories, most linked domains) in
English or Chinese. The model-written story, thread and daily digests need
an API key and stay in the app. The full table is in
[docs/AGENT-OPERATIONS.md](docs/AGENT-OPERATIONS.md).

## Current development scope

All client features use your own model provider key. Provider usage charges and rate limits apply. The product is focused on reliable native transport, private key storage, caching and recovery; no commercial hosted subscription, trial or desktop activation is in development. Legacy hosted settings can map to a custom endpoint without enabling paid access.

## Tech stack

**Glaze + React + TypeScript** — a Racket host (via
[Glaze](https://github.com/turlamai-labs/glaze)) serves the React frontend
in the platform webview. One repo: `backend/` + `apps/desktop/` +
`packages/core`. HackDigest is a content app — story pages, rich comment
trees, typeset text — and for content, the web rendering engine is the best
text engine available; the app shell, storage, LLM proxy, and update checks
live in the Racket backend.

- `packages/core` — pure TypeScript, runs everywhere: the HN API client
  (official Firebase API + Algolia search), BYOK presets for any
  OpenAI-compatible endpoint (GLM, DeepSeek, Qwen, Kimi, OpenAI, Claude …)
  so mainland users can plug in a domestically reachable API, and the
  storage/settings layer the components talk to.
- Frontend — React + Vite + zustand + Tailwind 4; progressively-loaded
  feeds and comment trees, light/dark. In-app it talks to the backend over
  the native GLZ1 message channel — no TCP port; `HACKDIGEST_TRANSPORT=http`
  remains the explicit dev adapter, and plain-browser dev keeps an IndexedDB
  fallback.
- Backend — Racket: SQLite storage (kv store, translations, HN item cache —
  a translated thread is never translated twice) plus settings/library data
  files. The translation/digest pipeline (prompt building, 30-title batches,
  comment self-healing bisection) runs here, so LLM API keys stay in the
  backend and never enter the webview; LLM calls stream through the backend
  proxy with retries and a 60-second timeout.
- Network — HN data comes straight from the official
  [Hacker News API](https://github.com/HackerNews/API) and Algolia search —
  no scraping.
- Updates — the backend fetches the Ed25519-signed update manifest on
  startup, verifies the artifact against the signed feed, and swaps
  portable installs in place on macOS and Windows; Linux installs get the
  downloaded archive revealed, and installer-based installs (DMG / MSI)
  are pointed at the release page.

## Repo layout

```
hackdigest/
├── backend/          Racket host on Glaze: storage, LLM proxy, app shell
├── apps/desktop/     React frontend (built to dist/, served by the host)
├── packages/core/    shared TypeScript core: HN API, storage, BYOK presets
├── cli/             one-shot command line entry (see docs/AGENT-OPERATIONS.md)
├── design/           DESIGN.md visual contract + HTML prototypes (design gate)
├── assets/           app icon source (assets/icon-1024.png)
├── site/             product site (hackdigest.jrtx.site)
└── docs/             user guide + contributor docs
```

## License & business model

AGPL-3.0 — the client is open source, forever. Hosted translation, digest
compute are the planned hosted subscription. Sync is not included in the launch offer. The source is available for review; users are welcome to
self-host their own keys.
