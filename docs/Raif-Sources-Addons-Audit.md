# Raif — المصادر والملحقات: كشف الأخطاء وإصلاحها

مراجعة قراءةِ كود وإصلاح، لا تشغيلِ تطبيق. ما وُصف هنا «مُصلَحًا» تُرجم في الجهاز البعيد، ولم تُشغَّل اختباراته: لا محاكي على ذلك الجهاز (`simctl` يعيد `Operation not permitted`).

## ما أُصلح

| الرقم | الموقع | الوصف | الخطورة | الإصلاح | الدليل | الحالة |
|---|---|---|---|---|---|---|
| 1 | `streams/StreamListEngine.kt:72` | قناة إجابات المصادر كانت `Channel.BUFFERED` (٦٤ خانة) بينما `taskCount` يُحسب من عدد المصادر، وورقة المصادر تحمل أكثر من ذلك؛ فإضافات مضمّنة كثيرة تُجيب فورًا، تمتلئ القناة، يُسقط `trySend` ما بعدها، ثم ينتظر القارئ `receive()` إلى الأبد — فتظل الورقة «تحمّل» بلا نهاية | عالية (تعليق) | `Channel(capacity = taskCount.coerceAtLeast(1))`، وتصحيح رسالة السجل التي كانت تقول «بعد إغلاق القناة» | `commonTest/.../StreamLoadBatchDeliveryTest.kt` (٦٥ مصدرًا، مهلة ١٠ ثوانٍ) + `compileTestKotlinIosSimulatorArm64` نجح | مُصلَح ومُترجَم؛ لم يُشغَّل |
| 2 | `addons/AddonManifestParser.kt` `resolveAgainstManifest` | شعارٌ بمسار من جذر المضيف `/assets/logo.png` كان يُقرأ بجانب `manifest.json`: الحساب قطع العنوان عند أول `/` فوقع على التي في `https://`، فصار `https://host/addons/one/assets/logo.png` بدل `https://host/assets/logo.png` | متوسطة (صور مكسورة) | حساب الأصل من `scheme://authority` ثم لصق المسار | اختباران في `AddonManifestExtrasTest` (جذر + نسبي) | مُصلَح ومُترجَم؛ لم يُشغَّل |
| 3 | `addons/AddonManifestParser.kt` `resources` / `catalogs` | مدخل واحد غير مقروء في `resources` (مصفوفة، رقم، أو كائن بلا `name`) أو في `catalogs` (بلا `type`/`id`) كان يرمي استثناءً فيُرفض المانيفست كله، فلا تُثبَّت إضافة تُجيب عادةً | متوسطة (رفض خاطئ) | `mapNotNull`: تُتجاوز المداخل غير المقروءة ويبقى الباقي؛ والأسماء غير النصية لا تُعدّ موارد | `AddonManifestExtrasTest` (مدخل غير مقروء لا يُفشل المانيفست) | مُصلَح ومُترجَم؛ لم يُشغَّل |

## الجولة الثانية: الأخطاء التي كانت موثَّقة فقط

