# QA / Gap Audit — عين الشارع (دار السلام)

**التاريخ:** 2026-12-26  
**النطاق:** PWA المواطن (`apps/pwa`) + لوحة القرار (`apps/dashboard`) + Supabase (`ain-el-share3`) + Cloudflare Pages + GitHub Actions.

يوضح هذا التقرير بصدق ما هو **يعمل فعليًا الآن** مقابل ما هو **موجود جزئيًا/تجريبي** أو **متروك لمرحلة لاحقة**. لا يدّعي اكتمال الاختبار من الطرف إلى الطرف (E2E) في المتصفح إلا حيث يمكن إثباته.

## الملخص التنفيذي

- **البناء:** `npm run build` ناجح في التطبيقين (`tsc --noEmit` نظيف + `vite build`، بدون أخطاء TypeScript). لا يوجد `SERVICE_ROLE_KEY` في أي ملف frontend، ولا حزم GPL/AGPL في الشجرة، و0 ثغرات إنتاجية (`npm audit --omit=dev`).
- **الخرائط الفعلية:** `maplibre-gl@6.23.1` (BSD-3-Clause) في التطبيقين مع بلاطات OpenStreetMap الحية وإسناد `© OpenStreetMap contributors`. CSP مضبوط بالتوجيهات المطلوبة بدقة (`img-src`/`connect-src`/`worker-src`/`child-src`).
- **PWA:** خريطة تفاعلية بـ 4 قطاعات + 5 محاور قابلة للتبديل، دبوس قابل للسحب/النقر مع فحص حدودي، زر GPS برسائل عربية، نقاط مجمّعة حية من Supabase Storage مع fallback، Outbox بمزامنة Supabase REST بـ anon key + RLS، حالات «محفوظ أوفلاين / جاري الإرسال / تم الإرسال / فشل الإرسال» وزر «إعادة المحاولة»، وضع الوصول محفوظ في `localStorage`، قراءة صوتية `ar-EG`، وكل أرقام الطوارئ/التصعيد كروابط `tel:`؛ الميزات غير المبنية موسومة بـ «قريبًا» بدل أزرار ميتة.
- **Dashboard:** خريطة MapLibre GL بدوائر أولوية مجمّعة (عاجل أحمر / متوسط كهرماني / منخفض أخضر) مرتبطة بالفلاتر الأربعة، زر «تصدير لقطة الخريطة للتقرير الأسبوعي» بصيغة PNG (`canvasContextAttributes.preserveDrawingBuffer: true`)، قراءة حية من `v_street_service_summary` و`v_street_stress_index` مع شارة مصدر صريحة، CSV بـ UTF-8 BOM، و`@media print`.
- **البنية التحتية المنشورة فعليًا:** مشروع Supabase `ain-el-share3` في `eu-central-1` نشط، ملفات SQL الأربعة مطبقة، `verify_deployment.sql` PASS، اختبار سلسلة التدقيق PASS، دلو التخزين العام `ain-el-share3-maps` منشور (`manifest.json` + `geojson`، `k_anonymity=3`، 7 ميزات)، وتشغيل GitHub Actions أخضر (`51898148249`). تطبيقا Pages منشوران ويعيدان HTTP 200 مع ترويسات الأمان.
- **فجوات صادقة متبقية:** لا يوجد اختبار E2E في متصفح حقيقي على النسخة غير المُرسلة بعد (ال Phase 3(A) لم يُنشر بعد بانتظار الموافقة)؛ حدود القطاعات تقريبية للاسترشاد لا قانونية؛ دوائر Dashboard مجمّعة على مستوى القطاع/المجموعة ولا تعرض مواقع فردية؛ بطاقة الأزمة ثابتة تجريبية؛ R2 معطّل لأنه يتطلب بطاقة ائتمان.

## 1) مصفوفة الحالة (WORKING / PARTIAL / PENDING)

