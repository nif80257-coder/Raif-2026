# CINEMAX Code Audit

Generated 2026-11-28. Scope: 4 Swift files (~22 000 lines) in `iosApp/Sources`, the Kotlin engine behind them (`composeApp/src`, ~7 000 lines), and the three GitHub workflows. `ips/`, `skills/`, `.claude/` and `docs/` are documentation and reports and were not audited as code.

Findings cite `path:line` so they can be opened directly. Items marked **Fixed in build 293** were changed in this pass; the rest are open. No Kotlin file was changed while auditing.

---

## 1. Executive summary

1. **[High] Bridge continuations could be resumed twice** — `iosApp/Sources/CinemaSwiftUI.swift:599` — a Kotlin callback that reports both a result and an error traps the app. Fixed in build 293.
2. **[High] No `PrivacyInfo.xcprivacy`** — the app uses UserDefaults and file timestamps, both required-reason APIs; App Store Connect now asks for the manifest. Open.
3. **[High] No Swift test target** and no CI run of the app's own tests — `.github/workflows/ios-tests.yml:26` runs only Kotlin tests. Open.
4. **[High] A sort comparator that is not transitive** — `iosApp/Sources/CinemaSwiftUI.swift:8200` (**Fixed**) — Swift treats it as undefined behaviour and can reorder or trap.
5. **[High] A dictionary built from possibly duplicate keys traps** — `iosApp/Sources/CinemaSwiftUI.swift` `AddonsSettings.runCheck` (**Fixed**).
6. **[Medium] The whole interface is one 20 688-line file** — `iosApp/Sources/CinemaSwiftUI.swift:1` — every change recompiles it whole. Open.
7. **[Medium] Arabic counts use one plural form** — «٣ ملفًا» should read «٣ ملفات». Open, ~15 strings.
8. **[Medium] The TMDB key lives in UserDefaults, not the Keychain** — `composeApp/src/commonMain/kotlin/com/cinemax/app/nuvio/NuvioProviderStore.kt:7`. Open.
9. **[Medium] libmpv state is polled twice** (250 ms from Kotlin, 500 ms from Swift) instead of draining the event queue. Open.
10. **[Medium] Player controls are duplicated** between the two players — `iosApp/Sources/CinemaSwiftUI.swift:3067` and `:5088`. Open.

---

## 2. Quick wins (≤30 min each)

- **Add `PrivacyInfo.xcprivacy`** with `NSPrivacyAccessedAPICategoryUserDefaults` (reason `CA92.1`) — the app writes UserDefaults in ~40 places.
- **Replace the film-name separator ` — ` in download titles** (`DownloadsView`, `DownloadManager`) with a hyphen that survives file systems without odd glyphs.
- **Give the remaining icon-only buttons a label** (`DownloadsView` sort/limit menus now labelled; the reply/refresh icons in `SourceHealthScreen` are not).
- **`CinemaxPrefs.posterMinWidth`** is read inside `SearchView.columns` on every pass — hoist it.

---

## 3. Concurrency

### 3.1 Bridge continuations answered twice
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:599` (class `CinemaAPI`, 35 call sites)
- **What:** every wrapper resumes a `CheckedContinuation` from `onDone` and from `onError`; the Kotlin side may call both for one request.
- **Why:** a double resume is a hard crash in Swift, not a warning.
- **Action:** a one-shot guard per call. **Fixed in build 293** with `CinemaOnce`.
- **Severity:** High

### 3.2 Shared mutable dictionaries without a lock
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:1518` (`StreamProber.cache`), `:743` (`CinemaAPI.streamCache`)
- **What:** written from a probe or a fetch while another screen reads them.
- **Why:** a data race in Swift 5 is silent, and the dictionary can be corrupted.
- **Action:** guard with `NSLock`. **Fixed in build 293.**
- **Severity:** Medium

### 3.3 Unbounded detached tasks for poster prefetch
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`HomeModel.prefetchPosters`)
- **What:** each load starts a new `Task.detached` walking 18 URLs, with no cap and no cancellation.
- **Why:** rapid refreshes stack prefetches on top of each other.
- **Action:** keep one task and cancel the previous one.
- **Severity:** Medium

### 3.4 `checkAddons` could wait forever
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:1128`
- **What:** the continuation had no deadline.
- **Why:** a bridge that never answers left the screen saying «جارٍ الفحص…» for the session.
- **Action:** 45 s deadline. **Fixed in build 293.**
- **Severity:** Medium

---

## 4. API modernity

### 4.1 Swift warnings
- **Location:** whole target
- **What:** a full `xcodebuild` with touched sources reports **zero** Swift warnings and zero errors (verified in this pass, Debug and Release).
- **Why:** a warning-free build is the ground truth for "current API" in Swift 5 mode.
- **Action:** keep it at zero.
- **Severity:** Low (informational)

### 4.2 `UIScreen.main` eliminated
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:94` (`CinemaWindow`)
- **What:** every use now reads the window's own screen.
- **Why:** the deprecated API assumes a single display and is wrong on iPad, Stage Manager and iPhone Duo.
- **Action:** none. **Fixed earlier, verified here.**
- **Severity:** Low

---

## 5. Bugs / logic errors

### 5.1 Non-transitive sort comparator
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`rankedStreams`)
- **What:** speeds compared with a 0.05 tolerance and a score fallback.
- **Why:** not a strict weak ordering; Swift documents the result as undefined (misorder, possible trap).
- **Action:** compare quantised buckets. **Fixed in build 293.**
- **Severity:** High

### 5.2 `Dictionary(uniqueKeysWithValues:)` on addon URLs
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`AddonsSettings.runCheck`)
- **What:** two addons with the same manifest URL killed the app on «فحص الإضافات».
- **Action:** `uniquingKeysWith`. **Fixed.**
- **Severity:** High

### 5.3 A reused card kept the previous poster
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`RemoteImage`)
- **What:** `url == nil` returned without clearing the image.
- **Action:** clear on nil. **Fixed.**
- **Severity:** Medium

