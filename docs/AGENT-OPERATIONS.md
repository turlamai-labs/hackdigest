# HackDigest agent operations

Generated from `backend/operations.rkt` — edit the table, not this file.

Entry: `racket cli/main.rkt <command>`. One-shot only: no MCP server, no local API. Every command prints one JSON object; `ok` is the first field to check. Exit codes: 0 success · 1 failure · 2 usage error. `digest` is the deterministic, offline front-page digest (counts, top stories, domains, labels in the requested language); the model-written thread / TL;DR / daily digests need an API key and stay in the app.

| Use case | Command | Permission | Inputs | Output | Exit codes |
|---|---|---|---|---|---|
| `fetch-stories` | `fetch` | network | [--feed top|new|best|ask|show|job] [--limit N] [--output <stories.json>] | {ok, command, feed, stories: [{id, title, url, score, comments, domain, time, by}], path?} | 0 · 1 Hacker News unreachable or a feed item unusable · 2 usage |
| `offline-digest` | `digest` | read | <stories.json> [--lang zh|en] [--top N] [--output <digest.json>] | {ok, command, digest: {schema, lang, labels, stories, totalScore, totalComments, top, domains}} | 0 · 1 file missing or not a story list · 2 usage |
| `operation-table` | `operations` | read | none | the table itself as JSON | 0 |
