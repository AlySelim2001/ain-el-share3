# V2.3-rc1 (d251bec) — تدقيق شامل وخارطة طريق 2027
**الجهة:** لجنة مراجعة هندسية/أمنية/منتجية (Principal QA, Security & Urban-Tech Reviewer)
**التاريخ:** 2026-12-26 · **النطاق:** `/root/ain-el-share3` @ `d251bec` · **المنهج:** اختبارات فعلية منفّذة (أمر/ناتج) + فحص ثابت بالأدلة. لا مدح — حقائق فقط.
**قاعدة الذاكرة:** كل أوامر Node بـ `NODE_OPTIONS="--max-old-space-size=1024"`.

---

## 1) نتائج الاختبارات الفعلية (منفّذة في هذه الجلسة)

| # | الاختبار | الأمر | النتيجة | دليل/ناتج مختصر |
|---|---|---|---|---|
| 1 | أنواع PWA | `tsc --noEmit` (apps/pwa) | **PASS** | صفر أخطاء |
| 2 | أنواع Dashboard | `tsc --noEmit` (apps/dashboard) | **PASS** | صفر أخطاء |
| 3 | بناء PWA | `npm run build` | **PASS (مع تحذير)** | بناء ناجح؛ حزمة JS `1,186.78 kB` (>500KB)؛ precache `1251.94 KiB` |
| 4 | بناء Dashboard | `npm run build` | **PASS (مع تحذير)** | بناء ناجح؛ حزمة JS `1,176.85 kB` (>500KB) |
| 5 | وحدات geo.ts (Vitest 2.1.9) | `vitest run` | **PASS 7/7** | نقاط `labelAt` للقطاعات الأربعة داخل النطاق ✅ · المعادي/البساتين/أثر النبي مرفوضة برسائل الجوار الصحيحة ✅ · شريط تماس ±25م (شمال/غرب/شرق/جنوب) داخل=صحيح وخارج=خطأ ✅ · `clampToDarElSalam` يعيد كل نقطة خارجية إلى داخل المضلع ✅ |
| 6 | وحدات phash.ts/exif.ts (Vitest) | `vitest run` | **PASS 3/3** | صورة صالحة → `stripped=true` + هاش 64-bit ثابت ✅ · مكرر/شبه مكرر → hamming 0 / مختلف → >6 ✅ · ملف غير صالح/صورة مكسورة → rejection دون حفظ ✅ |
| 7 | إخفاء k<3 في خط الخرائط | `python3 pipelines/map_builder/build_daily_pmtiles.py --dry-run` | **PASS** | `input_reports=39 · aggregated_features=5 · suppressed_groups=1 · k_anonymity_min=3` — المجموعة الصغيرة أُخفيت فعلًا |
| 8 | تراخيص PWA (إنتاج) | `license-checker-rseidelsohn@4 --production --summary` | **PASS** | MIT 19 · ISC 8 · BSD-3 3 · BSD-2 2 · (MIT OR Apache-2.0) 1 · UNLICENSED 1 (الحزمة الخاصة نفسها). **صفر GPL/AGPL** |
| 9 | تراخيص Dashboard (إنتاج) | نفس الأداة | **PASS** | مطابق لـ PWA. **صفر GPL/AGPL** |
| 10 | تراخيص الشجرة الكاملة PWA (dev) | نفس الأداة `--summary` | **PASS** | MIT 348 · ISC 22 · BlueOak 9 · BSD 14 · Apache-2.0 7 · CC-BY-4.0 1 · (MIT OR CC0) 1 · UNLICENSED 1. **صفر GPL/AGPL** |
| 11 | تراخيص apps/mobile | فحص `pubspec.yaml` يدويًا | **PASS** | كل التبعيات الحالية MIT/BSD/Apache-2.0 حسب التعليقات المثبتة (sqflite BSD-2، image MIT...). `sqlcipher_flutter_libs` أُزيل (Wave 3: غير مستخدم/سبب خطأ تسجيل plugin على Android). تنبيه: التحقق الحقيقي يتطلب `flutter pub deps` (غير متاح هنا — لا Flutter SDK) |
| 12 | أسرار / SERVICE_ROLE_KEY | `grep -RIn` شامل | **PASS** | لا قيم سرية؛ `SERVICE_ROLE_KEY` يظهر فقط كأسماء متغيرات CI (`daily-pmtiles.yml:35`) وتحذيرات `.env.example` — لا وجود له في أي كود frontend أو `dist` |
| 13 | XSS | `grep dangerouslySetInnerHTML\|innerHTML\|eval(` | **PASS** | لا نتائج في `apps/*/src` |
| 14 | TODO/FIXME/MOCK/DEMO | `grep` مصادر `apps/*/src`+`apps/mobile/lib`+`pipelines`+`backend` | **PASS** | فقط سطرا `placeholder=` كسمات إدخال UI + تعليق توثيقي في `dashboard/src/data.ts:18`. لا بيانات تجريبية افتراضية متبقية |
| 15 | صحة YAML | `yaml.safe_load` لكل الملفات | **PASS 5/5** | `build-mobile-apk.yml` · `ci-accessibility.yml` · `ci-license-check.yml` · `daily-pmtiles.yml` · `backend/geo_config/dar_el_salam.yaml` |
| 16 | رابط PWA الحي | `curl -sI https://ain-el-share3-pwa.pages.dev` | **PASS** | `HTTP/2 200` + `content-security-policy` كاملة + `x-content-type-options: nosniff` + `x-frame-options: DENY` + `permissions-policy: geolocation=(self), camera=(self), microphone=(self)` |
| 17 | رابط Dashboard الحي | `curl -sI https://ain-el-share3-dashboard.pages.dev` | **PASS** | `HTTP/2 200` + CSP كاملة + `nosniff` + `X-Frame-Options: DENY` + `permissions-policy: geolocation=(), camera=(), microphone=()` (قراءة فقط — صحيح) |
| 18 | ثغرات الإنتاج | `npm audit --omit=dev` (التطبيقان) | **PASS** | `found 0 vulnerabilities` في كليهما |
| 19 | Biome 1.9.4 (فحص فحص فقط، npx) | `biome check src` | **FAIL (ديون lint)** | `86 errors` في 15 ملفًا: `useButtonType` 32 · `noExplicitAny` 23 · `useTemplate` 3 · `noForEach` 1 · الباقي قواعد تنسيق/تعقيد |
| 20 | binaries ثقيلة في Git | `git ls-files \| grep -Ei '\.(pmtiles\|mbtiles\|tflite\|onnx\|gguf\|apk\|aab)$'` | **PASS** | لا شيء. أكبر ملف متعقب: `outputs/07_mobile_ui_design.png` (282KB) |