### 5.4 Downloaded films saved no progress
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:20331` (`DownloadsView`)
- **What:** the player was opened without `item`, and `saveProgress` is guarded on `item`.
- **Action:** pass `item` and `type`. **Fixed.**
- **Severity:** Medium

### 5.5 A subtitle outlived its file
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:3067` (`PlayerScreen`)
- **What:** `externalSubtitle` survived a source switch, so the panel named a subtitle the new file never loaded.
- **Action:** reset it with the rest of the file state. **Fixed in build 293.**
- **Severity:** Medium

### 5.6 Deleting a download left its subtitle
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:19679` (`DownloadManager`)
- **What:** `remove` deleted the film and the parts, not the `.srt`.
- **Action:** delete `subtitlePath` too. **Fixed.**
- **Severity:** Low

### 5.7 Half-typed queries were stored as search history
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`SearchView.onChange`)
- **What:** «م», «مت», «متر» each entered the recent list.
- **Action:** remember on submit only. **Fixed in build 293.**
- **Severity:** Low

### 5.8 Engine choice by file extension
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:18590` (`CinemaxPrefs.systemReadable`)
- **What:** a link with no `.mp4`/`.m3u8` extension (many live hosts) goes to libmpv even when AVPlayer would read it, so no Picture in Picture.
- **Action:** also accept a `Content-Type` sniff once the header is known, or let the viewer force the engine (already possible in settings).
- **Severity:** Medium

---

## 6. Security

### 6.1 No privacy manifest
- **Location:** repository root (absent)
- **What:** no `PrivacyInfo.xcprivacy`; the app uses UserDefaults and file timestamps.
- **Why:** App Store submissions are rejected until the required-reason APIs are declared.
- **Action:** add the manifest with `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`) and `NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`).
- **Severity:** High

### 6.2 Clear-text HTTP allowed globally
- **Location:** `iosApp/Sources/Info.plist:65`
- **What:** `NSAllowsArbitraryLoads` is on for every host.
- **Why:** a large share of the free Arabic links are http only, so this is a deliberate product trade; it is also the widest possible exception.
- **Action:** keep it, but say so in the App Store privacy notes, or narrow it to the addon hosts once a host list is stable.
- **Severity:** Medium

### 6.3 TMDB key in preferences, not the Keychain
- **Location:** `composeApp/src/commonMain/kotlin/com/cinemax/app/nuvio/NuvioProviderStore.kt:7`, `composeApp/src/iosMain/kotlin/com/cinemax/app/AppleBridge.kt:150`
- **What:** the key is written through `com.russhwolf.settings` (NSUserDefaults on iOS).
- **Why:** a credential in a plist is readable from a backup; the App Lock protects the interface, not the store.
- **Action:** move it to the Keychain when the key becomes a paid or personal one.
- **Severity:** Low

---

## 7. Performance

### 7.1 Search ranking scored per comparison
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`SearchView.ranked`)
- **What:** the comparator folded the query and both names for every pair.
- **Action:** score once per item. **Fixed in build 293.**
- **Severity:** Medium

### 7.2 Dead poster hosts re-requested on every scroll
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`CinemaImageStore`)
- **What:** a failed poster was never remembered.
- **Action:** a five-minute negative cache. **Fixed in build 293.**
- **Severity:** Medium

### 7.3 Source probing pulled megabytes per page
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift` (`StreamProber.speed`)
- **What:** 512 KB × up to 8 links for one detail page.
- **Action:** 128 KB. **Fixed in build 293.**
- **Severity:** Medium

### 7.4 libmpv polled instead of observed
- **Location:** `iosApp/Sources/MPVPlayer.swift:13`, `composeApp/src/iosMain/kotlin/com/cinemax/app/AppleBridge.kt`
- **What:** Kotlin polls every 250 ms and the Swift screen every 500 ms; the mpv event queue is drained inside those calls.
- **Why:** two timers for one player, and property reads on the main thread.
- **Action:** one wakeup callback that pushes state, as the MPVKit demo does.
- **Severity:** Medium

---

## 8. SwiftUI / UI

### 8.1 Arabic plural forms
- **Location:** `DownloadsView`, `SearchView`, `SourceHealthScreen`, `SourcesHubScreen`
- **What:** one form for every count: «١ ملفًا», «٢ ملفًا», «٣ ملفًا».
- **Why:** Arabic has four forms (one, two, 3–10, 11+); this is the app's own language.
- **Action:** one helper used by every count line. **Fixed in build 294** with `ArabicCount.text(_:one:two:few:many:)` for the downloads header, the search result line, the source list, the source-health header and the hub pills; the remaining settings rows still use one form.
- **Severity:** Medium

### 8.2 The two players duplicate their control layer
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:3067` and `:5088`
- **What:** top row, transport row, timeline row and the sheet wiring exist twice with small differences.
- **Action:** one shared control view parameterised by engine.
- **Severity:** Medium

### 8.3 Preferences read inside view bodies
- **Location:** `iosApp/Sources/CinemaSwiftUI.swift:18358` (`CinemaxPrefs`) and its call sites in `columns`, `PosterCard`, `HypeRow`
- **What:** `UserDefaults` is read during layout for widths and limits.
- **Action:** read once per screen into `@State`.
- **Severity:** Low

### 8.4 Icon-only buttons without a label
- **Location:** `SourceHealthScreen`, `SourcesHubScreen`, `DownloadsView` (partly fixed)
- **What:** several icon buttons carry no accessibility label.
- **Action:** label every icon-only control.
- **Severity:** Medium

---

## 9. Dead code / duplication / refactor

### 9.1 Four copies of the time formatter
- **Locations:** `CinemaSwiftUI.swift` — `CinemaScrubber`, `PlayerScreen`, `SystemPlayerScreen`, `PlayerOptionsPanel` (was 4 sites)
- **Action:** one `CinemaClock.text(_:)`. **Fixed in build 293** (`iosApp/Sources/CinemaSwiftUI.swift:81`).
- **Severity:** Medium

