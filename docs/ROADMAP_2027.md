# خارطة طريق عين الشارع 2027 (ROADMAP_2027)

> **الحالة:** وثيقة تنفيذية مرحلية (Living roadmap). آخر تحديث: 2026-06 (YYYY-MM context of repo) — تُحدّث عند اكتمال كل شريحة PR.
> **المبدأ:** شرايح صغيرة قابلة للاختبار، Offline-first، $0/month، خصوصية افتراضية، وصدق كامل في الحالة.

## 0) ملخص حالة القدرات (صادق)

| المجال | الحالة | ملاحظة |
|---|---|---|
| PWA (بلاغات + خريطة + CommunityHub) | DONE & VERIFIED (code/tests) | `vitest` PASS؛ MapLibre lazy؛ OSM CacheFirst؛ online->syncOutbox موجود. |
| Dashboard | DONE & VERIFIED (code/tests) | `vitest` PASS؛ RTL/HSTS حسب تقارير المستودع. |
| Supabase migrations 0001–0009 + RLS | DONE & VERIFIED (repo + reported live verify) | لا إعادة كتابة للتاريخ؛ أي تغيير = 0010+ forward-only. |
| Mobile Flutter core (outbox/report/status/settings) | PARTIAL | تحسينات T4/T5/T7/T8/T3 مطبقة في الكود؛ بناء/اختبار Flutter على CI (حقيقي) لكنه PENDING_EXTERNAL في هذه الجلسة (لا Android SDK هنا). |
| GitHub Releases APK (`releases/latest`) | PARTIAL | workflow نشر APK جاهز (`release-mobile-apk.yml`)؛ أول Release فعلي PENDING_EXTERNAL حتى تشغيل/Tag. |
| Boundary GeoJSON رسمي موقع | PENDING_EXTERNAL | يوجد handoff doc؛ حتى الاعتماد يبقى `INTERIM_PUBLIC_ESTIMATE`. |
| TalkBack/VoiceOver field test | PENDING_EXTERNAL | سكربت موجود؛ التنفيذ الميداني البشري مطلوب. |
| Passkeys/WebAuthn للمشغلين | PENDING_EXTERNAL | يتطلب قرار تشغيل + تنفيذ آمن + اختبارات. |
| MediaPipe/face-plate blur (opt-in, on-device) | PENDING_EXTERNAL | لا نماذج ثقيلة في Git؛ أي AI محلي يجب أن يكون اختياريًا وخفيفًا وموثقًا. |
| pg_cron crisis promotion | PENDING_EXTERNAL | يحتاج تمكين/تحقق على بيئة Supabase المستهدفة. |

**تعريف الحالات:** `DONE & VERIFIED` = دليل أمر/CI/كود مُثبت. `PARTIAL` = جزء منفذ وباقي دليل/دمج. `PENDING_EXTERNAL` = يعتمد على مورد/قرار/بيئة خارجية.

## 1) الحوكمة والقيود (غير قابلة للتفاوض)

- Offline-first لكل: إرسال البلاغ، طابور الوسائط، lookup الحدود.
- لا أسرار/لا `.env`/لا tokens في Git. لا رقم قومي.
- لا ملفات ثقيلة في Git (`*.apk`, `*.pmtiles`, `*.tflite`...): APK عبر GitHub Releases فقط.
- SQL forward-only (`0010_*.sql+`)؛ لا تعديل `0001`–`0009`.
- WCAG 2.2 AA إلزامي (تباين >= 4.5:1، أهداف لمس >= 48px/56dp، RTL، تسميات قارئ شاشة، focus-visible).
- ميزانية أداء: أجهزة Android 2–3GB RAM + شبكة 3G؛ حزمة أولية خفيفة، تحميل كسول.
- تراخيص `apps/`: MIT/BSD/Apache-2.0 فقط.

## 2) مسارات التنفيذ المرحلي

### المسار A — المجتمع والمدنية (Community & Civic Track)

