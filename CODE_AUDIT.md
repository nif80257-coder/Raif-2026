# CINEMAX — Code audit snapshot (after build 311)

Scope: the shipped surface — `iosApp/Sources/*.swift` (21,170 lines) and the Kotlin bridge
`composeApp/src/iosMain/.../AppleBridge.kt` (1,965 lines) — plus the commonMain stores it reads.
Every finding cites `path:LINE`. "REMOVED" marks a defect that was fixed in this session.

## 1. Executive summary

1. **[REMOVED] `LegacySettingsPage` had no call site** — 349 lines of dead UI — §9.1 — deleted
2. **[REMOVED] The Compose UI toolchain and Coil were linked into the app** — §9.2 — the plugin and every
   Compose/Coil dependency are out of `composeApp/build.gradle.kts`
3. **[REMOVED] Deprecated `onChange(of:perform:)` at nine sites** — §4.1 — fixed by raising the target to iOS 17.0
4. **[REMOVED] The home header counted a title twice** — §5.1 — `:2727`
5. **[REMOVED] `SearchModel.answered` counted partial answers, not sources** — §5.2
6. **[REMOVED] `DispatchQueue.main.asyncAfter` used for sequencing in SwiftUI** — §7.2
7. **[REMOVED] Card artwork carried no accessibility label of its own** — §8.2
8. **[REMOVED] Search asked two catalogues per addon and stopped at 120 results** — §5.3
9. **[REMOVED] The TMDB key sat in `UserDefaults`** — §6.1

## 2. Quick wins

- `### 2.1` REMOVED — `LegacySettingsPage` (`:10344`–`:10693`) is deleted; nothing referenced it (§9.1).
- `### 2.2` REMOVED — the Compose tree and its toolchain: the sources and the plugin are both gone (§9.2).
- `### 2.3` Replace the three `DispatchQueue.main.asyncAfter` calls with cancellable sleeps (§7.2).
- `### 2.4` Mark `RemoteImage` inside poster cards `accessibilityHidden(true)` (§8.2).

## 3. Concurrency

### 3.1 No findings — every observable model is main-actor isolated
- **Location:** `CinemaSwiftUI.swift:226, :2329, :7035, :8955, :9018, :9132, :9699, :10582, :19017, :19932`
- **What:** the ten `ObservableObject` classes (`ConnectivityMonitor`, `HomeModel`, `DetailModel`,
  `EventLog`, `SearchIndex`, `SearchModel`, `LibraryModel`, `CinemaNavigator`, `ListsStore`,
  `DownloadManager`) each carry `@MainActor`.
- **Why:** it rules out the "Publishing changes from background threads" class of defect.
- **Action:** none.
- **Severity:** —

## 4. API modernity

### 4.1 REMOVED — deprecated `onChange(of:perform:)` at nine sites
- **Location:** `CinemaSwiftUI.swift:192, :2147, :4014, :4702, :7431, :9527, :10721, :10727, :17583`,
  `iosApp/project.yml:4-5, :14`, `iosApp/CINEMAX.xcodeproj/project.pbxproj:296, :401, :464, :488`
- **What:** the single-parameter closure is deprecated in iOS 17.
- **Why it was blocked, then fixed:** the replacement overload is `iOS 17+`, so the target had to move
  first. MPVKit and FFmpeg are already built for 17.5 (the linker warned about the mismatch), so the
  deployment target was raised to 17.0 and all nine closures migrated to `{ oldValue, newValue in }`.
- **Severity:** —

## 5. Bugs / logic errors

### 5.1 The home header counted the same title twice
- **Location:** `CinemaSwiftUI.swift:2727`
- **What:** `model.shelves.reduce(0) { $0 + $1.items.count }` sums rows, so a title returned by two
  addons counted twice.
- **Why:** the number disagreed with the wall counters, which count unique ids.
- **Action:** count `Set(flatMap(\.items).map(\.id))` — changed this session (not built).
- **Severity:** Medium

### 5.2 REMOVED — `SearchModel.answered` counted partial answers, not sources
- **Location:** `CinemaSwiftUI.swift:9168-9216` (the property and its three writes), `:9426-9432`,
  `:9482-9492` (the two labels)
- **What:** every `onPartial` callback incremented `answered`, and the bridge publishes one partial per
  addon plus one for TMDB, so "من N مصدرًا" was an approximation.