### 9.2 Oversized files
- **`iosApp/Sources/CinemaSwiftUI.swift` — 20 688 lines.** Split by feature: theme/primitives, bridge, home, detail, player, downloads, settings.
- **`composeApp/src/iosMain/kotlin/com/cinemax/app/AppleBridge.kt` — 1 906 lines.** Split by domain (library, addons, nuvio, diagnostics).
- **`iosApp/Sources/MPVPlayer.swift` — 1 226 lines.** The mpv controller, the HLS parser, the racer and the expiry reader are four concerns in one file.
- **Severity:** Medium

### 9.3 No Swift test target
- **Location:** `iosApp/CINEMAX.xcodeproj/project.pbxproj`
- **What:** every Swift type is untested; the only tests in the repository are Kotlin.
- **Why:** the fixes in this audit (one-shot guards, sort order, Arabic folds) are exactly the code unit tests would pin down.
- **Action:** add a test target to the project (a project-file change, not done here), then move pure logic out of views so it can be tested.
- **Severity:** High

### 9.4 TODOs / FIXMEs
- `iosApp/Sources` — none (verified by search).
- **Severity:** Low

---

## 10. Cross-cutting recommendations

1. **Move logic out of the views.** The audit's real bugs (5.1, 5.7, 7.1) all lived inside view bodies. Extracting pure functions to small types would make them testable and the views short.
2. **One player, two engines.** The player surface (controls, gestures, HUD, next-episode card) should be shared, with the engine as a parameter. This removes §8.2 and most of the duplicated state.
3. **Declare what the app touches.** A privacy manifest and a short security note about clear-text sources protect the submission in §6.1 and §6.2.
4. **Answer every bridge call once.** The pattern is in `CinemaOnce` now; keep it for every new Kotlin method.

---

## 11. What was NOT audited

- Kotlin engine logic beyond its Swift-facing surface (`composeApp/src/commonMain`, ~5 000 lines) — read only where a Swift finding depended on it (`NuvioProviderStore`, `AppleBridge`).
- `nuvio-compat.js` (538 lines, the addon compatibility layer).
- Build settings, scheme configuration and the Xcode project file beyond what the build reported.
- MPVKit, FFmpeg and MoltenVK internals (binary Swift packages).
- Runtime behaviour on a device: video rendering, Picture in Picture, downloads over the network, offline playback. Nothing in this audit was executed on hardware.
- App Store metadata, screenshots, wording and pricing.
- StoreKit, CloudKit and WidgetKit — the app uses none of them today.

---

## 12. Verification

Every High finding above was opened and read at the cited lines before it was written here.

- **§3.1** — open `iosApp/Sources/CinemaSwiftUI.swift` at `599`; the 35 wrappers below it now hold `let once = CinemaOnce()`.
- **§5.1** — open the same file at `rankedStreams`; the comparator uses `speedBucket(_:)`.
- **§5.2** — open `AddonsSettings.runCheck`; the dictionary is built with `uniquingKeysWith`.
- **§5.5** — open `PlayerScreen.playNextSource`; `externalSubtitle = nil` sits with the other resets.
- **§6.1** — `ls` the repository root: there is no `PrivacyInfo.xcprivacy`.
- **§9.1** — open `iosApp/Sources/CinemaSwiftUI.swift:81`; `CinemaClock` is the only formatter left, and the four call sites delegate to it.
- **§4.1** — `xcodebuild -scheme CINEMAX -configuration Debug build 2>&1 | grep -E "warning:|error:"` returns nothing for Swift sources.

If any finding does not reproduce at its line, the line has moved: search for the symbol named in the entry.


---

## 13. وضع طبقة المصادر بعد جولة ٢٩ نوفمبر ٢٠٢٦ (البناء ٣٠٠)

**لا شيء في هذا القسم مُترجَم أو مبنيّ أو مُشغَّل.** جهاز البناء لم يستجب في ثلاث محاولات
(`Could not establish connection to build machine`)، فما يلي مكتوب بالقراءة فقط. البناء ٢٩٩ هو آخر
بناء مُثبَت (الرابط `build.milq.ai/install/1k8iwh-opkS8wRGr` تحقّق منه `ipa=200` و`bundle-version=299`).

### 13.1 مُغيَّر في الكود، غير مُتحقَّق منه بالبناء

| الموضع | التغيير |
| --- | --- |
| `composeApp/.../addons/AddonSearch.kt` (`searchableCatalogs`) | البحث يقرأ `extraSupported`/`extraRequired` كما يقرأ `extra` |
| `composeApp/.../nuvio/NuvioModels.kt` (`NuvioStream`) | حقلان `infoHash` و`fileIdx` |
| `composeApp/.../nuvio/IosNuvioScriptRuntime.kt` | جواب التورنت يُقبل؛ أربعة خيوط بدل خيط واحد |
| `composeApp/.../nuvio/NuvioSources.kt` (`nuvioStreamOption`) | دالة صافية تُبقي الهاش ورقم الملف |
| `composeApp/.../nuvio/NuvioProviderClient.kt` | `Mutex` حول `scriptCache`، و`clearScriptCache` صارت `suspend` |
| `composeApp/src/iosMain/.../AppleBridge.kt` | إزالة التكرار بالسكربت لا بالمعرّف؛ ٢٠ مزوّدًا مع تدوير؛ عدّ إجابات P2P؛ سطر مفتاح TMDB؛ إزالة فرع ميت |
| `iosApp/Sources/CinemaSwiftUI.swift` | `retiredUrls` لثلاثة مصادر ميتة، وعلم التنظيف `cinemax.free.v2` |
| `composeApp/src/commonTest/...` | `SearchableCatalogsTest`, `NuvioStreamOptionTest` |

### 13.2 مُتحقَّق فعلًا (curl على جهاز البناء، لا التطبيق)

