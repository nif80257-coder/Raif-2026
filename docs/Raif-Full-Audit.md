# فحص Řaif كاملًا — نتيجة واحدة، ودليلها

**تاريخ الفحص:** ٢ ديسمبر ٢٠٢٦. **النطاق:** المستودع كاملًا (`composeApp` مشتركًا و`iosMain`،
وإطار `iosApp`)، لا ملفات منفصلة. **الأدوات:** ترجمة Gradle كاملة، وربط ثنائي الاختبارات، وبناء
تطبيق المحاكي، وفحص نصّي للمستودع كله.

## 1. الحكم

**التطبيق كان لا يُترجم إطلاقًا وقت بدء الفحص.** سبب واحد، وليس عيبًا منطقيًا في الميزات:

| العيب | ما كان | ما صار |
|---|---|---|
| إعلان `Motion` مرتين في `core/ui/Tokens.kt` | كائن `Motion` قديم (`instantMillis`… و`standard` كـ`Easing`) وكائن جديد مُدرَج فوقه (`instant`، `quick`، `standard = 220` كعدد) — عشرات الأخطاء: `Conflicting declarations`، و`Unresolved reference 'sheetEnterMillis'`، و`Argument type mismatch: 'Int' but 'Easing' was expected` في `NavigationBar` و`PosterZoomActionOverlay` و`TabletDetailHero` و`SettingsSearch` | كائن واحد يحمل مجموعتَي الأسماء بمعنى واحد لكل اسم، و`standard` بقي `Easing`، ودور الـ٢٢٠ms صار `reveal` |

هذه الأخطاء لم تكن من عمل هذه الجلسة: `git status` يُظهر تعديلات غير مُودَعة على `Tokens.kt`،
و`CinematicEffects.kt`، و`PartyDetails.kt`، و`PartyCode.kt`، و`PartyUi.kt`، و`OpeningOverlay.kt`،
و`LibraryDownloadsButton.kt`، و`CODE_AUDIT.md`، مع ملف غير متعقَّب `docs/Raif-Interface-Review.md`.
من حرّرها أضاف أسماء حركة جديدة قبل أن تُضاف الأدوار القديمة، فبقي المشروع غير قابل للبناء.

**بعد الإصلاح: الترجمة والربط والبناء كلها تمرّ.**

## 2. الأدلة

| الفحص | الأمر | النتيجة |
|---|---|---|
| ترجمة الكود كله | `:composeApp:compileKotlinIosSimulatorArm64` | **نجح** (٣١ ث) |
| ترجمة الاختبارات وربطها | `compileTestKotlinIosSimulatorArm64` + `linkDebugTestIosSimulatorArm64` | **نجح** (٦ ث) |
| بناء التطبيق كاملًا | `xcode_build` `Debug` لمخطط `iosApp` | **نجح** |
| تشغيل الاختبارات | `:composeApp:iosSimulatorArm64Test` | **لم يحدث**: `simctl: … Operation not permitted` — ماك البناء بلا محاكٍ |

## 3. نظافة الكود — ما فُحص وما وُجد

| الفحص | العدد | الحكم |
|---|---|---|
| `!!` (تأكيد غير آمن) في `commonMain` | **٠** | سليم |
| `TODO(` / `FIXME(` / `XXX(` | **٠** | سليم |
| `catch (Throwable\|Exception)` | ١٤٤ في ٧٥ ملفًا | **صنف خطر قائم** |
| منها يُعيد رمي `CancellationException` صريحًا | ٦٦ في ٣٤ ملفًا | الباقي ~٧٨ كتلة قد تبتلع إلغاءً |

**أخطر الملفات بعدد كتل الالتقاط:** `WatchProgressRepository` (١٠)، `WatchedRepository` (٨)،
`AuthRepository` (٥)، `MetaDetailsScreen` (٤)، `LibraryRepository` (٤)، `AvatarRepository` (٤)،
`TraktProgressRepository` و`ServerMatcher` و`DebridProviderApis` (٣ لكل منها).

