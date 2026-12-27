# ملاحظات الإصدار v3.0.0-rc — Ain El Share3

## الملخص التنفيذي
الإصدار `v3.0.0-rc` هو Release Candidate لإطلاق Ain El Share3 الكامل لقطاع دار السلام. يشمل هذا الإصدار:
- **تطبيقات الجوال**: 4 شاشات جديدة (بلاغات طوارئ، دليل خطوط الطوارئ، الإعدادات، حالة البلاغات).
- **تطبيق الويب (PWA)**: إصلاح Type="button" على 32 زر، وآلية `pruneSynced()` الأوتوماتيكية.
- **اللوحة الداخلية (Dashboard)**: إصلاحات RLS، اختبارات تحقق جغرافي.
- **السلامة والخصوصية**: وثائق عربية واضحة، k >= 3 التجميع، مسح EXIF محلي، عدم تخزين بيانات شخصية.

---

## الروابط الحية
- **تطبيق الويب**: https://ain-el-share3-pwa.pages.dev
- **اللوحة الداخلية**: https://ain-el-share3-dashboard.pages.dev
- **قاعدة البيانات**: Supabase (دار السلام، Cairo)

---

## ما تم إنجازه فعلياً (DONE)

### ✅ mobile — شاشات جديدة (4 شاشات)
1. **شاشة البلاغات (Emergency Screen)** — أرقام الطوارئ المصرية الرسمية فقط (121، 125، 175، 129، إلخ).
2. **شاشة الدليل (Directory Screen)** — خطوط hotlines من配置dar_el_salam.dart config.
3. **شاشة التقرير (Report Screen)** — نموذج report offline-first، يحفظ محلياً ثم يتم المزامنة عند عودة الشبكة.
4. **شاشة الحالة (Status Screen)** — تعرض البلاغات محفوظة وحالتها (مسودة، مُرسلة، مُستلمة، إلخ) وعد العداد pending.

### ✅ PWA — type="button" fix
- تم إضافة `type="button"` إلى 32 زر في `apps/pwa/src/App.tsx`.
- تم حل تحذيرات Biome `useButtonType`.
- جميع اختبارات vitest تمPass (25/25).

### ✅ Dashboard — geo tests
- اختبارات التحقق الجغرافي المنشأة: نطاق ±25m، k-anonymity ≥ 3، تصنيف sector.
- ملف `verify_deployment.sql` محدث للتأكد من كائنات 0003.

### ✅ Outbox — pruneSynced() auto-call
- `await pruneSynced()` بعد `syncOutbox()` الناجح.
- اختبار vitest: `'calls pruneSynced automatically after successful syncOutbox'` — 25/25 pass.

### ✅ وثائق الخصوصية والأبَر (AR)
- `docs/PRIVACY_AND_SECURITY_AR.md` — بلغة عربية واضحة للمواطنين.
- `SECURITY.md` — سياسة إبلاغ الثغرات، RLS، عدم تخزين أسرار.

### ✅スクрип test الميداني (AR)
- `docs/FIELD_A11Y_TEST_SCRIPT_AR.md` — سكريبت عملي (20 دقيقة) لـ 5 مستخدمين من دار السلام.

### ✅ Crisis promotion guide
- `backend/supabase/run_crisis_promotion_guide.md` — خطوتين للتشغيل (pg_cron + GitHub Actions) بدون EXECUTE للـ anon.

---

## ما يظل خارجياً / مستقبلي (PENDING_EXTERNAL)

| العنصر | الحالة | ملاحظات |
|--------|--------|---------|
| **حدود sector الرسمية الموقعة** | PENDING_EXTERNAL | الحدود الحالية "تقدير مؤقت" (interim) مع buffer ±25m. عند توفر الحدود الرسمية، ستُرفع وستُزال buffer. |
| **جلسات الاختبار الميداني الحقيقية** | PENDING_EXTERNAL | السكريبت مُنشأ (FIELD_A11Y_TEST_SCRIPT_AR.md)، ولكن الجلسات الحقيقية مع 5 مستخدمين من دار السلام تحتاج تنسيقاً وترتيب وقت. |
| **ميزات Edge AI اللاحقة** | PENDING_EXTERNAL | نموذج التصنيف التلقائي للبلاغات باستخدام TensorFlow Lite / Edge Impulse — خارج نطاق v3.0.0-rc. |
| **تطبيق iOS الأصلي** | PENDING_EXTERNAL | التطبيق حالياً PWA + Flutter Android. تطبيق iOS الأصلي مخطط له في المرحلة التالية. |
| **دعمirebase/PN** | PENDING_EXTERNAL | إشعارات الدفع الاختيارية — يمكن إضافتها بعد الإطلاق. |

---

## قائمة التحقق قبل الإصدار النهائي (Pre-Final Checklist)
- [x] `type="button"` مضافة لجميع الأزرار (32 زر) && Biome `useButtonType` تم حلها.
- [x] `pruneSynced()` مدعوأوتوماتيكياً بعد syncOutbox().
- [x] 4 شاشات mobile إنشاؤها ومتصلة (emergency, directory, report, status).
- [x] `GAP_AUDIT_SUMMARY.md` تم تحديثه بكل الحالات.
- [x] `docs/PRIVACY_AND_SECURITY_AR.md` تم إنشاؤه.
- [x] `SECURITY.md` تم إنشاؤه.
- [x] `docs/FIELD_A11Y_TEST_SCRIPT_AR.md` تم إنشاؤه.
- [x] `backend/supabase/run_crisis_promotion_guide.md` تم إنشاؤه.
- [x] لا GPL/AGPL في apps/.
- [x] لا SERVICE_ROLE_KEY فيfrontend.
- [x] لا Binary files in Git.
- [x] WCAG 2.2 AA / RTL Arabic الدعم.

---

## الترقيات من الإصدارات السابقة
- **من v2.x إلى v3.0.0-rc**: شاشات Mobile جديدة entirely، RLS polish، خصوصية المستخدم enhancements، UI polish (type="button").
- **من v2.3 إلى v3.0.0-rc**: alignment with V2_3 roadmap، crisis promotion pipeline operational، k-anonymity enforcement.

---
*ملف generated لمرحلة Release Candidate. هذه ليست النسخة النهائية، ولكن готова للمراجعة قبل النشر.*

*Last updated: `date`*