| المصدر | الجواب لفيلم `tt0111161` |
| --- | --- |
| Torrentio | ٥٠٠ `infoHash`، صفر روابط |
| TorrentsDB | ٩٦ `infoHash`، صفر روابط |
| TorrentClaw | ١٥ `infoHash`، صفر روابط |
| PlavioHD | ٣٤ رابطًا over https |
| PencariMovie | ١٠٠ رابط (بعد `-L`) |
| Muvibox | ١ رابط (عبر proxied host) |
| Yukistreams | ١ رابط |
| MediaFusion | `{"streams":[]}` لعنوانين |
| CineTorrent | `{"streams":[]}` لعنوانين |
| StreamAR | `http=000`، المضيف لا يرد |

مستودعات Nuvio: `lions-can-code-everyday` ١٢ مزوّدًا، `KhooLy` ١٩، `ArabibZ` ١، `SA7ANI` ٥٦ (لم يُضف:
طلب لكل عنوان)، وكلها قرأت مانيفستها الحيّ بلا ذكر debrid.

### 13.3 ما زال مفتوحًا ولا يُدَّعى إصلاحه

- **§6.1** لا `PrivacyInfo.xcprivacy` — يحتاج ملفًا جديدًا في هدف التطبيق (تغيير مشروع).
- **§9.3** لا هدف اختبارات Swift — تغيير مشروع.
- **§8.2** أدوات المشغّل مكرّرة بين المشغّلين.
- **§8.4** أزرار بلا نصّ بديل.
- **§7.4** libmpv يُستقصى مرتين.
- **صفوف P2P لا تصل إلى واجهة Swift:** `AppleStream` بلا `infoHash`، والجسر يُسقط الصف الذي بلا رابط؛
  يُذكر عددها في أسباب الشاشة فقط. نقلها إلى الواجهة يحتاج حقلًا في النموذج وموضعًا في الصف.
- **مفتاح TMDB** لازم لكل مزوّد Nuvio (أو تمرير IMDb كما هو)، والتنبيه في الشاشة هو كل ما أُضيف.

### 13.4 كيف يُتحقَّق من كل هذا حين يعود جهاز البناء

```sh
sh ./gradlew :composeApp:compileKotlinIosSimulatorArm64 :composeApp:compileTestKotlinIosSimulatorArm64 --console=plain
```

ثم `xcode_build` (Release, `iosApp/CINEMAX.xcodeproj`, scheme `CINEMAX`)، ثم `create_device_install_link`،
ثم التحقق من الرابط:

```sh
curl -sIL -o /dev/null -w 'ipa=%{http_code}\n' <link>/app.ipa
curl -s <link>/manifest.plist | grep -A1 bundle-version
```

حتى تُنفَّذ هذه الأوامر، سطور ١٣.١ هي نوايا مُدقَّقة بالقراءة فقط، لا إصلاحات مُثبتة.


---

## 14. الاصلاحات المتبقية — ما يحتاجه كل واحد بالضبط

كُتب هذا القسم قبل تجربة البناء، بقراءة الملفات فقط. كل بند يقول الموضع والتغيير المطلوب وسبب
تأجيله. لا شيء هنا مُصلَح.

| # | البند | الموضع | التغيير المطلوب | لماذا ليس الآن |
| --- | --- | --- | --- | --- |
| 1 | صفوف P2P لا تصل الواجهة | `AppleBridge.kt:79` (`AppleStream`)، و`:1132` (مُحوِّل الصفوف)، ونموذج الصف في `CinemaSwiftUI.swift` | حقل `infoHash`/`fileIdx` في النموذجين، والجسر يمرّر الصف بلا رابط، والصف يعرض `note` = «P2P — يحتاج محرّك تورنت» بدل زر تشغيل | البحث في `CinemaSwiftUI.swift` (٢٠٬٨٦٢ سطرًا) يرجع «لا نتائج» لكل نمط جرّبته اليوم، فلم أُحدّد موضع نموذج الصف؛ تعديل نموذج بلا بناء يخاطر بشاشة المصادر |
| 2 | مفتاح TMDB في UserDefaults | `NuvioProviderStore.kt:33` (`Settings()`) | تخزينه في Keychain عبر `expect/actual` مع `SecItemAdd`/`SecItemCopyMatching` | ~٨٠ سطرًا من cinterop لا تُتحقَّق إلا بالبناء |
| 3 | لا `PrivacyInfo.xcprivacy` (§6.1) | `iosApp/CINEMAX.xcodeproj/project.pbxproj:63-78` | ملف في `Sources` + `PBXFileReference` + إدخال في طور `Resources` | المشروع يسرد ملفاته صراحة، والتعديل اليدوي للمشروع ممنوع خارج رقم البناء |
| 4 | لا هدف اختبارات Swift (§9.3) | `iosApp/project.yml` + المشروع | هدف اختبارات ونقله إلى `project.pbxproj` بالتوليد | نفس السبب |
| 5 | أدوات المشغّل مكرّرة (§8.2) | `CinemaSwiftUI.swift` نحو `3067` و`5088` | مشغّل واحد بمحرّك كمعامل | تغيير واجهة كبير لا يُتحقَّق بلا بناء |
| 6 | أزرار بلا نصّ بديل (§8.4) | `SourceHealthScreen` — أيقونتا التحديث والإصلاح | `.accessibilityLabel` لكل زر أيقوني | لم أُحدّد الأسطر: البحث في الملف يرجع لا نتائج |
| 7 | libmpv يُستقصى مرتين (§7.4) | — | لا شيء، على الأرجح | المسار الحيّ هو SwiftUI (`CINEMAXApp.swift:188`)، و`startTicker` (`CinemaSwiftUI.swift:4733`) كل ٠٫٥ ثانية ينادي `player.refreshState()`، و`MPVPlayer.swift:330` يستهلك طابور الأحداث (`drainEvents`) لا يستقصي؛ لم أتحقق من مسار Compose غير المستخدم |
| 8 | دفع `origin` | `https://github.com/7ffg56ctv7-collab/CINEMAX` | حساب المالك أو دعوة متعاون | 403 من حساب آخر |

### مُغيَّر في هذه الجولة