| المجال | الحالة | الدليل / الملاحظة |
|---|---|---|
| بناء PWA (TypeScript + Vite + Workbox) | **WORKING** | `apps/pwa`: `npm run build` نجح بدون أخطاء (PWA v0.20.5، 7 ملفات precache). |
| بناء Dashboard (TypeScript + Vite) | **WORKING** | `apps/dashboard`: `npm run build` نجح بدون أخطاء. |
| CSP وتوريسات الأمان (`_headers`) | **WORKING (ملفات)** | `img-src 'self' data: blob: https://tile.openstreetmap.org https://*.tile.openstreetmap.org https://*.supabase.co;` و`connect-src 'self' https://*.supabase.co https://tile.openstreetmap.org https://*.tile.openstreetmap.org;` و`worker-src 'self' blob:;` و`child-src 'self' blob:;` في كلا التطبيقين، مع `NoSniff`/`Referrer-Policy`/`X-Frame-Options`/`Permissions-Policy`. |
| PWA: خريطة MapLibre GL + OSM | **WORKING** | `apps/pwa/src/DarElSalamMap.tsx`: مركز `[31.2372, 29.9873]`، zoom `14`، بلاطات `https://tile.openstreetmap.org/{z}/{x}/{y}.png`، إسناد OSM، طبقات القطاعات/المحاور/النقاط المجمّعة بتبديل حي. |
| PWA: دبوس + فحص حدودي + GPS | **WORKING (كود/واجهة)** | دبوس قابل للسحب والنقر، `classifyBoundary` في `geo.ts` يفرّق بين دار السلام والمعادي/البساتين/أثر النبي، زر GPS برسائل عربية عند الرفض/المهلة/الأوفلاين. **الحدود تقريبية وليست مسحًا قضائيًا**. |
| PWA: نقاط مجمّعة حية + Fallback | **WORKING** | يقرأ `manifest.json` ثم `geojson` من `ain-el-share3-maps/dar-el-salam/latest` عبر `VITE_MAPS_BASE_URL` المشتق من `VITE_SUPABASE_URL`، مع شارة «حية / أوفلاين Fallback». |
| PWA: Outbox + مزامنة Supabase REST | **WORKING (كود)** | `syncOutbox()` يرسل `POST /rest/v1/reports` بـ `VITE_SUPABASE_ANON_KEY` فقط (RLS) و`reporter_hash` SHA-256 غير مُعرِّف، مع حالات `pending/sending/synced/failed` وزر «إعادة المحاولة». **لم يُجرَ إرسال من متصفح فعلي بعد**؛ صلاحية `GRANT INSERT ON reports TO anon` وRLS مؤكدة في DB المنشورة. |
| PWA: Zero Dead Buttons | **WORKING (كود)** | أوضاع الوصول (قياسي/مبسط/تباين عالي/خط كبير 200%) محفوظة في `localStorage`؛ «🔊 قراءة» و«قراءة إرشادات السلامة» تستخدم `speechSynthesis` بـ `ar-EG` مع رسالة بديلة عند عدم الدعم؛ كل الأرقام `121 / 125 / 175 / 129 / 16528 / 0225272350` روابط `tel:`؛ «بوت تليجرام» و«whisper.cpp» موسومة بـ «قريبًا» (لا أزرار بلا وظيفة). |
| PWA: إزالة EXIF | **WORKING (كود)** | `stripExifToDataUrl` قبل الحفظ، مع إشعار للمستخدم. |
| Dashboard: خريطة فعلية + دوائر أولوية | **WORKING** | `apps/dashboard/src/DashboardMap.tsx`: MapLibre GL + OSM + مضلعات القطاعات، دوائر بـ `circle-color`/`circle-radius` حسب الأولوية والعبء، Popup آمن بـ `setDOMContent` (بدون `setHTML`)، مرتبطة مباشرة بفلاتر القطاع/الخدمة/الحالة/الأولوية. |
| Dashboard: تصدير لقطة PNG | **WORKING (كود)** | زر «تصدير لقطة الخريطة للتقرير الأسبوعي» بـ `canvasContextAttributes.preserveDrawingBuffer: true` و`toBlob('image/png')` مع fallback إلى `toDataURL`. يحتاج تحققًا بصريًا على متصفح بعد النشر. |
| Dashboard: قراءة حية من Supabase | **WORKING (كود/صلاحيات)** | `fetchView` على `v_street_service_summary` و`v_street_stress_index` بمفتاح anon ومهلة 8 ثوانٍ، مع حاجز `k-anonymity ≥ 3` في الواجهة. منح `SELECT` للـ `anon` مؤكد عبر `verify_deployment.sql`؛ لا توجد صفوف عامة كافية بعد، فتظهر شارة `متصل بـ Supabase (لا توجد بيانات مجمعة بعد)` أو `بيانات تجريبية` بوضوح. |
| شارة مصدر البيانات | **WORKING** | `بيانات حية (Supabase)` / `متصل بـ Supabase (لا توجد بيانات مجمعة بعد)` / `تعذر قراءة البيانات الحية — عرض تجريبي مؤقت` / `بيانات تجريبية (Demo)` + نص توضيحي وآخر تحديث. |
| تصدير CSV وطباعة/PDF | **WORKING** | CSV بـ UTF-8 BOM (`\uFEFF`) لعرض العربي في Excel؛ `@media print` يخفي أدوات التحكم ويطبع ملخص الفلاتر. PDF عبر طباعة المتصفح لا مولّد server-side. |
| Supabase SQL + RLS + سلسلة التدقيق | **WORKING (منشور)** | 4 ملفات migrations مطبقة، `verify_deployment.sql` PASS، اختبار audit-chain PASS، `anon` لا يقرأ `reports` الخام ولا `reporter_contacts` ولا `report_audit_log`. |
| Supabase Storage + GitHub Actions | **WORKING (منشور)** | دلو عام `ain-el-share3-maps`، `manifest.json` HTTP 200 مع `access-control-allow-origin: *` (`k_anonymity=3`، 7 ميزات)، workflow `daily-pmtiles.yml` أخضر بالرفع الافتراضي إلى Supabase Storage. R2 معطّل/mعطّل افتراضيًا لأنه يتطلب بطاقة ائتمان (`[code: 10042]`). |
| حقوق التراخيص والسرية | **WORKING** | `maplibre-gl` BSD-3-Clause، لا حزم GPL/AGPL/ LGPL في `node_modules`، لا `SERVICE_ROLE_KEY` في `apps/`، 0 ثغرات في تبعيات الإنتاج. |
| إعادة النشر واختبار المتصفح والهاتف | **PENDING** | التعديلات الحالية **غير مُرسلة وغير منشورة** بانتظار موافقة المستخدم؛ لم يُجرَ اختبار GPS/الصوت/الطباعة/PNG/مزامنة الإرسال على جهاز فعلي. |

