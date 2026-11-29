# Raif — the source layer: what AIOStreams, Comet and MediaFusion do that Raif does not

Reviewed 2026-11-11. **READMEs only**, not source code: nothing here is copied, and no file, type or
function of those projects was read. What is recorded is the behaviour each describes, and whether Raif
should take it.

Licences as declared by each project: MediaFusion states MIT in its README. AIOStreams and Comet state
no licence in their README; until one is checked, their ideas are re-implemented from Raif's own code,
never translated line by line.

## What they describe

| Capability | AIOStreams | Comet | MediaFusion | Raif today |
|---|---|---|---|---|
| Ask several sources, one answer | yes (80+ addons) | yes (18 scrapers) | yes (indexers + Torrentio) | yes — `streams/StreamListEngine.kt` with a 12-slot semaphore |
| Per-source timeout | — | yes | — | yes — 15 s source, 10 s provider |
| Dedupe | by file name, info hash, or a fingerprint of the file's details | — | — | info hash, then the file's own name, then the URL — `streams/StreamFetchSupport.kt` |
| Ordering | any stack of criteria, separate for movies/series and cached/uncached, plus scores | TPR ranking (`torrent-parse-rank`) | — | measured speed + quality rank (`AddonSpeedMemory`, `StreamReleaseQuality`) |
| "Only ask the backup sources when the main ones fall short" | yes — Groups | — | — | no: every enabled source is asked every time |
| Remember a release that failed and never offer it again | yes — release blocklist, shareable | — | — | no: only a *source* that fails is rested (`AddonFailureMemory`, `PluginScraperHealth`) |
| Rules over the whole list ("drop 720p only if enough 1080p") | yes — Stream Expressions | — | — | no |
| Naming/formatting of each row | formatter with live preview | — | — | templates (`debrid/DebridStreamFormatter`) |
| Signed/credentialed user settings | password + profiles | — | AES-256 in the manifest URL | Keychain `SecretStore`, settings kept out of the URL |
| Cached vs uncached kept apart | yes | yes | — | cache badge only (`StreamBadgeRules`) |
| Multi-IP protection for debrid | built-in proxy | proxy | — | no |

## The three to take, in Raif's own terms

1. **Dedupe by release, not by URL** — `streams/StreamFetchSupport.kt`. The same release arrives from
   several mirrors with a different URL each time; Raif keeps them all and the viewer scrolls through
   copies. Key on the info hash, then on the release name, then on the URL.
   **Done:** `releaseKey()` reads `videoHash`, then `filename` (the last segment of the path, and only
   when it ends in a media extension), then the filename a client resolve reports; `dedupeKey()` uses it
   for a playable link, adds `fileIdx` so two files of one pack stay apart, and falls back to the URL
   only when the source names no file. Held by `StreamDedupeAndQualityTest`, which asks for one row
   from two hosts serving one release, two rows from two releases, and two rows from two links the
   source names no file for. `bingeGroup` is deliberately not read: add-ons set it by quality as
   often as by release.
2. **Do not offer a release that already failed** — new memory beside `AddonFailureMemory`: one entry per
   release key with the failure and when it was last tried; the picker skips it for a day. This is the
   mpv errors from the device screenshots ("unrecognized file format", "Failed to open"): the same dead
   link is offered again on the next open.
   **Done, as a demotion rather than a hide:** `streams/StreamReleaseFailureMemory.kt` stores one entry per
   release key for a day and per profile, beside the source strike records. The player records it where
   the failure is final (`PlayerScreenRuntime.rememberFailedRelease`, called from the surface's `onError`
   only after the credential refresh and the engine failover both declined), so a release that recovers
   on a fresh link is not demoted. `StreamsUiState.visibleGroups` moves those releases below the copies
   that have not failed — inside the same group, keeping the quality order. Nothing is hidden: the failure
   is usually the link, not the file, and a title whose every copy failed still plays.
   `releaseIdentityKey()` (the key `dedupeKey` already compares, made `internal`) is what both sides match
   on. Held by `StreamReleaseFailureMemoryTest` (the day's window, a stamp ahead of the clock, the move
   down the list, and a group with nothing failed left untouched).
3. **Backup-only sources** — a source marked as backup is asked only when the main sources returned
   fewer than N playable links for the title. Saves the slow sources from every open, without losing them.
   **Done, by measurement rather than by a switch:** a source whose own answers measured at or above
   `BACKUP_SOURCE_SLOW_MS` (8 s) is a backup — it answers only when the main sources returned fewer than
   `BACKUP_SOURCE_MINIMUM_LINKS` (6) playable links. `StreamListEngine` asks the main sources first,
   sums their links as each answers, and lets the backups in only when the sum is short; a backup that is
   not asked publishes a group with `unaskedProviders = 1`, so the sheet neither spins nor claims it
   answered with nothing. The measurement is per source, so a host that speeds up leaves the backups by
   itself. Held by `StreamBackupSourcesTest` (when the backups are needed, when a source is a backup) and
   the `emptyAnswerSources` cases.

Rejected for now: Stream Expressions and scored sorting (large, and Raif's list stays short by design),
a built-in proxy and a Usenet engine (a server, not an app), and signed configuration inside the URL —
Raif stores credentials in the Keychain, which is the stronger choice and stays.

## What this does not prove

Reading a README says what a project claims, not what it does. Before adopting any of the three, the
behaviour is written as a test against Raif's own data types (`commonTest`), and the test decides.