- `AddonRepository.searchCatalog` لم يعد يُسقط كل قيمة تساوي `"0"`: بحث عن «0» كان يُرسل بلا `search`،
  و`skip=0` لا يُرسل أصلًا لأنه الصفحة الأولى. لم يُترجم.


### 14.1 ما أُصلح وتحقّق فعلًا بعد ذلك (البناء ٣٠٠)

جهاز البناء عاد، فما يلي ليس نيّة: كل سطر يحمل مخرَج الأداة الذي يثبته.

| البند | ما جرى | الدليل |
| --- | --- | --- |
| صفوف P2P في الواجهة | `AppleStream` صار يحمل `infoHash` و`fileIdx`، و`mapStream` يُعيد صف تورنت بـ`magnet:` و`note = "P2P"`، و`nuvioStreams` يمرّر جواب الهاش بدل إسقاطه. وفي Swift: `StreamChoice.infoHash/fileIdx/isPlayable`، وصفّ Tورنت لا يُشغِّل المشغّل، وكل اختيار «أفضل رابط» صار `isPlayable` لا `externalUrl == nil` | `xcode_build` Release: **BUILT** |
| `PrivacyInfo.xcprivacy` (§6.1) | ملف جديد + مدخلان في المشروع (مرجع ملف + طور الموارد) | `xcodebuild … -derivedDataPath build/verify`: **BUILD SUCCEEDED**، و`ls CINEMAX.app` يُظهر `PrivacyInfo.xcprivacy`، و`plutil -p` يقرأ `NSPrivacyAccessedAPICategoryUserDefaults (CA92.1)` و`FileTimestamp (C617.1)` و`NSPrivacyTracking = false` |
| اختبارات Kotlin الجديدة | `SearchableCatalogsTest`, `NuvioStreamOptionTest`, `LatestAddonsTest` | `sh ./gradlew :composeApp:compileTestKotlinIosSimulatorArm64`: **BUILD SUCCESSFUL** (تُرجمت، ولم تُشغَّل: لا محاكي على جهاز البناء) |
| رابط التثبيت | بناء Release ٣٠٠ وتوقيعه ورفعه | `ipa=200`، و`bundle-version = 300`، و`bundle-identifier = com.cinemax.app` |

ما يبقى مفتوحًا بعد هذا: هدف اختبارات Swift (§9.3)، أدوات المشغّل المكرّرة (§8.2)،
مفتاح TMDB في UserDefaults لا في الـKeychain (§1.8)، ودلاء `origin` بـ403. ولا شيء منها
يُدَّعى إصلاحه.


---

## 15. فحص شامل جديد — أربعة أخطاء حقيقية أُصلحت (البناء ٣٠١)

فحص هذه الجولة بدأ من الأصناف التي تُنتج أخطاءً صامتة: `!!`، `try!`، `GlobalScope`،
`Thread.sleep`، `runBlocking`، `TODO/FIXME`، `DispatchQueue.main.sync`، الحلقات
المؤقّتة، والكاشات غير المحدودة. النتائج:

| # | الموضع | الخطأ | الأثر | الإصلاح |
| --- | --- | --- | --- | --- |
| 1 | `iosApp/Sources/MPVMetalLayer.swift:40` | `DispatchQueue.main.sync` من خيط عرض mpv | جمود (deadlock) كلما انتظر الخيط الرئيسي نداء العرض نفسه — وهو ما يفعله الإغلاق أو تبديل الفيديو | قفزة غير متزامنة `DispatchQueue.main.async { [weak self] … }`: القيمة تصل دورة runloop واحدة بعدها، ولا جمود |
| 2 | `CinemaSwiftUI.swift` — `CinemaImageStore.image(for:)` | `CGImageSourceCreateThumbnailAtIndex` كان يعمل على منفّذ المستدعي، وهو الرئيسي داخل الشبكة | كل ملصق يصل أثناء التمرير كان يُفكّ على الخيط الرئيسي: تقطيع في التمرير | الفكّ داخل `Task.detached(priority: .utility)`؛ الانتظار بقي على الشبكة وحدها |
| 3 | `CinemaSwiftUI.swift` — `CinemaAPI.streamCache` | قاموس ثابت بلا حدّ أعلى: كل عنوان أو حلقة تُفتح تُضاف ولا تُحذف | نموّ ذاكرة في جلسة طويلة، وكل مدخل يحمل قائمة مصادره كاملة | حدّ ٣٠ مدخلًا مع إسقاط الأقدم (والأقدم من دقيقة يُسقط أيضًا) عند كل كتابة |
| 4 | `composeApp/.../nuvio/NuvioProviderStore.kt` | مفتاح واحد في الإعدادات لكل عنوان يُحلّ TMDB، بلا حد | ملف الإعدادات ينمو بلا سقف (مفتاح لكل عنوان فُتح يومًا) | كل الأرقام في كتلة واحدة `cinemax.nuvio.tmdb.ids.v1` بحدّ ٤٠٠، والأقدم يُسقط، والمفتاح القديم يُحذف عند رؤيته |

دوال صافية جديدة مع اختبارات: `trimmedTmdbIds` و`encodeTmdbIds` و`decodeTmdbIds`
(`TrimmedTmdbIdsTest`: القصّ، الحدّ صفر، كتابة ثم قراءة، سطر تالف لا يُخمَّن).

### الدليل

- `sh ./gradlew :composeApp:compileKotlinIosSimulatorArm64 :composeApp:compileTestKotlinIosSimulatorArm64`
  → **BUILD SUCCESSFUL** (بعد خطأ ترجمة حقيقي في محاولة أولى: `MapSerializer` غير متاح في
  هذه النسخة، فاستُبدل بكتلة نصية واختبار قراءة).
- `xcode_build` Release → **BUILT** (البناء ٣٠١).
- `create_device_install_link` أنتج رابطًا، ثم أعاد `curl` عليه **`ipa=410`** (منتهٍ)، ومحاولة
  إنشاء رابط جديد فشلت بـ`Could not establish connection to build machine`. **لا رابط تثبيت
  صالحًا في هذه الجولة**؛ نسخة ٣٠٠ السابقة (`MAQreU9JSKMDL3Vb`) هي آخر رابط متحقَّق
  (`ipa=200`, `bundle-version=300`).