**الأدوات المستخدمة:** `vitest@2.1.9` (devDependency في `apps/pwa` — مسموح)، `@biomejs/biome` و`license-checker-rseidelsohn` عبر `npx` (بلا تثبيت دائم). لم تُعدَّل أي ملفات منطق منتج.

---

## 2) الملخص التنفيذي الصارم

### جاهز للنشر الشعبي الآن (PRODUCTION READY — بملاحظات)
- **PWA (الإبلاغ أوفلاين):** بناء نظيف، CSP/ترويسات أمنية صحيحة على الإنتاج، EXIF-strip + pHash محلي مختبران بوحدات، geofence دار السلام مختبر (داخل/خارج/تماس ±25م/clamp)، RLS + anon key فقط، صفر ثغرات إنتاج.
- **Dashboard (قراءة مجمّعة):** صادر بلا أي بيانات وهمية، حالات صريحة (حي/فارغ k<3/تعذر/تجريبي)، CSV BOM، PNG، ترويسات أمان صحيحة.
- **خط تحضير الخرائط:** k-anonymity ≥ 3 مفروض ومُختبر (إخفاء مجموعة فعلًا).
- **البنية التحتية الحية:** النطاقان يعملان بـ HTTP 200 وترويسات كاملة.

### غير جاهز (NOT READY)
- **مسار الأزمات من البداية للنهاية ميت:** لا يوجد أي `INSERT INTO crisis_events` في كل الـ SQL — بطاقة الأزمة الحية ستعرض «لا توجد أزمات» للأبد حتى لو تجاوزت الترشيحات العتبة.
- **تطبيق الموبايل غير قابل للبناء عبر CI بصيغته الحالية:** `apps/mobile/test/` فارغ (يفشل `flutter test` — "No test files") و`flutter create` الترقية التلقائية ستولّد `widget_test.dart` يستدعي `MyApp()` بينما التطبيق يعرف `AinElShare3App()` → فشل تصريف. لا مجلد `android/` في المستودع (يولَّد داخل CI دون اختبار مسبق).
- **PMTiles الفعلي غير موجود:** CI يكتب GeoJSON + سطر أوامر Tippecanoe نصيًا فقط — لا تثبيت/تشغيل Tippecanoe ولا ملف `.pmtiles` يُنتج أو يُستهلك في أي واجهة.
- **فض تعارض المزامنة غائب:** إعادة إرسال بلاغ نُشر خادميًا وفشل تأكيد الاستجابة → 409/unique violation → البلاغ يبقى `failed` للأبد (لا upsert/merge/backoff).
- **Edge AI الموعود غائب:** لا MediaPipe تمويه وجوه، لا whisper.cpp، لا TFLite — فقط شارة «قريبًا» (`apps/pwa/src/App.tsx:300-301`). الصور تخرج بالوجوه دون تمويه.
- **حوكمة/تحفيز/وصول:** لا Passkeys/WebAuthn، لا شارات/نقاط/منع إساءة تطبيقي، وبوابة WCAG في CI مجرد `echo` placeholder (`ci-accessibility.yml`).