| الرقم | الموقع | الوصف | الخطورة | الإصلاح | الدليل | الحالة |
|---|---|---|---|---|---|---|
| 4 | `streams/StreamListEngine.kt` (مسار المزوّد المُريح)، `streams/StreamFetchSupport.kt`، `streams/StreamModels.kt`، `streams/StreamsRepository.kt` | مزوّد مُريح كان يُنشر بإجابة فارغة و`error = null`، فيُعدّه `emptyAnswerSources()` مصدرًا «أجاب بلا شيء» مع أنه لم يُسأل، ويظهر في `EmptyStateBlock` بهذا الاسم | منخفضة | `StreamLoadCompletion.PluginScraper.rested`، و`AddonStreamGroup.unaskedProviders` / `answeredProviders` يُكتبان في `StreamsRepository`، و`emptyAnswerSources()` تُسقط مجموعة كل مزوّديها لم يُسألوا | اختباران في `StreamEmptyAnswersTest` (مزوّد لم يُسأل وحده لا يُذكر، ومزوّد سُئل بجانب محجوب يبقى) | مُصلَح ومُترجَم؛ لم يُشغَّل |
| 5 | `streams/StreamParser.kt` | `infoHash` كان يُقبل كما هو بلا تحقّق، فرابط p2p بهاش تالف يظهر صفًّا قابلًا للتشغيل ثم يفشل في المشغّل | منخفضة | يُتحقَّق بـ`isValidInfoHash` (٤٠ ست عشري أو ٣٢ base32، صار `internal` في `StreamModels.kt`) قبل القبول؛ الصف الذي لا يبقى له هدف آخر يسقط | `StreamParserTest` (هاش تالف وحده يسقط، وهاش صحيح يبقى، وصفٌّ بهاش تالف ورابط يبقى بالرابط) | مُصلَح ومُترجَم؛ لم يُشغَّل |
| 6 | `addons/AddonHttpClient.kt` | توثيق `fetchAddonResponseText` (عن `gate` و`maxAttempts`) كان يقف فوق `MAX_VALIDATED_ADDON_REDIRECTS`، فلا يصف ما يليه | توثيق فقط | رجع التوثيق إلى دالّته، ولكل ثابت سطرُه | قراءة الملف بعد التعديل | مُصلَح ومُترجَم |

## الجولة الثالثة: المصادر الاحتياطية، وكود بحث بلا قارئ

| الرقم | الموقع | الوصف | الخطورة | الإصلاح | الدليل | الحالة |
|---|---|---|---|---|---|---|
| 7 | `streams/StreamListEngine.kt` | المصادر الاحتياطية من خطة `Raif-Source-Layer-Notes.md` لم تكن منفّذة: كل مصدر يُسأل في كل عنوان، والمصدر البطيء هو سقف الورقة | ميزة | المصدر الذي قِيس زمنه ≥ `BACKUP_SOURCE_SLOW_MS` (٨ ثوانٍ) صار احتياطيًا: تُطلق المصادر الأساسية أولًا، وتُجمع روابطها كلما أجابت، ولا يُسأل الاحتياطي إلا إذا نقص المجموع عن `BACKUP_SOURCE_MINIMUM_LINKS` (٦). والاحتياطي الذي لم يُسأل يُنشر بـ`unaskedProviders = 1` فلا تدور الورقة ولا تدّعي إجابة | `StreamBackupSourcesTest` (أربعة اختبارات) ومساري `emptyAnswerSources` | مُنفَّذ ومُترجَم؛ لم يُشغَّل |
| 8 | `player/PlaybackStallResume.kt` | ملف كامل (`PlaybackReopenSession`، `PlaybackSourceFailure`، `stalledReopenPositionMs`، `useVodCacheForSource`) واختباره موجودان، و**لا مستدعي لهما في التطبيق**: بحثُ `PlaybackReopenSession`/`PlaybackSourceFailure` لا يجدهما إلا في الملف واختباره | متوسطة (كود ميت، وسلوك لا يعمل) | **أُزيل الملف واختباره** بعد التأكد أن الاستئناف بعد التوقف يعمل أصلًا بـ`PlayerScreenRuntime.activeInitialPositionMs` و`currentInitialPositionRequestKey` و`PlayerSurface`'s `initialPositionMs`؛ والكود الميت كان يجعل السلوك يبدو منفَّذًا وهو ليس كذلك | `compileKotlinIosSimulatorArm64` نجح بعد الحذف (لا مرجع باقٍ) | أُزيل الكود الميت |
| 9 | `streams/StreamReleaseFailureMemory.kt` (جديد)، `streams/StreamModels.kt`، `player/PlayerScreenRuntimeEffects.kt`، `player/PlayerScreenRuntimeUi.kt` | البند 2 من الخطة لم يكن منفَّذًا: الإصدار الذي فشل يُعرض أولًا في الفتح التالي | ميزة | ذاكرة يوم واحد لكل إصدار ولكل ملف: تُسجَّل في `rememberFailedRelease()` بعد أن يرفض التجديد والتحويل معًا (لا عند كل خطأ فتح)، و`visibleGroups` تُنزل الإصدار الفاشل أسفل نسخ المجموعة نفسها بلا إخفاء | `StreamReleaseFailureMemoryTest` (نافذة اليوم، طابع مستقبلي، الترتيب، ومجموعة سليمة) | مُنفَّذ ومُترجَم؛ لم يُشغَّل |