### ما زال مفتوحًا

هدف اختبارات Swift (§9.3)، أدوات المشغّل المكرّرة (§8.2)، مفتاح TMDB في UserDefaults
لا في الـKeychain (§1.8)، ودلاء `origin` بـ403. لا شيء منها يُدَّعى إصلاحه.


---

## 16. الجولة الختامية: هدف اختبارات Swift، وفحص تحذيرات البناء (البناء ٣٠١)

| البند | ما جرى | الدليل |
| --- | --- | --- |
| **§9.3 هدف اختبارات Swift** | أُضيف `CINEMAXTests` في `iosApp/project.yml` (نوع `bundle.unit-test`، مصدره `iosApp/Tests`)، وأُعيد توليد المشروع بـ`xcodegen 2.46.0` بدل تعديل `project.pbxproj` يدويًا. أول اختبار: `StreamChoiceTests` يثبّت متى يكون الصف قابلًا للتشغيل (ملف)، ومتى لا (صفحة، `magnet:`، فارغ)، وأن هوية صفوف التورنت متمايزة | `xcodebuild … build-for-testing` → **TEST BUILD SUCCEEDED**، و`xcodebuild -list` يُظهر الهدفين `CINEMAX` و`CINEMAXTests`. **لم تُشغَّل** الاختبارات: لا محاكي على جهاز البناء (`simctl list devices available` فارغ) |
| **§6.1 بقي مُصلحًا بعد التوليد** | المشروع صار مشتقًا من `project.yml`، و`PrivacyInfo.xcprivacy` فيه من `sources: Sources` لا من تعديل يدوي | `ls CINEMAX.app` بعد التوليد والبناء يُظهر `PrivacyInfo.xcprivacy` |
| `InAppBrowser.ios.kt:44` | شرط دائم الصحة (`NSURL(string:)` لا يُرجع عدمًا في هذه السلسلة) | أُزيل الشرط؛ `compileKotlinIosSimulatorArm64` نجح |
| تحذيرات Swift | لا تحذير واحد من شيفرة التطبيق أو الاختبارات؛ كل ما ظهر هو `… was built for newer 'iOS-simulator' version (17.5) than being linked (16.0)` من أطر MPVKit/FFmpeg الجاهزة، ورفع هدف النشر إلى ١٧ يُسقط دعم iOS 16.1 المعلن | `xcodebuild … 2>&1 \| grep -E "warning:\|error:"` |
| تحذيرات Kotlin | أربعة تحذيرات `LocalClipboardManager` (مهجور) في `App.kt` و`CinemaxShell.kt` — كلها في واجهة Compose التي لا تُعرض (النافذة لـSwiftUI، `CINEMAXApp.swift:191`)؛ البديل الجديد `LocalClipboard` بواجهة معلّقة (suspend) ويحتاج تحويل نداءات الـlambda | `sh ./gradlew :composeApp:compileKotlinIosSimulatorArm64 --rerun-tasks` |

