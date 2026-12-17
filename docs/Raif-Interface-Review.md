# Řaif — مراجعة الواجهة بالمهارات المضافة

مراجعة لواجهة التطبيق بقواعد `web-ui-to-native` (القوانين العشر + تدقيق الحركة + بوابة
الإنهاء) و`ios-accessibility` و`best-in-class-ios-skill`. النطاق: `composeApp/src/commonMain`
— واجهة Compose المشتركة. لم يُراجَع: طبقة البيانات (المصادر، الشبكة، المزامنة)، ولا `MPVKit`،
ولا هيكل Swift سوى ما ذُكر صراحة.

الطريقة: بحث أنماط على كل ملفات Kotlin في `composeApp/src` (1,310 ملفًا بما فيها الاختبارات
ومجموعات المصادر)، + قراءة الملفات المركزية، مع تعليمة `compileKotlinIosSimulatorArm64`
و`compileTestKotlinIosSimulatorArm64` كدليل بناء.

## ما أُصلح

| العيب | كان | صار | الملف |
| --- | --- | --- | --- |
| لم يكن هناك Reduce Motion في التطبيق أصلًا (لا ذكر لـ`UIAccessibility` في أي ملف Kotlin) | — | `platformReduceMotionEnabled()` عبر `expect/actual`، ويوفّرها الثيم في `LocalReduceMotion` | `core/ui/MotionPreferences.kt`، `MotionPreferences.ios.kt`، `Theme.kt` |
| حجم نص النظام مُهمَل تمامًا | `fontScale = 1f` مثبَّتًا | يتبع النظام بحدّ أقصى 1.4× | `Theme.kt` |
| مسح الـskeleton لا نهائي تحت Reduce Motion | `if (isActive)` | `if (isActive && !reduceMotion)` | `Shimmer.kt` |
| مسح تدرّج شارة العضوية لا نهائي | `if (LocalScreenActive.current)` | ويقرأ `LocalReduceMotion` أيضًا | `MemberBrandWordmark.kt` |
| اسم مشروع آخر في كودنا وتعليقاتنا ومهاراتنا | «يستعير تأثيرات تطبيق آخر» في `CinematicEffects.kt:44`، وسطر في `AGENTS.md`، ومهارتان | أُزيل الاسم: التطبيق مستقل، والوصف يقول ما يفعله لا من أين جاء | `CinematicEffects.kt`, `AGENTS.md`, المهارتان |
| عدد المهارات في الفهرس قديم | 108 | 114 (العدد الحقيقي) | `AGENTS.md`, `.claude/skills/README.md` |

**تحقّق**: `BUILD SUCCESSFUL` لـ`:composeApp:compileKotlinIosSimulatorArm64` و
`:composeApp:compileTestKotlinIosSimulatorArm64` بعد كل تغيير. السلوك وقت التشغيل (أن يثبت
الـshimmer فعلًا على جهاز) لم يُرَ — يحتاج تشغيلًا بمحاكي.

## ما بقي، مرتّبًا بالأثر

### 1. القانون 2: مدد الحركة — الجدول جاهز، والترحيل جارٍ (140 موضعًا في 41 ملفًا)

`NuvioTokens.Motion` صار يحمل الأدوار: `instantMillis`، `fastMillis`، `normalMillis`،
`sheetEnterMillis`/`sheetExitMillis`، `slowMillis`، `cinematicMillis`، والأدوار الزخرفية
`caretMillis`، `rippleMillis`، `driftMillis`، `breathMillis`، `ambientMillis` — ويعرضها الثيم
عبر `NuvioMotionTokens`. المواضع الستة التي أُصلحت في جلسة واحدة تقرأ منه الآن، وبعض الشاشات
(`NavigationBar`، `PosterZoomActionOverlay`، `TabletDetailHero`) انتقلت إليه في الجلسة نفسها.

الباقي: 140 موضعًا في 41 ملفًا ما زالت تكتب الرقم بدل الدور. أكثرها: `ProfileSwitcherTab` (12)،
`ProfileSelectionScreen` (11)، `PartyScreen` (9)، `AppGate` (8)، `ParentalGuideOverlay` (6)،
`PartyDetails` (5)، `DetailHero` (5)، `AppUpdaterBanner` (5)، `NextEpisodeCard` (5)،
`PlayerSidePanel` (4)، `StreamCard` (4)، `ProviderFilterRow` (4).