| شريحة PR | النتيجة | الحالة | قبول |
|---|---|---:|---|
| A1. CommunityHub نظيف (مواهب/حملات/أفكار/تشجير greening) | UI RTL محلي التخزين، بدون CJK/نصوص وهمية | DONE & VERIFIED (code) | vitest + tsc PASS، لا نص مشوه |
| A2. حملات توعية قابلة للتهيئة محليًا | مفاتيح محلية + محتوى عربي واضح | PARTIAL | اختبار وحدة لمفاتيح التفضيل + مراجعة A11Y |
| A3. بطاقة طوارئ جيب (Pocket emergency card) | عرض أوفلاين للأرقام الموثقة + مشاركة/طباعة | PARTIAL/PENDING_EXTERNAL | يعمل أوفلاين، أرقام موثقة فقط، اختبار RTL |
| A4. نشرة حي أسبوعية (Weekly bulletin) | قالب بيانات محلي/ثابت + صفحة قراءة | PENDING_EXTERNAL | محتوى موثق + أداء خفيف |
| A5. بنك أفكار + تصويت محلي آمن | منع تلاعب بسيط، حد معدل محلي، تصدير مجهول لاحقًا | PARTIAL | اختبار وحدة للفرز/التخزين، بدون PII |

### المسار B — UI/UX وإتاحة الوصول و3D تدريجي

| شريحة PR | النتيجة | الحالة | قبول |
|---|---|---:|---|
| B1. تباين/لمس/حركة مخفضة (PWA+Mobile) | AA+، أهداف لمس 56dp، prefers-reduced-motion | PARTIAL | فحص يدوي + lint/tests + تباين محسوب |
| B2. تدقيق RTL شامل للنماذج والأخطاء | رسائل عربية واضحة، ترتيب بصري صحيح | PARTIAL | مراجعة شاشات + tests |
| B3. MapLibre 3D pitch/extrusion عند الطلب | زر تفعيل واضح، off افتراضيًا، fallback 2D | DONE & VERIFIED (PWA code path) | لا تحميل 3D افتراضي، يعمل على أجهزة ضعيفة |
| B4. وضع تباين عالي/حجم خط (Mobile settings parity) | parity مع PWA modes | PARTIAL | لقطة شاشة + اختبار Widget/manual |
| B5. اختبار ميداني TalkBack/VoiceOver | دليل تنفيذ + نتائج موثقة | PENDING_EXTERNAL | `docs/FIELD_A11Y_TEST_SCRIPT_AR.md` موقّع نتائج |

### المسار C — الأداء (2GB RAM / 3G)

| شريحة PR | النتيجة | الحالة | قبول |
|---|---|---:|---|
| C1. T4/T5/T7/T8/T3 Mobile | cacheWidth/errorBuilder, singleton queue, ألوان AA, delegates عربية, controller | DONE & VERIFIED (code) | مراجعة diff + Flutter analyze/test على CI |
| C2. T9 online->syncOutbox (PWA) | مزامنة تلقائية عند عودة الاتصال | DONE & VERIFIED (code) | موجود في `App.tsx` + test/outbox logic |
| C3. Budget APK arm64 < 25MB | قياس في CI + تحذير | PARTIAL | يظهر الحجم وSHA256 في Release workflow |
| C4. صور/وسائط blob pipeline (T10) | ضغط/تحجيم/تنظيف EXIF محلي | PARTIAL | اختبار حجم/وقت + عدم رفع EXIF |
| C5. Profiling ميداني | `flutter run --profile`, `dumpsys meminfo`, INP | PENDING_EXTERNAL | قياسات حقيقية مرفقة |

### المسار D — Backend / GIS / الخصوصية

| شريحة PR | النتيجة | الحالة | قبول |
|---|---|---:|---|
| D1. Boundary handoff + INTERIM labeling | لا ادعاء حدود رسمية | DONE & VERIFIED (docs) | `OFFICIAL_BOUNDARY_HANDOFF.md` |
| D2. استيراد GeoJSON رسمي موقع | تحديث boundary_geom بمصدر موثق | PENDING_EXTERNAL | migration 0010+ + checksum + provenance |
| D3. تسميات H3 الحقيقية مقابل grid9_ | لا تسمية مضللة | PARTIAL | مراجعة schema/docs + migration forward-only |
| D4. k-anonymity >= 3 لكل مخرجات عامة | منع كشف أفراد | DONE & VERIFIED (policy) / PARTIAL (runtime evidence) | اختبارات SQL/سياسات |
| D5. pg_cron crisis promotion | ترقية تلقائية موثقة | PENDING_EXTERNAL | دليل تشغيل + smoke SQL |
| D6. MediaPipe blur اختياري (on-device) | dynamic import، بدون نماذج في Git | PENDING_EXTERNAL | قياس RAM/latency + opt-in |