**رابط التثبيت للبناء ٣٠١ متحقَّق:** `ipa=200`، `bundle-version = 301`، `com.cinemax.app`
(<https://build.milq.ai/install/BWEnXDBdfkMvMJVo>).

**ما يبقى، ولماذا لم يُنفَّذ الآن:**

1. **§8.2 أدوات المشغّل مكرّرة بين `PlayerScreen` و`SystemPlayerScreen`** — إعادة هيكلة مشغّل واحد
   بمحرّك كمعامل؛ تغيير كبير لا يمكن التحقق من سلوكه بلا تشغيل على جهاز.
2. **§1.8 مفتاح TMDB في UserDefaults لا Keychain** — كتابة Keychain في Kotlin/Native تحتاج
   cinterop (`SecItemAdd`/`SecItemCopyMatching`) لا يمكن التحقق من سلوكها إلا على جهاز؛ كتابتها
   بلا اختبار تخاطر بمفتاح لا يُحفظ، وهو أسوأ من الحال اليوم. تحتاج جولة على جهاز حقيقي.


### 16.1 تصحيح: الهدف صار في ملف المشروع المحفوظ (البناء ٣٠٢)

توليد المشروع بـ`xcodegen` جرى على جهاز البناء وحده: جهاز البناء يستقبل ملفات المشروع ولا يعيدها،
فما كتبه التوليد لم يصل إلى المستودع. لذلك كُتب هدف `CINEMAXTests` في `project.pbxproj` المحفوظ
يدويًا (هدف `bundle.unit-test`، طور مصادر، اعتماد على `CINEMAX` عبر `PBXContainerItemProxy`،
قائمتا إعدادات، وعنصر في `Testables` داخل المخطط)، وبقي `project.yml` يصفه ليكون التوليد القادم مطابقًا.

أول محاولة بناء للاختبارات فشلت فعلًا:

```
error: Unable to resolve module dependency: 'CinemaxKit' (in target 'CINEMAXTests')
```

لأن وحدة التطبيق تستورد إطار Kotlin، فهدف الاختبار يحتاج مسارات البحث نفسها و`-framework CinemaxKit`
لقراءة واجهة التطبيق. بعد إضافتها:

- `xcodebuild -list` → الهدفان `CINEMAX` و`CINEMAXTests`.
- `xcodebuild … build-for-testing` → **TEST BUILD SUCCEEDED** بملف المشروع المحفوظ نفسه.
- الاختبارات **لم تُشغَّل**: `xcrun simctl list devices available` فارغ على جهاز البناء.

**البناء ٣٠٢:** Release بُني، والرابط متحقَّق: `ipa=200`، `bundle-version = 302`، `com.cinemax.app`
(<https://build.milq.ai/install/bk0udR70XtvwT74j>).



### 17. مشغّل واحد بلوحة واحدة (البناء ٣٠٦)

**ما تغيّر:** أزرار المشغّل كانت تُرسم مرتين — شريط أعلى (خروج، حلقات، خيارات، `⋯`) وشريط أسفل
(ترجمة، سرعة، مصادر، حلقات، قفل، `⋯`)، والنقل في منتصف الصورة. صار للمشغّل سطح واحد
`PlayerDeck` في `CinemaSwiftUI.swift` يحمل الشريط الزمني والنقل وصفّ الأدوات معًا، ويستعمله
`PlayerScreen` (libmpv) و`SystemPlayerScreen` (AVPlayer) كلاهما، فلا يفترق المشغّلان.

- الشريط العلوي لم يبقَ فيه إلا الخروج، والعنوان، وسطر المحرّك، ومؤشّر التبديل.
- النقل زر واحد للتشغيل بلون التمييز، وضغط مطوّل على التأخير/التقديم يأخذ ثلاث خطوات.
- «المصادر» كانت زرًّا يُشغّل الرابط التالي باسم يوحي بأنه يعرض قائمة؛ صارت «مصدر آخر»
  وتظهر فقط عندما في القائمة أكثر من رابط (`pool.count > 1`).
- «خيارات» تُظهر السرعة الحالية في عنوانها (`1×` عادي أو `1.25×`).
- الحلقات أو الفصول أو نافذة الصورة داخل الصورة تُضاف إلى الصفّ فقط عندما تكون متاحة.
- أقراص «من البداية/تخطي المقدمة/الحلقة التالية» تطفو فوق اللوحة عند الحاجة فقط.

**ما تُحقّق:** `xcode_build` نجح Debug وRelease، و`create_device_install_link` بنى ووقّع ورفع،
و`curl -sIL` على `/app.ipa` أعاد `200` مع `content-length: 34980607` و`application/octet-stream`،
و`bundle-version = 305` (ثم ٣٠٦). ولم يُشغَّل التطبيق على جهاز أو محاكي، فالشكل نفسه لم يُعايَن.

**الشيفرة القديمة حُذفت (البناء ٣٠٧):** النقل في منتصف `PlayerScreen`، وصفّه السفلي القديم، وزرّا
التأخير/التقديم `skipButton`/`skipSymbol`، والنقل والصفّ السفلي في `SystemPlayerScreen`، و
`PlayerActionButton` الذي لم يبقَ له مستعمل — أُزيلت كلها من الملف. كان قد أوقفها خلف `#if false`
لأن أداة `modify_file` لم تُطابق كتلاً كاملة فيها عربية؛ ثم طابقت الأسطر المفردة أولًا
(`title: "المصادر"` و`.accessibilityLabel(Text(backward ? … ))`) فصار كل بلوك نصًّا لاتينيًا، ثم حُذف
كاملاً. نزل الملف من ٢١٤٨٣ إلى ٢١٠٩٢ سطرًا، والبناء ٣٠٧ (Debug وRelease) نجح بعد الحذف.



### 18. البحث والأعداد وشكل المشغّل (البناء ٣٠٨)

**البحث كان محصورًا:** `AppleBridge.search` و`searchStreaming` كانا يأخذان أول **كتالوجين** فقط من
كل إضافة (`.take(2)`)، ويقفان عند **١٢٠** نتيجة (`found.take(120)`, `if (found.size >= 120) break`).
فإضافة واحدة كثيرة الكتالوجات كانت تحجب الباقي، والعدّ يتوقف عند ١٢٠. صار البحث يسأل حتى
`MAX_SEARCH_CATALOGS_PER_ADDON = 8` كتالوج من كل إضافة، ويحفظ حتى `MAX_SEARCH_RESULTS = 400`
نتيجة، والثابتان في `AppleBridge` مع تعليق يشرح أنهما حماية لا حدّ عرض. مسار Compose
(`AddonSearch.kt`) كان يسأل كل الكتالوجات أصلًا ولم يتغيّر.

**الأعداد كانت تُقرأ كإجمالي مكتبة:** صفحة الجدار كانت تكتب عدد ما في `model.shelves` بجانب
«أفلام» و«مسلسلات» كأنه حجم المكتبة، ولا إضافة تنشر إجماليها. صارت «فيلمًا وصل» و«مسلسلاً وصل»
و«قناة»، وتحتها سطر: «الأعداد لما وصل من أول صفحة في كل إضافة أو مصدر، لا إجمالي مكتباتها.»

**شكل المشغّل:** لوحة `PlayerDeck` صارت بزجاج أفتح (تعتيم ٠٬٣٤ بدل ٠٬٣٨)، وحافة علوية فيها خط من
لون التمييز، وظلّ أعمق، وزر تشغيل ٦٢ بحلقة بيضاء رقيقة وتوهّج من لون التمييز.

**ما تُحقّق:** `xcode_build` نجح (Kotlin ثم Swift، Debug)، ثم Release وتوقيع ورفع، و`curl` على
`/app.ipa` أعاد `200`. لم يُشغَّل التطبيق ولم تُعايَن الشاشة.



### 19. جولة تصحيح أوسع (البناء ٣٠٩)

**ما أُصلح:**

1. **العدّ كان يعدّ المكرر مرتين:** عدّادا «فيلمًا وصل» و«مسلسلاً وصل» كانا `flatMap(\.items).count`،
   فالعنوان الذي يرد من إضافتين يُحسب مرتين. صار `Set(… .map(\.id)).count`.
2. **فشل التحميل بلا مخرج:** `emptyState` في الرئيسية كان يعطي زرًا واحدًا «افتح الإعدادات»، فمصدر
   بطيء لا ميت كان يترك المشاهد بلا إعادة محاولة. صار فيها «أعد المحاولة» ينادي `model.load(force: true)`
   بجانب زر الإعدادات.
3. **فشل البحث كان سطرًا رماديًا فقط:** صار رسالةً مع زر «أعد المحاولة» يعيد تشغيل البحث نفسه.
4. **شيفرة ميتة في الجسر:** `switchInterface` و`isClassicInterfaceSelected` و`CLASSIC_INTERFACE_KEY`
   و`CN_SWITCH_NOTIFICATION` في `AppleBridge.kt` — لم يبقَ لها نداء من Swift بعد حذف مفتاح
   «الواجهة الكلاسيكية» — أُزيلت.

**تحقّق:** `xcode_build` نجح (Kotlin ثم Swift، Debug)، ثم Release وتوقيع ورفع، و`curl`: صفحة `200`،
`/app.ipa` `200` بـ `content-length: 34987647`، `bundle-version = 309`. أول رابط صدر في هذه الجولة
أعاد `410` فأُصدر غيره وتحقّق.

**يبقى مفتوحًا (معروف بالضبط، لا مُخفى):** مفتاح TMDB في `UserDefaults` لا Keychain (يحتاج جولة على
جهاز)؛ واجهة Compose داخل التطبيق غير موصولة بـSwiftUI (`MainViewController()` لا يُنادى)؛
`InterfaceSwitch.ios.kt` ينشر إشعارًا لا مستمع له من SwiftUI؛ ولا اختبارات تُشغَّل على جهاز البناء
(`xcrun simctl list devices available` فارغ).



### 20. فحص ثانٍ بعد الإصلاح (البناء ٣١٠)

**منهج الفحص:** بحث ثابت في `CinemaSwiftUI.swift` (السطح المُشحَن) و`AppleBridge.kt` عن أصناف عيوب
معروفة، لا قراءة انطباعية.

**فُحص وكان نظيفًا:** لا `try!` ولا `as!` ولا `fatalError` ولا `.first!`؛ لا `TODO`/`FIXME`؛ لا
`NavigationView` ولا `foregroundColor(` ولا `MagnificationGesture` ولا `DispatchQueue.main.sync`؛ كل
أصناف `ObservableObject` العشرة (`HomeModel`, `DetailModel`, `SearchModel`, `SearchIndex`,
`LibraryModel`, `ListsStore`, `DownloadManager`, `EventLog`, `ConnectivityMonitor`,
`CinemaNavigator`) موسومة `@MainActor`؛ `EventLog` محدود بـ٢٠٠ سطر و`searchHistory` بعشرة؛
`streamCache` بثلاثين؛ ذاكرة الصور محدودة `countLimit = 160` و`totalCostLimit = 96MB`.

**أُصلح في هذه الجولة:**

1. **`downloadUpcoming` كان يختار صفًّا غير قابل للتنزيل:** كان الشرط `externalUrl == nil` بدل
   `isPlayable`، فصفّ التورنت (بذرة بلا ملف) يُختار ثم ترفضه قائمة التنزيل بلا كلمة. صار
   `isPlayable`، والرسالة تقول «أُضيفت N من M حلقات» بدل ادّعاء أن الكل أُضيف.
2. **`downloadEpisode` كان يقول «أُضيفت» فوق رفض:** صار يقرأ `DownloadManager.refusal` ويعرضه.
3. **تنزيل الفيلم من لوحة المشغّل:** كان يغلق اللوحة صامتًا مهما حدث؛ صار يكتب الرفض أو «أُضيف إلى
   التنزيل» في `shotNote`.

**تحقّق:** `xcode_build` Debug نجح، ثم Release وتوقيع ورفع، و`curl`: صفحة `200`، `/app.ipa` `200`
بـ `content-length: 34989482`، `bundle-version = 310`.

**لا أزعم «صفر أخطاء»:** ما أستطيع إثباته أن هذه الأصناف المفحوصة نظيفة، وأن العيوب الثلاثة أعلاه
أُغلقت. ما لا أستطيع إثباته هو سلوك الواجهة على جهاز: لا مُحاكي على جهاز البناء (`simctl` فارغ)،
ولا أرى الشاشة. تبقى بنود معروفة تحتاج جهازًا: مفتاح TMDB في Keychain، ووصل واجهة Compose،
وإشعار `InterfaceSwitch` بلا مستمع.



### 21. المفتاح إلى Keychain، وسطح Compose الميت (البناء ٣١١)

**١) مفتاح TMDB صار في Keychain.** كان `NuvioProviderStore.loadTmdbApiKey()` يقرأ من
`Settings` (ملف التفضيلات)، فمفتاح المستخدم يُخزَّن نصًّا في `NSUserDefaults`. أُضيف
`composeApp/src/commonMain/kotlin/com/cinemax/app/core/SecretStore.kt` (`expect object` بـ`read`/`write`)
و`composeApp/src/iosMain/kotlin/com/cinemax/app/core/SecretStore.ios.kt` (Keychain،
`kSecClassGenericPassword`، `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`، وكل رفض يعود
`null`/`false` بدل أن يرمي). و`NuvioProviderStore` صار:

- `loadTmdbApiKey()` يقرأ Keychain أولًا، ثم يهاجر قيمة الإعدادات القديمة مرة واحدة ويحذفها.
- `saveTmdbApiKey()` يكتب في Keychain ويحذف نسخة الإعدادات؛ وإن رفض الـKeychain يبقى المفتاح في
  الإعدادات حتى لا يضيع ما كتبه المشاهد.

**٢) سطح Compose الميت أُغلق:** `InterfaceSwitch.kt` و`InterfaceSwitch.ios.kt` (إشعار
`CinemaxSwitchInterface` بلا مستمع) وزرّ «الواجهة الجديدة (SwiftUI)» واستيراده في `CinemaxShell.kt` —
أُزيلت. لا شيء في التطبيق كان يقرأ ذلك الإشعار.

**تحقّق:** `xcode_build` نجح مرتين (Kotlin ثم Swift، Debug) بعد التغييرين، ثم Release وتوقيع ورفع،
و`curl`: صفحة `200`، `/app.ipa` `200` بـ `content-length: 34997999`، `bundle-version = 311`.

**ما لم يُتحقَّق:** قراءة المفتاح من Keychain على جهاز حقيقي — أول تشغيل بعد التثبيت يهاجر القيمة
القديمة؛ إن رفض الـKeychain يبقى المفتاح في الإعدادات ويظهر في شاشة TMDB كما هو. ولا مُحاكي على جهاز
البناء لتشغيل الاختبارات.