**ما أُصلح في هذا الصنف:** مسار الإقلاع كله (`AppGate`، `MainAppContent`، `App`) صار يستعمل
`runCatchingCancellable` بدل `runCatching` أمام كل استدعاء قد يعلّق. الباقي في مسارات الشبكة
والمزامنة، حيث يُعالَج الإلغاء في الغالب عند حدود الطلب.

## 4. عيوب أُغلقت في الجولات السابقة (مرجع لا يُعاد فتحه)

- الإغلاق بعد رمز الدخول: حُرِّس كل استدعاء على مسار البوابة، وأُضيف **بدء آمن** بعد تشغيلين فاشلين.
- طبقة إقلاع لا تُرفع: لها الآن سقف ١٥ ثانية.
- `SwitchProfileStep` يكتب المرحلة قبل التنفيذ، والتقرير يحمل آخر عشر مراحل بزمنها بالمللي ثانية.
- أيقونة `MenuBook` تنقلب في العربية: صارت `AutoMirrored`.
- رابط الانهيار غير مقروء من الخارج: بطاقة «نسخ التقرير» + ملف `raif-launch.txt`.

## 5. ما لم يُفحص ولا يُدَّعى

- **التشغيل:** لا خطوة واحدة جرت على جهاز أو محاكٍ في هذه الجلسة؛ كل «نجح» أعلاه ترجمة أو ربط أو بناء.
- **السلوك:** المصادر، المشغّل، التحميلات، المزامنة، Party — لم تُجرَّب سلوكيًا.
- **الشبكة:** النفق المثبَّت لم يُشغَّل على مقبس حقيقي.
- **الأداء:** القياس موجود في التقرير (زمن كل مرحلة)، لكن لا رقم من جهاز بعد.

## 6. الخطوة التالية

1. تثبيت البناء الأخير على الجهاز، وإدخال رمز `305`، ونسخ تقرير آخر تشغيل — هو ما يسمّي سبب
   الإغلاق إن بقي، ويؤكّد أن سطحًا واحدًا صار هو المُقلع.
2. تخفيض كتل الالتقاط الكبيرة إلى `runCatchingCancellable` في: `WatchProgressRepository`،
   `WatchedRepository`، `AvatarRepository` — ثلاث دفعات صغيرة قابلة للتحقق بالترجمة.
3. تشغيل `commonTest` في CI حين يتوفر runner من نوع `hosted`؛ الآن الترجمة والربط هما الحدّ.

## 7. سطح الإقلاع — العيب المفتوح ودليله

**الدليل من الجهاز:** تقرير آخر تشغيل (عدّاد البدء الآمن ١٢، أي أن الشاشة الرئيسية لم تُبلَغ)
ينتهي عند `gate:Main @129ms` ثم **`compose-start @165ms`**، وبلا نصّ انهيار لا من Kotlin ولا من
Objective-C. و`compose-start` يكتبه `nuvioComposeViewController` وحده (`MainViewController.kt:130`)،
أي أن الموت وقع أثناء إنشاء **سطح تبويب** لا سطح البوابة: البوابة تُنشأ بـ`ComposeUIViewController`
مباشرة. وبلا استثناء مسجَّل، فالخطأ تحت وقت التشغيل — في السطح نفسه — لا في كود التطبيق.

**ما كان:** `NativeNavContentView` يرسم البوابة في سطح Compose، ثم في تحديث SwiftUI واحد يُنشئ أربعة
سطوح أخرى — سطحًا لكل تبويب (`nativeTabs`) — وسطح البوابة ما زال حيًّا يرسم: خمسة أسطح Compose معًا،
وأولها يُنشأ هو ما أنهى كل تشغيل. ويُضاف إليه أن سطحي البوابة والرئيسية كانا يشغّلان وقت التطبيق
مرتين، وأن ذاكرة خمسة أسطح Skia/Metal هي ما ضاعف حجم التطبيق في الذاكرة.