**الحكم:** النشر الشعبي **مشروط** — يُطلق PWA+Dashboard بحالتهما، بشرط قبول أن ميزات الأزمات/الخرائط اليومية تعرض «لا بيانات» صراحة (وهذا صادق ولا يضلل)، مع إغلاق P0 أدناه خلال أسبوع.

---

## 3) المفقودات والمتطلبات غير المنفذة (مصنّفة P0/P1/P2)

| # | الفجوة | الشدة | المسار + الدليل | الواقع الحالي |
|---|---|---|---|---|
| 1 | **تعزيز الأزمات (crisis_events) غير موجود** — لا مسار يرقّي `v_crisis_candidates` إلى `crisis_events` | **P0** | `backend/supabase/migrations/0002_h3_audit_crisis_sla.sql:344` (جدول) `:427-433` (candidates) `:435-447` (v_public_crisis_cards يقرأ FROM crisis_events)؛ `grep "INSERT INTO crisis_events"` = **لا نتائج في كل backend/** | الداشبورد يقرأ عرضًا لن يصل إليه صف أبدًا. الميزة «حية» شكلًا، ميتة وظيفيًا |
| 2 | **`apps/mobile` لا يمر بـ CI** — اختبارات فارغة + توليد scaffolding غير متوافق | **P0** | `ls apps/mobile/test` = فارغ (0 ملفات)؛ `ls apps/mobile/lib/screens` = فارغ؛ `.github/workflows/build-mobile-apk.yml` خطوات analyze→test→build؛ `main.dart:16` يعرف `AinElShare3App` بينما قالب `flutter create` يولّد اختبار `MyApp()` | `flutter test` سيفشل (لا ملفات)، وبعد `flutter create` سيفشل الاختبار المولّد بالتصريف. لا `android/` ولا `pubspec.lock` في المستودع. لا Flutter SDK محليًا للتحقق |
| 3 | **تضارب المزامنة Offline→Online** | **P1** | `apps/pwa/src/outbox.ts:125-162`: POST فقط بترويسة `Prefer: return=minimal`، لا `resolution=merge-duplicates`، لا backoff، لا معالجة 409/23505؛ `updateStatus('failed')` نهائية | بلاغ نُشر وفُقدت الاستجابة يعلق `failed` للأبد ولا يُعاد إرساله بنجاح — فقدان بيانات صامت على أجهزة حقيقية |
| 4 | **احتجاز الصور في IndexedDB بلا تنظيف** (خصوصية + تخزين) | **P1** | `outbox.ts` لا يحتوي أي دالة حذف/تقليم؛ `listReports()` يُبقي كل شيء بلا أجل | صور البلاغات (Data URLs) تبقى على الجهاز إلى الأبد بعد المزامنة — عبء خصوصية لمستخدم وعده النظام بحذف البيانات الحساسة |
| 5 | **PMTiles اليومي غير منفذ في CI** | **P1** | `build_daily_pmtiles.py:314-318` يكتب `tippecanoe_command.txt` **كنص فقط**؛ `.github/workflows/daily-pmtiles.yml:90-105` لا يثبّت ولا يشغّل Tippecanoe؛ لا `pmtiles` CLI؛ PWA يستهلك GeoJSON/manifest (`maps.ts:1-10`, `DarElSalamMap.tsx:262-287`) | لا يوجد ملف `.pmtiles` في أي مكان بالكونفورم. «التحديث اليومي» = رفع GeoJSON يوميًا فقط |
| 6 | **حدود رسمية من الحي غائبة** | **P1** | `apps/pwa/src/geo.ts:1-2` («تقريبي... ليس حدًا قانونيًا»)؛ `docs/OFFICIAL_BOUNDARY_HANDOFF.md` موجود لكن دون استلام رسمي؛ `outbox.ts:118` يسمح `needs_boundary_review` بدل المنع | حراسة جغرافية قوية تقنيًا (مختبرة ±25م) لكن مرجعها مضلع مرسوم يدويًا. الوثيقة جاهزة للتسليم — الحي لم يوقّع بعد |
| 7 | **Edge AI غير منفذ** (MediaPipe/whisper/TFLite) | **P1** | `grep -i mediapipe\|whisper\|tflite` في `apps/` = فقط `App.tsx:300-301` شارتا «قريبًا»؛ لا WASM/نماذج | المتطلب الأصلي «تمويه الوجوه قبل الرفع + إدخال صوتي أوفلاين محلي» غير منفذ. الموجود: Web Speech API (سحابي بالمتصفح) + EXIF strip + pHash dedup |
| 8 | **Passkeys/WebAuthn + منع الإساءة + الشارات غير منفذة** | **P1** | `grep -i webauthn\|passkey\|badge\|gamif` = لا كود تشغيلي (CSS badges للحالة فقط)؛ لا جدول نقاط/شارات في migrations | التحفيز المجتمعي وحوكمة المشرفين غير موجودة إطلاقًا في الواجهتين |
| 9 | **بوابة WCAG 2.2 في CI وهمية + لا اختبار بشري موثق** | **P1** | `.github/workflows/ci-accessibility.yml:19-23` = `echo "Placeholder WCAG 2.2 gate"` | لا axe/Playwright/Lighthouse مضبوط؛ لا سجل اختبار TalkBack/VoiceOver أو جلسة مستخدمين (كبار سن/أميين) — مطلوب أساسًا لهذا الجمهور |
| 10 | **حجم حزم JS >1.18MB لكل تطبيق** | **P2** | مخرجات البناء: `index-D56zprrD.js 1,186.78 kB` / `index-CkhFAji1.js 1,176.85 kB` + تحذير Vite | 3G/أجهزة ضعيفة في دار السلام ستتأثر؛ code-splitting لـ MapLibre مطلوب |
| 11 | **ديون lint: 86 خطأ Biome** | **P2** | تشغيل `biome check src` (npx) | لا بوابة lint في CI للتطبيقين؛ `useButtonType` 32 و`noExplicitAny` 23 تمس جودة الوصول أحيانًا |
| 12 | **`style-src 'unsafe-inline'` + `wasm-unsafe-eval` في CSP الـ PWA** | **P2** | ترويسات الإنتاج الحية (curl) | مقبولة مؤقتًا (Vite inline styles + MapLibre WASM) لكن تُوثَّق كدين أمني مع خطة nonce/hash |
| 13 | **تحقق تراخيص Flutter معلّق** | **P2** | `apps/mobile/pubspec.yaml` (تعليقات يدوية) | يتطلب `flutter pub deps` داخل CI لإثبات انتقائي؛ التعليقات وحدها ليست إثباتًا |

**ما تحقق فعلًا مقابل المتطلبات الأصلية (للأمانة):** جيوفنس صارم مختبر (اختبار #5)، خصوصية الصورة قبل الحفظ مختبرة (#6)، k-anonymity في خط الخرائط مختبر (#7)، صفر GPL/AGPL (#8-#10)، صفر أسرار (#12)، ترويسات أمنية حية (#16-#17)، RLS + hash-chained audit + verify_audit_chain (0001/0002 SQL موجودة ومصادقة بالفحص).

---

## 4) مصفوفة أدوات مفتوحة المصدر مجانية (معايير 2027)

| الأداة | الترخيص | مكان التشغيل | أثر حجم التطبيق | الأولوية | ملاحظة تدقيق |
|---|---|---|---|---|---|
| Vitest 2.x | MIT | محلي + CI | 0 (dev) | **P0 — مُثبتة ✅** | مضبوطة ومارة 7/7 |
| @biomejs/biome | MIT/Apache-2.0 | محلي + CI | 0 (dev) | **P1 — مُشغّلة عبر npx ✅** | تُضبط كبوابة CI بعد إغلاق الـ 86 خطأ |
| license-checker-rseidelsohn | MIT | CI | 0 (dev) | **P1 — مُشغّلة عبر npx ✅** | تُدمج في `ci-license-check.yml` بدل الفحص اليدوي |
| gitleaks | MIT | CI (pre-commit + workflow) | 0 | **P1** | فحص أسرار آلي — أقوى من grep اليدوي |
| actionlint | MIT | CI | 0 | **P2** | تحقق قواعد workflows لكل PR |
| Tippecanoe (Felt) | BSD-2-Clause | CI (حاوية رسمية) | 0 (ناتج رفع للتخزين) | **P1** | لإنتاج `.pmtiles` فعلًا — يحل الفجوة #5 |
| pmtiles CLI | BSD-3-Clause | CI + PWA | صغير في الواجهة (~10KB) | **P2** | تحويل/فحص + بروتوكول قراءة في الخريطة |
| @axe-core/playwright + Playwright | Apache-2.0/MPL-2.0 (chromium) | CI | 0 (dev) | **P1** | يستبدل الـ echo الوهمي في `ci-accessibility.yml` |
| Lighthouse CI | Apache-2.0 | CI | 0 (dev) | **P2** | CWV للجوال ضعيف الشبكة |
| @simplewebauthn/server+client | MIT | Dashboard(ops) + PWA | ~30KB | **P2** | Passkeys مجانية أصلًا (WebAuthn native) |
| GlitchTip (self-host) | راجع الترخيص عند التثبيت | خادم منفصل | 0 (SDK صغير) | **P2** | بديل Sentry المجاني للرصد — لا يُدمج كودًا في apps/ |
| whisper.cpp (WASM) | MIT | PWA (اختياري) | +1-2MB (نموذج مكمّم) | **P3 — مؤجل** | يُفعّل خلف Feature-flag وصورة ثانية، وإلا يضاعف الحزمة |
| MediaPipe Tasks Vision (face landmarker) | Apache-2.0 | PWA (اختياري) | +2-6MB WASM | **P3 — مؤجل** | تمويه الوجوه — يُحمَّل ديناميكيًا عند التقاط صورة فقط |
| Flutter + subosito/flutter-action | BSD-3-Clause/MIT | CI | 0 (dev) | **مضبوطة، معطلة بحاجة P0#2** | تتطلب إصلاح الاختبارات أولًا |

**قاعدة صارمة مستمرة:** كل ما سبق مجاني بالكامل 2027، ولا شيء GPL/AGPL داخل `apps/`، ولا ثغرات إنتاج (`npm audit --omit=dev` = 0).

---

## 5) خطة إغلاق من 3 سبرنتات (أقل تعديلات — أعلى أثر)

### Sprint A — «إبطال الوعود الميتة» (P0، ~3 أيام)
1. **تشغيل مسار الأزمات:** إضافة `promote_crisis_candidates()` (SQL: INSERT INTO crisis_events FROM v_crisis_candidates مع عتبات الداشبورد نفسها) + جدولة `pg_cron` يومية + اختبار SQL واحد. *(يغلق الفجوة #1 بأقل من 60 سطر SQL)*
2. **إنقاذ CI الموبايل:** ملف `apps/mobile/test/config_test.dart` واحد يختبر `dar_el_salam.dart` (حدود/أرقام طوارئ) بدل اختبار ويجت مولّد، وإزالة خطوة توليد scaffolding من `build-mobile-apk.yml` بعد إضافة `android/` مرة واحدة عبر PR من نفس الـ workflow ثم commit الناتج. *(يغلق #2)*
3. **فض التعارض + الخصوصية:** في `outbox.ts`: ترويسة `Prefer: resolution=merge-duplicates` على POST، معالجة 409 كنجاح (`markSynced`)، backoff تصاعدي بسيط، ودالة `pruneSynced(olderThanDays=30)` تُستدعى بعد المزامنة. *(يغلق #3 و#4 بأقل من 40 سطر)*
4. إضافة `gitleaks` workflow (نسخ-لصق، 15 سطر).

**مخرَج القبول:** DRY-RUN يظهر أزمة مرفّعة من candidates إلى cards في بيئة اختبار · workflow الموبايل أخضر حتى خطوة build · اختبار وحدة لفض التعارض (409→synced) مار.

### Sprint B — «خرائط حقيقية ووصول مثبت» (P1، ~أسبوع)
1. **Tippecanoe في `daily-pmtiles.yml`:** خطوة حاوية `ghcr.io/feel-inc/tippecanoe` تنتج `dar_el_salam_latest.pmtiles` فعليًا وترفعه لـ Supabase Storage + إضافة طبقة `pmtiles://` في `DarElSalamMap.tsx` (بروتوكول pmtiles مع MapLibre). *(يغلق #5)*
2. **بوابة وصول حقيقية:** استبدال الـ echo في `ci-accessibility.yml` بـ Playwright+axe على صفحات PWA/Dashboard (5 قواعد أساسية: contrast, aria-labels, touch target, RTL, heading order) + إصلاح الانتهاكات الحتمية. *(يغلق #9 آليًا — يبقى الاختبار البشري)*
3. **بوابة lint/تراخيص:** `biome check --error-on-warnings` + `license-checker-rseidelsohn --failOn GPL;AGPL` كخطوتي CI تُمنعان من الفشل الصامت.
4. استبدال تقليم CSS/Lint: إصلاح الـ 86 خطأ Biome (معظمها آمن بأمر `biome check --write`).
5. code-splitting: `manualChunks` لفصل MapLibre (يخفض الحزمة الأولية ~40%).

**مخرَج القبول:** ملف `.pmtiles` يومي قابل للتنزيل من Storage + الخريطة تقرأه · تقرير axe = 0 critical في CI · حجم أولي < 800KB.

### Sprint C — «إنسان دار السلام» (P1/P2، ~أسبوعان)
1. **حدود رسمية:** تنفيذ `docs/OFFICIAL_BOUNDARY_HANDOFF.md` مع رئاسة الحي (زيارة/خطاب رسمي) → استبدال مضلع `geo.ts` (التطبيقان) و`dar_el_salam.yaml` + إعادة تشغيل اختبارات geo الخمسة على المضلع الجديد.
2. **اختبار بشري موثق:** جلسة 5 مستخدمين (كبار سن/أمية رقمية) بأجهزتهم + سكربت TalkBack/VoiceOver مكتوب + تسجيل النتائج في `docs/` — هذا لا يُستبدل بأتمتة.
3. **Passkeys للمشرفين** (`@simplewebauthn`) على الداشبورد + منع إساءة أساسي: rate-limit per `reporter_hash` (جدول/دالة SQL) — بلا أي PII.
4. **شارات مجتمعية v0:** جدول `contributions` + عرض مجمّع في الداشبورد (مجهول) — يكفي إثبات المبدأ بلا مغالاة.
5. Edge AI خلف أعلام تحميل اختيارية (MediaPipe face blur عند التقاط صورة فقط) — يُنفّذ فقط إذا لم يمس ميزانية 1MB للحزمة الأساسية.

**بوابة إطلاق شعبي نهائية (تعريف DONE):** أزمات تُرفّع آليًا · موبايل APK مبني من CI أخضر · `.pmtiles` يُستهلك في الخريطة · 409 لا يفقد بلاغًا أبدًا · axe=0 critical + تقرير بشري موقع · حدود موقعة من الحي · صفر GPL/AGPL + صفر أسرار في CI أخضر.

---

## 6) ملاحق — أوامر التشغيل للتكرار
```bash
# أنواع وبناء
cd apps/pwa      && NODE_OPTIONS="--max-old-space-size=1024" npx tsc --noEmit && npm run build
cd apps/dashboard && NODE_OPTIONS="--max-old-space-size=1024" npx tsc --noEmit && npm run build
# وحدات
cd apps/pwa && NODE_OPTIONS="--max-old-space-size=1024" npx vitest run --reporter=verbose
# خرائط
python3 pipelines/map_builder/build_daily_pmtiles.py --dry-run
# تراخيص/أسرار/lint
cd apps/pwa && npx license-checker-rseidelsohn@4 --production --summary && npm audit --omit=dev
npx @biomejs/biome@1.9.4 check --no-errors-on-unmatched src
# روابط حية
curl -sI https://ain-el-share3-pwa.pages.dev | grep -Ei "^HTTP|content-security-policy|x-content-type-options"
curl -sI https://ain-el-share3-dashboard.pages.dev | grep -Ei "^HTTP|content-security-policy|x-content-type-options"
```
