# Raif — Stremio add-on protocol: what is supported, what is not

Read against `Stremio/stremio-addon-sdk/docs/protocol.md` (specification read as a document; no code
was copied from Stremio, `stremio-core`, `stremio-addon-sdk` or `stremio-video`).

## Stream object — what Raif reads

Checked against `stremio-addon-sdk/docs/api/responses/stream.md`.

| Field | Raif |
|---|---|
| `url`, `infoHash` + `fileIdx`, `ytId`, `externalUrl` | read (`streams/StreamParser.kt`); `fileIdx` absent means "the largest file", which the p2p engine takes as the default |
| `name`, `title`, `description` | read, `title` kept as a fallback for `description` |
| `subtitles` (per-stream) | not read — Raif asks the subtitle addons itself (`player/AddonSubtitleLoader.kt`), so a per-stream list would be a second, conflicting source |
| `sources` (trackers / DHT nodes) | read as `tracker:` entries only; DHT nodes are ignored, since the p2p engine carries its own DHT |
| `behaviorHints.bingeGroup` | read (`BingeGroupCacheRepository`) |
| `behaviorHints.notWebReady` | read, and set true whenever `proxyHeaders` is present, as the spec requires |
| `behaviorHints.proxyHeaders` | read, request and response headers both |
| `behaviorHints.videoHash`, `videoSize`, `filename` | read, and passed to the subtitle addons |
| `behaviorHints.countryWhitelist` | not read — no per-country filtering in the app |
| `nzbUrl`, `servers`, `rarUrls`, `zipUrls`, `7zipUrls`, `tgzUrls`, `tarUrls`, `fileMustInclude` | **not supported**: Usenet and archive playback. A stream that offers only these is dropped by the parser rather than offered and failing in mpv |

The last row is a deliberate limit, not an oversight: Raif plays `https` links and torrents through
its own p2p engine, and adding a Usenet client or an archive unpacker is a server-sized feature.

## Resources

| Resource | State | Where |
|---|---|---|
| `manifest.json` | Supported, including `resources` as strings **and** as objects with `types` / `idPrefixes`, `catalogs` with all three `extra` shapes, `behaviorHints`, `addonCatalogs`, `config[]` | `addons/AddonManifestParser.kt` |
| `catalog` | Supported with `search`, `genre`, `skip` and declared extras; extra args are sent as the protocol's query-stringified path segment (`search=foo&skip=100`) | `catalog/CatalogData.kt` (`buildCatalogUrl`) → `addons/AddonTransportUrls.kt` |
| `meta` | Supported (details page); Cinemeta-style `tt` ids and `tmdb:`-style ids both reach the source | `details/MetaDetailsRepository.kt` |
| `stream` | Supported; `url`, `infoHash`, `ytId`, `externalUrl` and `clientResolve` are all read, magnets and torrent schemes filtered out of the playable URL | `streams/StreamParser.kt`, `streams/StreamModels.kt` |
| `subtitles` | Supported; request path follows the de-facto sdk shape (`/subtitles/{type}/{videoId}/{videoHash=..&videoSize=..}.json`) | `player/AddonSubtitleLoader.kt` |
| `addon_catalog` | Supported as a Nuvio-family extension: an installed source lists other add-ons and the app installs one in a tap. Falls back to `catalog` for sources that serve the list the older way | `addons/AddonDirectoryRepository.kt` |
| `player`, `library` events | **Not implemented.** They are declared in the spec as watch-activity events; Raif keeps activity in its own account sync (Trakt, Simkl, MDBList, Supabase) | — |
| `catalog` with `date` (Native EPG) | **Not implemented**: no Live TV in Raif | — |

## Transports

- HTTP transport (`/manifest.json`) — supported.
- IPFS / IPNS — **not supported**.
- Legacy v1/v2 transport (`/stremio/v1`) — **not supported**; an address of that shape is refused at install.

## Manifest-declared scope

Each request is gated by `AddonManifest.supportsResource(name, type, id)` — the resource's own `types`
and `idPrefixes` — so a source is never asked outside what it declared. The settings health check asks
one known title per source; before `f9e3b6c` it always asked for a **movie** with an `tt` id even when
the source declared series only or another prefix, so a healthy source answered 404 and the screen read
"responds without links". `AddonManifest.knownContentProbes()` now derives the probe from the
declaration and skips a resource it cannot answer (`AddonHealthCheckProbesTest`).

## Errors and malformed answers

- A non-2xx answer, a timeout (15 s per source, 10 s per provider scraper) and a body that is not the
  expected JSON are kept apart; the source stays in the list with its own reason rather than
  disappearing, and the raw technical text is not drawn in the UI.
- `externalUrl` entries are opened as a web page only, after showing the destination host; they are not
  counted as playable links.

## Licences

- Raif is a derivative of NuvioMobile under GPL-3.0; `LICENSE`, `NOTICE` and the in-app licences page
  are kept. Nothing from Nuvio was copied into this work.
- `MPVKit` is used as a submodule with its own licence files (`MPVKit/Package.swift`, libmpv/FFmpeg
  build flags); the vendored patches under `MPVKit/Sources/BuildScripts/patch/` belong to that project.
- The Stremio protocol document was read for behaviour only: no file, type or function in Raif is a
  copy of a Stremio project. Stremio add-ons are third-party services the user installs; the app
  carries no source of theirs.

## Verification state

`compileKotlinIosSimulatorArm64`, `compileTestKotlinIosSimulatorArm64` and
`linkDebugTestIosSimulatorArm64` run on the build Mac; the unit tests themselves run only in
`.github/workflows/ios-shared-tests.yml`, because `simctl` is unavailable on the build Mac. A claim of
"works" needs a device run.