**ما صار:** `NuvioComposeSurfaces.hostsTabsInsideCompose = true` في `ContentView.swift` — سطح واحد
للتطبيق كله: البوابة واختيار الملف والتبويبات شجرة Compose واحدة، وشريط التبويبات شريط Compose
الخاص به. ومسار الشريط الأصلي (سطح لكل تبويب) محفوظ خلف الثابت نفسه، وشرطه أن يُنزَل سطح البوابة
قبل إنشاء سطح التبويب الأول، فلا يوجد سطحان معًا. وسطر `raif-launch.txt` صار يسمّي المعمارية التي أقلعت.

**ما لم يُتحقَّق:** لا تشغيل على جهاز بعد هذا التغيير. الأدلة المتوفرة: `xcode_build` لمخطط `iosApp`
(`Debug`) **نجح**، ورابط التثبيت (`Release`) بُني ورُفع، وصفحته وملفه `app.ipa` تردّان `200`، و
`manifest.plist` يحمل `com.raif.stream` / `169`. أما سبب الإغلاق نفسه فمستنتج من التقرير، لا مُشاهَد
على جهاز — والتقرير التالي هو ما يؤكّده أو يدحضه: غياب `compose-start` من مراحله يعني أن السطح الواحد
أقلع، وظهور استثناء Kotlin فيه يعني أن العيب كان في تركيب الواجهة لا في عدد الأسطح.

**قاعدة هذا الفحص:** كل سطر أعلاه يحمل أمرًا أو ملفًا يمكن إعادة التحقق منه، وما لم يُشغَّل مكتوب
بأنه لم يُشغَّل.


## 8. الإلغاء المبلوع — دفعة `runCatching`

**العيب:** `runCatching { … }` في كتلة `suspend` يمسك `CancellationException` أيضًا، فيُقرأ خروج
الشاشة أو تبديل الملف «فشلًا»: خطأ يُكتب في الحالة، ومزامنة تُسجَّل فاشلة، وطلب يُعاد بعد الإلغاء.

**ما صار (بالملفات، وكلها مرّت بالترجمة):**

- `DebridSettingsPage.kt` — فحص المفتاح: الإلغاء يُعاد ولا يُقرأ «مفتاحًا غير صالح».
- `FolderDetailRepository.kt` — تحميل تبويب مُستبدَل: إلغاؤه لا يكتب خطأً في التبويب الجديد.
- `RaifUpdatesRepository.kt`، `AppUpdaterRepository.kt` — فحص التحديث: الإلغاء ليس فشلًا في `Result`.
- `DisintegrationEffect.kt` — إلغاء أثر التلاشي لا يُبلَّغ «انتهى».
- `M3uPlaylist.kt`، `AddonDirectoryRepository.kt`، `AddonRepository.kt` (٣ مواضع)،
  `AddonPausedRecheck.kt` — طلبات المصادر: الإلغاء لا يُقرأ مضيفًا فاشلًا ولا مصدرًا معطّلًا.
- `HomeCatalogSettingsSyncService.kt` (سحب ودفع) — مزامنة: الإلغاء ليس فشل مزامنة.
  (`CollectionSyncService.kt` يستعمل `runCatchingCancellable` أصلًا، فلا تغيير فيه.)
- `WhereToWatchRepository.kt`، `SeriesGraphApi.kt` — «أين تشاهد» وتقييمات المواسم: الإلغاء لا
  يُخزَّن جوابًا فارغًا.
- `PlayerScreenRuntimeSubtitleActions.kt`، `ExternalPlaybackProgress.kt` — المشغّل: الإلغاء لا
  يصير سطر خطأ في الترجمة ولا بلاغ توقّف فاشل.
- `PartyRepository.kt`، `PartyCompanion.kt` — قناة الحفلة: إلغاؤها عند الخروج ليس فشل قناة.

**ما لم يُتحقَّق:** الترجمة وحدها (`:composeApp:compileKotlinIosSimulatorArm64` — `BUILD SUCCESSFUL`)،
ولا تشغيل ولا تقرير جهاز لهذه الدفعة؛ عيب الإقلاع في القسم ٧ هو ما ينتظر تقرير الجهاز التالي.