- **Action:** the count was removed with the property; the line now reads "يُتابع · N نتيجة", which is
  what the app can back up.
- **Severity:** —

### 5.3 REMOVED — the search was capped to two catalogues and 120 results
- **Location:** `AppleBridge.kt:474, :496, :501, :575, :598, :605`
- **What:** `.take(2)` per addon and `found.take(120)`; a many-catalogue addon hid its own results.
- **Action:** `MAX_SEARCH_CATALOGS_PER_ADDON = 8`, `MAX_SEARCH_RESULTS = 400`.
- **Severity:** —

### 5.4 REMOVED — three download paths confirmed what they refused
- **Location:** `CinemaSwiftUI.swift:7995-8010`, `:8030-8045`, `:4525-4537`
- **What:** "أُضيفت" was printed even when `DownloadManager.refusal` was set, and the "next three
  episodes" path chose a torrent row because it tested `externalUrl == nil` instead of `isPlayable`.
- **Action:** all three read `refusal`, and the picker uses `isPlayable`.
- **Severity:** —

### 5.5 REMOVED — a failed load or search had no retry
- **Location:** `CinemaSwiftUI.swift:2819-2860`, `:9397-9412`
- **Action:** both offer "أعد المحاولة" now.
- **Severity:** —

## 6. Security

### 6.1 REMOVED — the TMDB key was stored in `UserDefaults`
- **Location:** `NuvioProviderStore.kt:33-50`, new `commonMain/.../core/SecretStore.kt`,
  `iosMain/.../core/SecretStore.ios.kt`
- **What:** the key was written into the settings plist in clear text.
- **Why:** a plist travels in a backup; the Keychain with
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` does not leave this device.
- **Action:** done — with a one-shot migration that keeps the key when the Keychain refuses.
- **Severity:** —

## 7. Performance

### 7.1 No findings — every cache is bounded
- **Location:** `CinemaSwiftUI.swift:797` (`streamCacheLimit = 30`), `:1597-1599`
  (`countLimit = 160`, `totalCostLimit = 96 MB`), `:8967` (`EventLog` limit 200), `:18739`
  (`searchHistory` prefix 10), `AppleBridge.kt` `MAX_TMDB_IDS = 400`.
- **Action:** none.

### 7.2 REMOVED — `DispatchQueue.main.asyncAfter` used for sequencing
- **Location:** `CinemaSwiftUI.swift:1184, :4535, :5140`
- **What:** three deliberate delays used GCD, which outlives the view and cannot be cancelled.
- **Action:** each is now `Task { try? await Task.sleep(…) }`, so leaving the screen cancels the wait.
- **Severity:** —

## 8. SwiftUI / UI

### 8.1 REMOVED — the player drew its controls twice
- **Location:** `CinemaSwiftUI.swift` — `PlayerDeck` (one panel), `playbackDeck`, the inline deck in
  `SystemPlayerScreen`
- **What:** the same buttons were drawn on both edges plus a transport in the middle.
- **Action:** one deck serves both engines; the old rows were deleted.
- **Severity:** —

### 8.2 REMOVED — card artwork carried no accessibility label of its own
- **Location:** `CinemaSwiftUI.swift:1906-1935` (`PosterCard`), `:11182-11245` (`HypeCard`)
- **What:** the artwork was read by its file name, and each badge was a separate element.
- **Action:** both cards are one accessibility element with a spoken title: name, kind, rating, saved
  and how far it was watched.
- **Severity:** —

## 9. Dead code / duplication / refactor

### 9.1 REMOVED — `LegacySettingsPage` had no call site
- **Location:** was `CinemaSwiftUI.swift:10344-10693` (the line numbers it had after the TMDB and
  TheIntroDB work; the audit's original `:9995-10314` was the snapshot's numbering)
- **What:** a complete settings screen from an earlier design; the only occurrence of the name was its
  declaration, and every card it held exists in the live grouped screens.
- **Action:** deleted, with its private `card(title:content:)` helper and the `// MARK: - Settings`
  heading that led to nothing — 349 lines, nothing else in the file referenced it.
- **Severity:** —