## الجولة الخامسة: كشفٌ في طبقة التمهيد المسبق

| الرقم | الموقع | الوصف | الخطورة | الإصلاح | الدليل | الحالة |
|---|---|---|---|---|---|---|
| 10 | `streams/StreamPrefetcher.kt` + `streams/StreamResponseCache.kt` | التمهيد المسبق كان يعدّ الإجابة «مُخزَّنة» متى نجح الطلب، و`save` تُسقط الحمولة الكبيرة صامتة؛ فالعنوان الذي أجابت مصادره بحمولات فوق سقف الكاش كان يُسجَّل «لا شيء هنا» ليوم كامل فيبقى بلا كاش في الزيارات التالية | متوسطة (كاش مفقود يومًا) | `save` تُرجع `Boolean`، و`payloadFitsTitleBudget` تحمل قواعد السقوف، والتمهيد يفصل `answered` عن `stored` ويسجّل «لا شيء هنا» فقط عندما لا يجيب أحد | `StreamPayloadBudgetTest` (ستة اختبارات) | مُصلَح ومُترجَم؛ لم يُشغَّل |

## ما زال مفتوحًا

**لا شيء.** كل ما كُشف في هذه الجولات الأربع أُصلح أو أُزيل: القناة، الشعار الجذري، قراءة المانيفست المتسامحة،
الصدق في المزوّد المُريح، الهاش التالف، توثيق `AddonHttpClient`، المصادر الاحتياطية، ذاكرة الإصدار الفاشل،
والكود الميت.

الذي لا أستطيع تقديمه وحده: **تشغيل** الاختبارات ومسار الفشل الحقيقي على جهاز. `simctl` على جهاز البناء يعيد
`Operation not permitted`، فالاختبارات تُشغَّل في CI (`.github/workflows/ios-shared-tests.yml`) بعد الالتزام والدفع،
وسلوك التشغيل (تسجيل الفشل، تنزيل الإصدار، سؤال الاحتياطي) يُرى على iPhone لا هنا. الأوامر المذكورة أدناه ترجمت
الكود فقط، ولم أشغّل التطبيق.

## ما تحقّق فعلًا

```sh
NUVIO_IOS_DISTRIBUTION=full ./gradlew :composeApp:compileKotlinIosSimulatorArm64      # BUILD SUCCESSFUL
NUVIO_IOS_DISTRIBUTION=full ./gradlew :composeApp:compileTestKotlinIosSimulatorArm64  # BUILD SUCCESSFUL
```

- `:composeApp:iosSimulatorArm64Test` يفشل في `bootIosTestSimulator`: `simctl … Operation not permitted`، وتشغيل `test.kexe` مباشرةً يفشل في `dyld_sim`. فالاختبارات تُشغَّل في CI (`.github/workflows/ios-shared-tests.yml`).
- «الدليل» هنا ترجمةٌ واختبارٌ موجود، لا اختبارٌ أخضر رأيناه.
- الجولة الثانية أعلاه أُعيد فيها الأمران بعد تعديلها: **BUILD SUCCESSFUL** لكل من `compileKotlinIosSimulatorArm64` و`compileTestKotlinIosSimulatorArm64`.
- الجولة الثالثة أُعيد الأمران بعدها كذلك: **BUILD SUCCESSFUL in 2m 3s**. والاختباران الجديدان (`StreamBackupSourcesTest`، ومساري `StreamEmptyAnswersTest`) يُترجمان ولا يُشغَّلان هنا.