## 9. P2P/Torrent والبحث العربي

**دليل الترجمة:** `:composeApp:compileKotlinIosSimulatorArm64` أعطى تشخيصًا واحدًا فقط
(`Unresolved reference 'BACKUP_SOURCE_SLOW_MS'` في `StreamFetchSupport.kt:79`)، وأُصلح بعدها
بالمرجع `StreamListEngine.BACKUP_SOURCE_SLOW_MS`. بعد هذا الإصلاح انقطع اتصال جهاز البناء
(`Could not establish connection`) فلم تُعَد الترجمة على آخر أربعة تعديلات: إصلاح المرجع نفسه،
وتوقّعات `StreamSourceTimeoutTest`، وتنظيف تعليق قديم، و`best?.originalTitle`.

**P2P — ما تغيّر فعلًا:**

- `PublicTrackers.kt` — صار ترتيب الإعلان: تراكرات المصدر نفسه أولًا ثم القائمة العامة؛
  وإزالة التكرار صارت بحسب الحالة (`lowercase`) فالعنوان المكتوب مرتين بحرفين مختلفين يُسأل مرة؛
  وأُضيفت مراسي HTTPS (tamersunion، qu.ax، dler، opentracker، gbitt) لأن HTTP يردّ في رحلة واحدة
  على شبكة تخنق UDP.
- `P2pStreamingEngine.ios.kt` — مهلة `MetadataReadyTimeoutMs = 15s` حول انتظار بيانات التورنت،
  ومهلة `PrepareStreamTimeoutMs = 30s` حول انتظار بداية الملف متصلة: swarm ميت يفشل برسالة صريحة
  بدل أن يعلّق المشغّل بلا نهاية، والمرشّح التالي يُجرَّب.
- `StreamListEngine.kt` + `StreamFetchSupport.kt` — المصدر الذي قيس بطيئًا (٨s أو أكثر) أو الذي
  عدّه المستخدم احتياطًا يُعطى **٤ ثوانٍ صارمة** بدل ميزانية متكيّفة؛ والاختيار صار
  `streamSourceTimeoutMs(average, isBackupSource)`.
- `StreamFetchSupport.kt` — ترتيب التورنتات صار يحسب `swarmStartRank` (تراكرات المصدر نفسه + فهرس
  الملف) بدل أن يرجّح من أجاب أولًا، بعد الجاهزية وقبل الحجم.
- `StreamSourceTimeoutTest.kt` — التوقّعات الجديدة: البطيء ٤s، والاحتياطي ٤s، و٧٫٩s يحتفظ بالميزانية.

**P2P — ما لم يُنفَّذ ولماذا:**

- **أولوية القطع (أول وآخر قطعة / moov atom)** و**سقف اتصالات الأقران** داخل محرّك C
  (`nuvio_engine`) الموزَّع كـ`NuvioEngine.xcframework`: لا دالة في رأسه تضبط أولوية القطع ولا حد
  الأقران، ولا يُعاد بناء المحرّك من هذا الجهاز. هذا يحتاج بناء محرّك جديد برأس يفتح `piece_priority`،
  لا تعديل Kotlin.
- **عدد البذور صار يُقرأ من نصّ المصدر:** `StreamFetchSupport.kt` — `torrentSeeders()` يقرأ
  `👤 42` (Torrentio) و`Seeders: 42` (MediaFusion) و`S:42`، و`isDeadSwarm()` يميّز السرب
  المكتوب «٠ بذور»، و`torrentSeederCount()` هو المحلّل. والبروتوكول نفسه لا يحمل الحقل، فالمصدر
  الذي لا يكتب عددًا لا يُعامَل ميتًا. الترشيح يقع في `sortedForGroupedDisplay` بشرط أن يبقى غيره،
  والترتيب: الجاهزية ← التراكر/الفهرس ← **عدد البذور** ← الحجم. والمحلّل مُختبَر في
  `StreamSwarmSeedersTest.kt` (١٠ حالات) — **لم تُشغَّل** لأن `simctl` معطوب على جهاز البناء.