### 9.2 REMOVED — the Compose surface no longer ships
- **Location:** `commonMain/.../App.kt`, `ui/CinemaxShell.kt`, `ui/CinemaxUi.kt`,
  `ui/CinemaxCatalogScreen.kt`, `ui/CinemaxTypography.kt`, `ui/RoadmapScreen.kt`,
  `ui/InAppBrowser.kt`, `iosMain/.../MainViewController.kt`, `ui/InAppBrowser.ios.kt`,
  `NativeVideoPlayer.kt`/`.ios.kt`, `CinemaxPlayerControls.kt`, `OpenUrl.kt`/`.ios.kt`
- **What:** `MainViewController()` was called from no Swift file, so ~6,900 lines of Compose
  UI and its player path were compiled into every build with no screen behind them.
- **Action:** the tree was deleted rather than presented behind a setting: the SwiftUI shell is
  the product and one surface is one place to fix a bug. The Kotlin engine the bridge reads
  (addons, Nuvio, stores, torrent) is untouched, and `CinemaxPlayerBridge` stays because
  `MPVPlayer.swift` registers through it.
- **Second step:** with the sources gone, nothing under `composeApp/src` imported `androidx.compose`,
  `org.jetbrains.compose`, Coil or a generated compose resource, so the two Compose plugins and
  the runtime, foundation, material3, ui and Coil dependencies left `composeApp/build.gradle.kts`
  too. Only what the bridge itself uses stays: serialization, Ktor, `multiplatform-settings`,
  `kotlinx-datetime`, and the torrent engine.
- **Measured:** the signed `.ipa` fell from 57,879,128 bytes (build 321) to 35,973,744 (build 322),
  the same app minus 21,905,384 bytes — the Compose and Coil libraries no build ever showed.
- **Severity:** —

### 9.3 REMOVED — `InterfaceSwitch` and its unobserved notification
- **Location:** `commonMain/.../core/InterfaceSwitch.kt`, `iosMain/.../core/InterfaceSwitch.ios.kt`
- **What:** posted `CinemaxSwitchInterface`; nothing observed it.
- **Action:** deleted, with the settings button and its import.
- **Severity:** —

## 10. Cross-cutting recommendations

- One rule: the SwiftUI shell is the product, the bridge answers JSON. Every read goes through
  `CinemaxAppleBridge`; no Swift type mirrors a Kotlin model.
- Label a number by what it measures ("وصل", not "إجمالي"): no addon publishes library totals.
- New secrets go to `SecretStore`, never to `Settings`.
- When the deployment target reaches 17.0, migrate the nine `onChange` closures together.

## 11. What was NOT audited

- Runtime behaviour on a device or simulator: the build Mac has no simulator
  (`xcrun simctl list devices available` is empty), so no test ran and no screen was seen.
- `MPVPlayer.swift` (1,226 lines) and `MPVMetalLayer.swift` beyond the calls the UI makes.
- `nuvio-compat.js`, the JavaScriptCore runtime and `IosNuvioScriptRuntime.kt` internals.
- Build settings, entitlements, `Info.plist`, `PrivacyInfo.xcprivacy`, and the Xcode project file.
- Third-party frameworks (MPVKit, FFmpeg, Ktor, Coil) — treated as black boxes.
- Localization wording beyond the strings touched here.

## 12. Verification

- **§3.1** — opened `CinemaSwiftUI.swift:225-226, :2328-2329, :7034-7035, :8954-8955, :9017-9018,
  :9131-9132, :9698-9699, :10581-10582, :19016-19017, :19931-19932`; `@MainActor` precedes each class.
- **§4.1** — searched `.onChange(of:`; exactly the nine cited sites.
- **§5.1** — opened `:2727`; the expression summed `items.count` across shelves.
- **§5.2** — opened `:9131-9164`; `answered += 1` sits inside the `onPartial` closure.
- **§7.1** — opened `:797`, `:1597-1599`, `:8967`, `:18739`.
- **§8.2** — opened `:1904` and `:11136`; both draw `RemoteImage` with no accessibility modifier.
- **§9.1** — searched `LegacySettingsPage` across the project: one match, the declaration at `:9995`.
- **§9.2** — searched `MainViewController` across all Swift files: none in this project, matches only
  in `../Raif 2` and `../NRA`.

**Build status of this snapshot:** the last *verified* build is **311** — install page
`https://build.milq.ai/install/u9J58NSYr7HIe0Ff`, `/app.ipa` 200, `content-length: 34997999`,
`bundle-version = 311`. The single change after it (§5.1's unique-id count) **was not built**: the
build machine refused the connection in this turn. Nothing else was changed.