ترحيلها ليس بحثًا واستبدالًا: كل مدة تُغيّر إيقاع شاشة، وبعض الألوان لون علامة يجب أن يبقى.
لذلك تُنقل ملفًا ملفًا ببناء بعد كل خطوة — وقد بدأه في هذه الجلسة أكثر من مسار عمل على الملف نفسه.

### 2. القانون 3: حلقة زخرفية بلا نسخة ثابتة — **أُصلحت**

كانت ستة ملفات تدور رغم Reduce Motion؛ الآن كلها تقرأ `LocalReduceMotion` و`LocalScreenActive`:

| الموضع | كان | صار |
| --- | --- | --- |
| `PartyDetails:441` نبضة النقطة الحاضرة | `rememberInfiniteTransition()` دائمًا | تثبت على قوة كاملة (`alpha = 1f`) |
| `PartyCode:180` وميض المؤشر | وميض 520 ms دائم | المؤشر يبقى ظاهرًا بلا وميض |
| `PartyUi:165` حلقة الحضور «مشغول» | حلقة تتوسّع وتتلاشى | لا تُرسم تحت Reduce Motion؛ النقطة تحتفظ بلونها |
| `LibraryDownloadsButton:62` تدفّق أيقونة التحميل | مسح 1600 ms دائم | يثبت عند إطار البداية |
| `OpeningOverlay:75` تنفّس «جارٍ التجهيز» | تكبير 1→1.04 دائم | يثبت على 1.0 والسطر يبقى — المعلومة لا الحركة |
| `MemberBrandWordmark` | (أُصلح سابقًا) | تدرّج ساكن |

`BUILD SUCCESSFUL` بعد التغيير. الوظيفي بقي: مؤشّر `LoadingIndicator` الدوّار لم يُوقَف، كما يفعل
مؤشّر النظام.

الفصل المطلوب: المؤشّر الوظيفي («جارٍ التحميل») يبقى؛ النبضة والتوهّج والدوران الزخرفي يثبت.
`OpeningOverlay` يخصّ لاعبًا يعمل — يُراجَع قبل تغييره، لا يُوقَف تلقائيًا.

### 3. القانون 8: ألوان ليست من الرمز (نحو 60 موضعًا في ملفات العرض)

234 لونًا حرفيًا `Color(0xFF…)`: 130 منها تعريفات مشروعة (`ThemeColors` 113، `Tokens` 11،
`Gradients` 6). الباقي في ملفات عرض: `AuthScreen` 17، `SubtitleAudioModels` 12،
`DetailMetaInfo` 9، `MemberBrandWordmark` 7، `TrackingProviderCards` 7، `AppIconPicker` 6،
`PosterCustomizationSettingsPage` 3، `SupporterMembershipCard` 3، وغيرها.

هذا هو أسرع ما يوحّد التطبيق: لون واحد خارج الرمز يعني أن الثيم لن يغيّر تلك الشاشة.

### 4. القانونان 5 و6: لم يُقابَلا شاشةً شاشةً

- الحالات: `HomeStateCards.kt` و`NetworkOfflineCard.kt` موجودان، لكن لم أَسِر حالة كل شاشة
  (تحميل/فارغ/خطأ/بلا شبكة/جزئي). لم أدّعِ أنها موجودة.
- الأسماء: 168 `contentDescription` في 60 ملفًا — تغطية جيدة، لكن لم أُحصِ الأزرار الأيقونية
  التي بلا اسم، ولا ترتيب VoiceOver، ولا مقاس 44 نقطة.

كلاهما يحتاج تشغيلًا على المحاكي مع VoiceOver وDynamic Type؛ لا يُثبت بالبحث.

### 5. الكهرباء والخلفية

`App.kt` يؤجّل فحص الإضافات ثانيتين عن أول إطار، و`LocalScreenActive` يوقف التكلفة خارج
الشاشة — سليم. لم يُقس.

## الخلاصة

التطبيق صار يحترم إعدادَي النظام اللذين كان يتجاهلهما تمامًا (Reduce Motion وحجم النص)، ولم تبقَ
حلقة زخرفية تدور تحت Reduce Motion. الفجوة الأكبر الآن **ليست في الشاشات بل في الأرقام**: 145 مدة
و~60 لونًا مكتوبة داخل العروض بدل الرمز. ترحيلها ليس إصلاحًا ميكانيكيًا: كل مدة تُغيّر إيقاع شاشة،
وكل لون قد يكون لون علامة (Trakt، IMDb، أزرار الدخول) لا يجوز توحيده — لذلك تُرحَّل شاشةً شاشة مع
رؤية النتيجة، لا بحثًا واستبدالًا.