- **الإصدار التدريجي** موجود أصلًا: `StreamListEngine` ينشر كل مصدر عند وصوله عبر `Channel`،
  والترتيب يقدّم المباشر والمخزَّن قبل التورنت. ضبط التخزين المؤقت في الذاكرة (256 MB) وسخونة
  التورنت (5 دقائق) كانا مضبوطين بالفعل، ويُقرأ من `nuvio_engine_config`.

**التشفير — ما تغيّر فعلًا (هذه الجولة):**

- `commoncrypto_shim.h` + `PluginCrypto.ios.kt` + `JsBindings.kt` — أُضيف **SHA-224** إلى التجزئة
  (`CC_SHA224`، ٢٨ بايت) و`HMAC-SHA224` (فهرس Apple `kCCHmacAlgSHA224 = 5`) وقائمة أسماء
  CryptoJS (`__normalizeHashName`)؛ PBKDF2 كان يدعمه أصلًا. SHA-1 وBase64 روجعا: SHA-1 يُستدعى
  `CC_SHA1`، وBase64 يفكّ `-`/`_` ويضيف الحشو.
- **غير مدعوم على iOS:** `pluginSign`/`pluginVerify` يرميان `UnsupportedOperationException`
  (توقيع غير متماثل RSASSA/ECDSA) — يحتاج تحليل DER (SPKI/PKCS#8) و`SecKeyCreateSignature`،
  ولم يُنفَّذ في هذه الجولة.
- **التحقق:** `:composeApp:compileTestKotlinIosSimulatorArm64` — `BUILD SUCCESSFUL` (ومن ثمّ
  `compileKotlinIosSimulatorArm64` الذي يسبقه)، وبناء الجهاز `Release` رُفع كبناء `175`. التشغيل
  نفسه لم يجرِ: `bootIosTestSimulator` معطوب (`simctl: Operation not permitted`)، فحالات
  `StreamSwarmSeedersTest` العشر مكتوبة ومترجمة ولم تُنفَّذ.

**البحث العربي — ما تغيّر فعلًا:**

- `SearchTextMatch.kt` — التطبيع صار يطوي: ؤ→و، ئ→ي، ک→ك، ی→ي، ھ→ه، ﻻ→لا، ﻼ→لا، ٱ→ا،
  والأرقام العربية ٠-٩ والفارسية ۰-۹ إلى ٠-٩، مع ما كان (أ إ آ→ا، ى→ي، ة→ه، التشكيل والتطويل).
  وأُضيف `containsArabicScript`، و`rankByWordMatch(items, queries, title)` الذي يبقي أفضل نتيجة
  لكل عنوان عبر الاستعلامين.
- `TmdbService.kt` — `searchOriginalTitle(query, mediaType)`: `search/multi` على TMDB مع ذاكرة
  مؤقتة (٦٤ استعلامًا، والفشل يُخزَّن فارغًا) يُرجع العنوان الإنجليزي الأصلي؛ و`buildTmdbUrl` صار
  يرمّز كل قيمة (`encodeURLParameter`) فالسؤال العربي لم يعد يصل كـURL غير صالح.
- `SearchArabicResolver.kt` (جديد) — يستعمل `TmdbService.searchOriginalTitle` بمفتاح مُطبَّع
  وذاكرة، ويُصفَّر عند `SearchRepository.reset()`.
- `SearchRepository.kt` — `toSection`: الكتالوج الذي يردّ فارغًا على سؤال عربي يُسأل مرة ثانية
  بالعنوان الإنجليزي، والعنوان يُرتَّب بالاستعلامين. (البحث على الخادمات لم يتغيّر بعد.)
- **الترميز** في `buildCatalogUrl` كان صحيحًا أصلًا (نسبة كل بايت UTF-8)؛ الترميز الناقص كان في
  `TmdbService` وحده.
- **الـ٣٥٠ms** موجود أصلًا في `SearchScreen` مع إلغاء الطلب السابق (`activeJob?.cancel()`)، فلا تغيير.