## 2) ما تم التحقق منه فعليًا في هذا التشغيل

1. `npm run build` في `apps/pwa` و`apps/dashboard`: `tsc --noEmit` نظيف + إنتاج `dist/` ناجح.
2. فحص `_headers` في التطبيقين: التوجيهات المطلوبة لـ CSP مطابقة حرفيًا.
3. فحص `apps/` بحثًا عن `SERVICE_ROLE_KEY`: لا يوجد سوى سطر تحذيري في `.env.example` يمنع وضعه.
4. فحص تراخيص كل الحزم المثبتة في التطبيقين: لا توجد حزم GPL/AGPL/LGPL.
5. `npm audit --omit=dev`: 0 ثغرات إنتاجية في التطبيقين.
6. Supabase المنشور: migrations + `verify_deployment.sql` + audit-chain + دلو الخرائط + CORS + green workflow (من المرحلة السابقة، موثّقة في `docs/DEPLOYMENT_RUNBOOK_2027.md`).

## 3) حدود/مخاطر معروفة (يجب عدم ادعائها «مكتملة»)

- **لا اختبار E2E في متصفح/موبايل:** نجاح البناء وصلاحيات DB لا يثبتان سلوك WebGL/GPS/الصوت/تنزيل PNG على أجهزة حقيقية؛ يلزم اختبار يدوي بعد النشر.
- **CSP تستخدم `style-src 'unsafe-inline'`** وPWA يضيف `'wasm-unsafe-eval'` في `script-src`: لتوافق أنماط الخرائط/Service Worker؛ يمكن تشديدها لاحقًا بـ nonce/hash.
- **بلاطات OSM تحتاج اتصالًا:** واجهة الخريطة والطبقات المحلية تعمل أوفلاين، لكن صور البلاطات لا تُخزّن كلها أوفلاين.
- **دوائر Dashboard تجميعية على مستوى القطاع/المجموعة:** لا تُعرض مواقع منازل أو نقاط فردية، ولا تُختلق إحداثيات لخلية غير قابلة للفك.
- **بطاقة الأزمة ثابتة تجريبية** (`CRISIS` في `apps/dashboard/src/data.ts`) وليست مربوطة بـ `v_public_crisis_cards` بعد.
- **ثغرات أدوات التطوير فقط:** `npm audit` (مع dev) يُظهر تنبيهات في `vite@5.4.21` (أخطرها dev-server فقط، لا يؤثر على `dist/` المنشور) وبعض تبعيات `vite-plugin-pwa`؛ ترقية Vite إلى 6 تتطلب ترقية `vite-plugin-pwa` معها.
- **أرقام الجهات** مأخوذة من الدليل المعتمد في المشروع؛ يُنصح بالتحقق الدوري مع الجهات الرسمية قبل التعميم.
- **لم يُنفّذ commit/push/redeploy:** التعديلات متروكة في شجرة العمل بانتظار موافقة صريحة.

## 4) خطوات تحقق يدوية مقترحة (بعد الموافقة على النشر)

1. مراجعة `git diff` ثم `git commit` + `git push`، وإعادة نشر `apps/pwa` و`apps/dashboard` على Cloudflare Pages مع `VITE_SUPABASE_URL` و`VITE_SUPABASE_ANON_KEY`.
2. فتح `https://ain-el-share3-pwa.pages.dev` على موبايل: ظهور بلاطات OSM، تبديل القطاعات/المحاور، سحب الدبوس وظهور تنبيه حدودي، زر GPS، حفظ بلاغ أوفلاين ثم مزامنته عند عودة الاتصال وظهور «تم الإرسال»، تجربة «إعادة المحاولة»، تبديل وضع الوصول وإعادة التحميل للتأكد من الحفظ، وقراءة صوتية.
3. فتح `https://ain-el-share3-dashboard.pages.dev`: ظهور شارة مصدر البيانات الصحيحة، تغيير الفلاتر وتأثر الدوائر، تصدير CSV وفتحه في Excel (عربي سليم)، وتصدير لقطة PNG.
4. فحص أدوات المطوّر (Network/CSP): عدم وجود أخطاء CSP أو رفض لبلاطات OSM/Supabase، وعدم إرسال أي مفتاح `service_role` أو بيانات شخصية.