### المسار E — CI/CD وسلسلة التوريد

| شريحة PR | النتيجة | الحالة | قبول |
|---|---|---:|---|
| E1. setup-java v4 -> v5 | توحيد CI على Node24-ready action | DONE & VERIFIED (code) | YAML صالح + workflows محدثة |
| E2. Release APK workflow | tag/dispatch ينشر arm64 APK + SHA256 | PARTIAL | تشغيل فعلي ينشئ Release |
| E3. Biome schema/CLI alignment + lint script | بوابة lint صادقة | PENDING_EXTERNAL (needs pinned decision) | أمر محلي/CI موثق |
| E4. npm audit --audit-level=high | تقرير صادق بدون ادعاء أخضر زائف | PENDING_EXTERNAL | CI log |
| E5. gitleaks history scan | فحص تاريخي عند توفر البيئة | PARTIAL | workflow موجود؛ النتيجة تعتمد على التشغيل |
| E6. npm/Actions pinning review | تقليل supply-chain drift | PARTIAL | dependabot + pins موثقة |

## 3) معايير قبول عامة لكل PR

- **Evidence-first:** أمر مُنفذ + ناتج حقيقي، أو يُوسم `NOT_RUN`/`PENDING_EXTERNAL`.
- **حجم صغير:** شريحة واحدة قابلة للمراجعة (< ~300 LOC عندما ممكن).
- **A11Y:** RTL، labels عربية، تباين AA، 48px+ targets، لا اعتماد على اللون وحده.
- **Performance:** لا إضافة مكتبة ثقيلة بدون قياس؛ تجنب إعادة render واسعة؛ صور مضغوطة.
- **Security/Privacy:** لا PII، لا secrets، لا تعريض service_role، RLS أولًا.
- **GIS:** لا خلط دار السلام مع المعادي/البساتين؛ تقديرات غير رسمية موسومة بوضوح.

## 4) خطة الـ 30/60/90 يوم (واقعية)

**0–30 يوم (P0/P1):**
- دمج تحسينات Mobile/PWA/CI الحالية بعد مراجعة.
- تشغيل أول Release APK فعلي (`v3.1.0`) والتحقق من `releases/latest`.
- تفعيل GitHub Pages من `docs/` (أو التأكد من إعداداتها) والتحقق من الرابط.
- تشغيل فحص A11Y يدوي سريع على الشاشات الحرجة.

**31–60 يوم:**
- Biome/lint gate صادق، npm audit عالي المستوى، gitleaks تاريخي.
- تحسين T10 pipeline للصور (قياس قبل/بعد).
- حسم تسمية H3 vs grid9_ عبر migration 0010+ (توثيق فقط إن لم تتوفر DB).

**61–90 يوم:**
- إدخال GeoJSON رسمي موقع (عند توفره) + تحقق.
- اختبار ميداني TalkBack/VoiceOver.
- تقييم Passkeys/WebAuthn (تصميم + تهديدات) بدون تنفيذ متسرع.

## 5) العناصر المؤجلة عمدًا (PENDING_EXTERNAL)

- Passkeys/WebAuthn production rollout.
- pg_cron production enablement evidence.
- MediaPipe/AI محلي على الجهاز (opt-in فقط، بدون نماذج في Git).
- استيراد حدود رسمية موقعة.
- قياسات أداء ميدانية على أجهزة 2–3GB RAM حقيقية.

## 6) مصفوفة المخاطر

| خطر | أثر | تخفيف |
|---|---|---|
| حدود GIS غير رسمية تُعرض كحقيقة | تضليل مدني | وسم `INTERIM_PUBLIC_ESTIMATE` + handoff رسمي |
| تسرب PII/صور EXIF | خصوصية | EXIF stripping محلي + RLS + no ID |
| تضخم APK/Bundle | فشل على أجهزة ضعيفة | split-per-abi, lazy load, budget check |
| CI أخضر زائف | ثقة مضللة | لا echo gates؛ PASS/FAIL حقيقي |
| اعتماد runtime مدفوع | استدامة | $0 stack فقط، مفاتيح عامة anon فقط |

---
**آخر كلمة:** أي بند بدون دليل تشغيل/قياس/اعتماد خارجي لا يُسجل "مكتمل" — يُسجل `PENDING_EXTERNAL` أو `NOT_VERIFIED` بوضوح.
