<div dir="rtl" lang="ar">

# عين الشارع — حي دار السلام، القاهرة

**منصة مدنية مجانية ومفتوحة المصدر (Offline-first, $0/month)** لخدمة أهالي حي دار السلام: إبلاغ عن المشكلات، متابعة الحالة، خريطة مجتمعية، وخدمات محلية — بخصوصية صارمة وبدون رقم قومي.

[![Build Mobile APK](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/build-mobile-apk.yml/badge.svg)](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/build-mobile-apk.yml)
[![Android E2E](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/android-e2e.yml/badge.svg)](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/android-e2e.yml)
[![Security Audit](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/oes-security-audit.yml/badge.svg)](https://github.com/AlySelim2001/ain-el-share3/actions/workflows/oes-security-audit.yml)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)
![Offline-first](https://img.shields.io/badge/Offline--first-yes-0f766e)
![WCAG 2.2](https://img.shields.io/badge/WCAG-2.2_AA-1d4ed8)
![Supabase](https://img.shields.io/badge/Supabase-verified_0001--0009-16a34a)

## روابط سريعة (Action Links)

| الإجراء | الرابط |
|---|---|
| **تحميل أحدث APK (Android arm64-v8a)** | https://github.com/AlySelim2001/ain-el-share3/releases/latest |
| **فتح تطبيق الويب (PWA)** | https://ain-el-share3-pwa.pages.dev |
| **لوحة المتابعة (Dashboard)** | https://ain-el-share3-dashboard.pages.dev |
| **صفحة الهبوط (GitHub Pages)** | https://alyselim2001.github.io/ain-el-share3/ |
| **حالة البناء والاختبارات (Actions)** | https://github.com/AlySelim2001/ain-el-share3/actions |

> رابط الـ APK أعلاه يشير دائمًا إلى أحدث إصدار منشور عبر GitHub Releases (`releases/latest`). ملف `SHA256SUMS.txt` مرفق مع كل إصدار للتحقق من سلامة الملف.

## نطاق الخدمة (دار السلام فقط)

**٤ قطاعات رسمية (حي دار السلام):**
1. الملاحة شمال
2. الملاحة جنوب
3. جزيرة دار السلام (شعبية السوايسة)
4. حدائق المعادي (الجزء التابع لدار السلام فقط)

**٥ محاور حظر التوك توك (مرجعية تشغيلية):** كورنيش النيل، طريق الأوتوستراد، شارع الفيوم، شارع الملك الصالح، شارع محمد أنور السادات.  
**تنبيه حدودي:** يتم فصل نطاق دار السلام بدقة عن المعادي والبساتين. أي تقدير حدودي غير موثق يُعامل كـ `INTERIM_PUBLIC_ESTIMATE` حتى اعتماد GeoJSON رسمي موقع (انظر `docs/OFFICIAL_BOUNDARY_HANDOFF.md`).

## الخطوط الساخنة الموثّقة (مصر)

| الجهة | الرقم |
|---|---:|
| الإسعاف | 123 |
| الشرطة / النجدة | 122 |
| الدفاع المدني / المطافي | 180 |
| الكهرباء (طوارئ) | 121 |
| الغاز الطبيعي (طوارئ) | 129 |
| مياه الشرب (طوارئ) | 125 |
| شركة الصرف الصحي بالقاهرة | 175 |
| الخط الساخن للمرافق (محافظة القاهرة) | 16528 |
| رقم طوارئ حي دار السلام | 0225272350 |

*الأرقام الرسمية قابلة للتحديث بالمراجع الحكومية؛ التطبيق يعرضها للمساعدة السريعة ولا يستبدل الاتصال المباشر بجهات الطوارئ.*

## ماذا يقدم التطبيق؟

- **إبلاغ مدني Offline-first:** تسجيل بلاغ مع صورة (اختياري) وحفظه محليًا ثم مزامنته عند توفر الاتصال.
- **خصوصية الصور:** معالجة محلية لتقليل بيانات EXIF قبل الإرسال/الحفظ المحلي (على الجهاز).
- **خريطة مجتمعية (MapLibre):** تحميل كسول، كاش Tiles لـ OSM (CacheFirst)، تبديل منظور 3D تدريجي اختياري.
- **مركز المجتمع (PWA):** مبادرات التشجير، دليل المواهب، حملات توعية قابلة للتهيئة، وبنك أفكار محلي (تخزين محلي على الجهاز).
- **لوحة متابعة (Dashboard):** عرض مؤشرات مجمّعة/تشغيلية مع حراسة أمان وواجهات RTL.
- **إتاحة وصول (A11Y):** أهداف لمس كبيرة، دعم RTL، تباين AA، وتقليل الحركة `prefers-reduced-motion`.

## المعمارية (ملخص)

```mermaid
flowchart LR
  A["Resident Mobile/PWA"] -->|"Offline outbox"| B["Local Queue (SQLite/IndexedDB)"]
  B -->|"Sync when online (anon + RLS)"| C["Supabase Postgres/PostGIS"]
  C --> D["Dashboard (React)"]
  C --> E["RLS + Audit + k-anonymity >= 3"]
  A --> F["OSM Tiles / MapLibre (lazy)"]
  G["GitHub Actions"] -->|"Build arm64 APK"| H["GitHub Releases (latest APK + SHA256)"]
```

## الخصوصية والأمان (ملخص تنفيذي)

- لا رقم قومي، لا تتبع إعلاني، ولا أسرار داخل المستودع.
- Supabase migrations `0001`–`0009` مطبّقة ومُتحقق منها (RLS مفعّل، سياسات افتراضية مانعة).
- مفتاح `anon` عام بطبيعته؛ الأمان الحقيقي عبر RLS/سياسات الخادم وليس بإخفاء المفتاح.
- `k-anonymity >= 3` لمخرجات التجميع المكاني/الخرائط العامة.
- الصور تُعالج محليًا (تقليل EXIF)؛ لا يتم رفع ملفات APK/خرائط ثقيلة إلى Git.

## الأداء والأجهزة منخفضة الموارد

- هدف: العمل على أجهزة Android 2–3GB RAM وشبكات 3G.
- PWA: تحميل كسول للخريطة/المكونات الثقيلة، وCaching للأصول والخرائط.
- Mobile: ضغط/تحجيم الصور قبل الحفظ (`cacheWidth` للعرض)، طابور محلي singleton، وواجهة بسيطة قليلة إعادة البناء.

## التشغيل المحلي (مختصر)

```bash
# PWA
NODE_OPTIONS="--max-old-space-size=1024" npm --prefix apps/pwa ci
NODE_OPTIONS="--max-old-space-size=1024" npm --prefix apps/pwa test
NODE_OPTIONS="--max-old-space-size=1024" npx --prefix apps/pwa tsc --noEmit -p apps/pwa/tsconfig.json

# Dashboard
NODE_OPTIONS="--max-old-space-size=1024" npm --prefix apps/dashboard ci
NODE_OPTIONS="--max-old-space-size=1024" npm --prefix apps/dashboard test
NODE_OPTIONS="--max-old-space-size=1024" npx --prefix apps/dashboard tsc --noEmit -p apps/dashboard/tsconfig.json
```

## نشر APK (GitHub Releases)

- يتم بناء ونشر `app-arm64-v8a-release.apk` + `SHA256SUMS.txt` تلقائيًا عبر workflow: `.github/workflows/release-mobile-apk.yml`.
- المشغلات: `push` على tag يبدأ بـ `v*` أو تشغيل يدوي `workflow_dispatch` مع `tag_name`.
- أسرار CI المطلوبة للبناء (Secrets في GitHub فقط): `SUPABASE_URL`, `SUPABASE_ANON_KEY` (مفتاح anon عام).

## التوثيق

- خارطة الطريق: [`docs/ROADMAP_2027.md`](docs/ROADMAP_2027.md)
- دليل النشر: [`docs/DEPLOYMENT_RUNBOOK_2027.md`](docs/DEPLOYMENT_RUNBOOK_2027.md)
- الخصوصية والأمان: [`docs/PRIVACY_AND_SECURITY_AR.md`](docs/PRIVACY_AND_SECURITY_AR.md)
- تدقيق الثغرات/الصحة: [`docs/REPO_HEALTH_REPORT_2027.md`](docs/REPO_HEALTH_REPORT_2027.md)
- تسليم حدود رسمية: [`docs/OFFICIAL_BOUNDARY_HANDOFF.md`](docs/OFFICIAL_BOUNDARY_HANDOFF.md)

## المساهمة

راجع [`CONTRIBUTING.md`](CONTRIBUTING.md). المساهمات مرحب بها ضمن ضوابط الخصوصية، الأمان، وإتاحة الوصول.

## الترخيص

Apache-2.0. راجع [`LICENSE`](LICENSE) و[`NOTICE`](NOTICE).

</div>
