# Raif — the player: what `libmpv-ios/mpv-ios` settles

Reviewed 2026-11-11 from its README only. Raif does not use that project: it builds its own
`MPVKit` submodule with patches. These are the facts from it that save us a wrong turn, and the ones
that do not apply.

## Facts worth keeping

1. **There is no Metal render API in libmpv.** `include/mpv/render.h` defines
   `MPV_RENDER_API_TYPE_OPENGL` and a software renderer only; mpv's own Metal path is
   Vulkan+MoltenVK inside an AppKit window, which does not run on iOS. Raif's renderer is OpenGL ES
   through EAGL — the path mpv itself ships for iOS — so a "switch the renderer to Metal" attempt is a
   dead end, not a tuning choice.
2. **No fontconfig.** libass and harfbuzz use CoreText on Apple platforms. Subtitle rendering that
   works on desktop with fontconfig settings will not find fonts the same way here.
3. **Static linking into one XCFramework.** The App Store does not accept a set of loose `.dylib`s, so
   MPVKit is linked statically; a dependency added at runtime is not an option.
4. **Licences:** that project is Apache-2.0, while mpv and its dependencies are GPL/LGPL. Raif is
   GPL-3.0 already and ships `MPVKit/Package.swift` with its own flags; nothing changes, but any new
   library pulled into the player needs the same check.
5. **A build-failure log exists.** `mpv-ios/docs/RESEARCH.md` is a chronological record of every
   build and compatibility bug found while porting mpv to iOS. Before debugging an MPVKit build failure,
   that log is the first place to look, ahead of guessing at flags.

## What does not apply

Raif already has what this project offers as a starting point: a pinned `MPVKit` submodule with nine
patches, its own bridge, its own track and subtitle panels, and the mpv options recorded in
`.claude/skills/raif-player/SKILL.md`. Copying that project's player or its `project.yml` would
replace working code with a bare example, which the project's own rules forbid.

Its `TESTING.md` idea — build for the simulator, upload to Appetize, use it in a browser with no
iPhone — is a way to *try* the app without a device. It is not a way to test Raif's own cases (sources,
downloads, background playback), so it is noted and not adopted.
