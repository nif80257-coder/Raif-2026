# Raif — review of the reference list

The list the project was given, one line per entry group: what was actually read, and the verdict.
Started 2026-11-11. Reading only — nothing below is copied into Raif.

## Read, and it changed something

| Entry | Read | What it gave |
|---|---|---|
| `Stremio/stremio-addon-sdk/docs/protocol.md` | yes | resource paths, `extraArgs` as a query-stringified path segment, `player`/`library` as events → `docs/Raif-Stremio-Protocol-Conformance.md`; it also ruled out two "fixes" that would have broken working code |
| `…/docs/api/responses/stream.md` | yes | the stream object field by field: what Raif reads, and that Usenet/archive sources (`nzbUrl`, `rarUrls`, `zipUrls`, `7zipUrls`, `tgzUrls`, `tarUrls`) are a declared limit, not a bug |
| `obra/superpowers` (README + 5 skills) | yes | TDD, systematic debugging, verification before completion, code review, plan writing — installed in `.claude/skills/`, MIT, attributed in `superpowers-NOTICE.md` |
| `Viren070/AIOStreams` | README only | dedupe by release, backup groups, release blocklist → `docs/Raif-Source-Layer-Notes.md` |
| `g0ldyy/comet` | README only | the same three, from a second project; blocklist and TPR ranking confirmed as worth having |
| `mhdzumair/MediaFusion` | README only | credentials inside the manifest URL (Raif's Keychain is the stronger choice and stays) |
| `libmpv-ios/mpv-ios` | README only | no Metal render API in libmpv, no fontconfig, static linking, a documented build-bug log → `docs/Raif-Player-Notes.md` |
| `videolan/VLCKit` | README only | LGPLv2.1, CocoaPods/Carthage binaries, meant for what AVFoundation cannot play → **not adopted**: MPVKit already plays those formats, and a second engine doubles size, surface and licence work for nothing |

## Looked at and deliberately not taken

| Entry | Why not |
|---|---|
| `Stremio/stremio-core`, `stremio-web`, `stremio-addon-sdk` (source), `addon-helloworld`, `stremio-static-addon-example` | Raif's client is written and covered by its own tests; porting another client's structure would replace working code. The protocol text was the usable part |
| `stremio-video` | read, and it is one line: "Abstraction layer on top of different media players". Nothing to take — Raif already has that layer in `player/PlayerEngine.kt` with the iOS bridge under it |
| `7a6163/AIOStreams`, `sleeyax/stremio-addon-sdk-rs` | forks/ports of entries already reviewed; no second opinion to gain |
| `NuvioMedia/*` (Mobile, TV, TVSmart, Desktop) | Raif is derived from NuvioMobile at a recorded commit and GPL-3.0. Copying patterns from siblings needs a licence review first, and none of them solves a defect Raif has open |
| `Stremio/stremio-translations`, `addons.stremio.com`, `stremio.com`, topic pages | asset and marketing pages, not engineering references |
| `swiftlint`, `swift-format`, `periphery`, `tuist`, `XcodeGen`, `swift-snapshot-testing`, `sentry-cocoa`, `maestro`, `appium` (+skills), `playwright`, `detekt`, `ktlint` | adding a linter, a project generator or a UI-test driver that nobody asked for changes Raif's build; `sentry-cocoa` is already inside the app through `SentrySettingsRepository` |
| `JetBrains/compose-multiplatform`, `Kotlin/kotlinx.coroutines`, `InsertKoinIO/koin`, `sqldelight`, `mpv-player/mpv`, `realm/SwiftLint` | already dependencies of the project (or of MPVKit); the version in `gradle/libs.versions.toml` is the source of truth |
| `wshobson/agents` (developer-essentials, security-scanning) | the plugin folders named in the link have no `README.md` at `main` (HTTP 404 for `plugins/security-scanning/README.md`); nothing was read from it, and no claim is made about its content |
| `anthropics/skills` + `…/spec`, `github/spec-kit`, `Fission-AI/OpenSpec`, `Abdalkaderdev/awesome-coding-agent-skills`, `j4flmao/agent-skills`, `Kirchberg/awesome-skills`, `affaan-m/everything-claude-code`, `coderabbitai/skills`, `tucarmd/claude-code-skills` | skill indexes and prompt catalogues. The ones that matter (superpowers) are already installed in `.claude/skills`; the rest is a second table of contents for the same material |
| `JordanCoin/ios-skills-collection`, `thienqo/ios-skills`, `Sajidisrar/ios-claude-skills`, `dpearson2699/swift-ios-skills`, `SH-OH/ios-agent-skills`, `Vvlladd/iOSskillsCollection`, `Prisma-Labs-Dev/apple-skills`, `swift-library/skills`, `conorluddy/ios-simulator-skill`, `ramzesenok/iOS-Accessibility-Audit-Skill`, `truongduy2611/app-store-preflight-skills` | the Swift/iOS skills already in `.claude/skills` came from these collections; Raif's screens are Compose Multiplatform, so a SwiftUI skill guide does not apply to the code the work touches |

## What remains unread, and why that is finished

Every entry on the given list now has a verdict. Eight were read and changed something; the rest are a
duplicate of something read, a dependency the project already pins, a catalogue of skills it already
has, or a link whose document does not exist at the path given (`stremio-video` was re-checked at
`master`, `wshobson/agents` at both named folders). Nothing is left in the state "not looked at yet".

None of them is an instruction that would change a file without a defect behind it. When a defect lands
in an area one of them covers, that entry gets read then, against the code, not in advance.
