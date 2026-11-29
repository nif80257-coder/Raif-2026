# Engineering references — the conclusions that transfer between projects

Written from the review done in the neighbouring project (Řaif): `docs/Raif-Reference-Review.md`,
`docs/Raif-Stremio-Protocol-Conformance.md`, `docs/Raif-Source-Layer-Notes.md`,
`docs/Raif-Player-Notes.md`. **This is not an audit of CINEMAX.** It records what was learned from
reading Stremio's protocol, three source-layer projects and mpv-ios, so the same ground is not walked
twice here.

## 1. Ask a service only for what it declares

A manifest declares each resource with the `types` and `idPrefixes` it serves. A request outside that
declaration gets a 404 from a source that is working, and a health check that ignores the declaration
then reports the source as broken.

In Řaif that was a real defect in the settings health check, fixed in `…/lib 9e3b6c` by deriving the
probe from the manifest (`AddonManifest.knownContentProbes`) instead of asking every source for a movie
with an `tt` id.

In this project the same principle is already at the request layer: `addons/AddonCapabilities.kt`
(`supportsStreams`) refuses a stream request whose type or id prefix the addon does not declare. Any
check added here later should go through that object rather than build its own probe URL.

## 2. The stream object's fields are a contract, not suggestions

From `stremio-addon-sdk/docs/api/responses/stream.md`:

- `fileIdx` absent means "the largest file in the torrent" — a client that guesses differently plays the
  wrong file.
- `behaviorHints.notWebReady` **must** also be set when `proxyHeaders` is present.
- `videoHash`, `videoSize` and `filename` exist to be handed to subtitle addons, so a stream that carries
  them should not leave the subtitle request empty.
- `nzbUrl`, `servers`, `rarUrls`, `zipUrls`, `7zipUrls`, `tgzUrls`, `tarUrls` are Usenet and archive
  sources. A client that does not implement them should drop such a stream rather than offer it and fail.

## 3. The source layer: three things worth copying

From AIOStreams and Comet (READMEs only):

1. **Dedupe by release, not by URL** — the same release arrives from several mirrors with different
   links; keying on the URL leaves copies.
2. **A release that already failed is not offered again** — the release blocklist. This is the defect
   behind "unrecognized file format" and "Failed to open" being retried on the next open.
3. **Backup sources are asked only when the main ones come up short** — keeps a slow source from costing
   every open.

## 4. The player: what is settled, so nobody re-litigates it

- libmpv exposes no Metal render API; on iOS the path is OpenGL ES/EAGL. "Switch the renderer to Metal"
  is a dead end.
- There is no fontconfig under libass on Apple platforms; fonts come through CoreText.
- MPVKit is linked statically into one XCFramework.
- When an MPVKit build fails, `mpv-ios/docs/RESEARCH.md` is a chronological log of the same class of
  build bug and is read before any flag is guessed.

## 5. Method, not code

`test-driven-development`, `systematic-debugging`, `verification-before-completion`,
`requesting-code-review` and `writing-plans` in `.claude/skills` are MIT, from
[obra/superpowers](https://github.com/obra/superpowers). They are the part of that review that applies
to every project here: a failing test before a fix, a root cause before a change, and no completion
claim without the command that proves it.
