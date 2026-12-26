# DEPLOYMENT_RUNBOOK_2027 — عين الشارع (دار السلام)

> هدف: إطلاق مجاني 100% (Supabase Free + Supabase Storage Free + Cloudflare Pages Free + GitHub Actions) بدون أسرار داخل Git. Cloudflare R2 خيار مستقبلي معطّل افتراضيًا.

## 0) قواعد أمان (غير قابلة للتفاوض)
- لا تضع أي مفاتيح/كلمات مرور/توكنات في المستودع أو Issues أو المحادثات.
- استخدم GitHub Secrets / Cloudflare env vars / `.env` محلي غير مُلتزم فقط.
- لا تستخدم `SUPABASE_SERVICE_ROLE_KEY` في الواجهة (PWA/Dashboard). الواجهات تستخدم `VITE_SUPABASE_ANON_KEY` فقط.
- لا ترفع ملفات ثقيلة/بيانات خام/بلاغات/صور داخل Git. الخرائط المجمعة ترفع إلى bucket العام `ain-el-share3-maps` في Supabase Storage.

## 1) Supabase Free (PostgreSQL + PostGIS)
1. أنشئ مشروع Supabase Free (Region قريب من المستخدمين قدر الإمكان).
2. من SQL Editor أو `psql` شغّل الملفات بالترتيب:
   1. `backend/supabase/migrations/0001_initial_schema.sql`
   2. `backend/supabase/migrations/0002_h3_audit_crisis_sla.sql`
   3. `backend/supabase/seed_authorities_dar_el_salam.sql`
   4. `backend/supabase/verify_deployment.sql` (تحقق غير مُدمّر)
3. أو استخدم السكريبت الآمن (يقرأ `SUPABASE_DB_URL` من البيئة فقط):
   ```bash
   export SUPABASE_DB_URL="postgresql://..."   # لا تحفظه في Git
   bash backend/supabase/apply_migrations.sh
   ```
4. تأكد من نتائج `verify_deployment.sql`: PostGIS/pgcrypto مفعّلان، الجداول/الـViews موجودة، RLS مفعّل على الجداول الحساسة، `anon` لا يقرأ `reporter_contacts`/audit/raw reports، و`verify_audit_chain()` تعمل، والأرقام الرسمية مزروعة.

## 2) Cloudflare Pages Free (موقعان)
أنشئ مشروعين Pages من نفس الريبو:

| الإعداد | PWA | Dashboard |
|---|---|---|
| Project name | `ain-el-share3-pwa` | `ain-el-share3-dashboard` |
| Root directory | `apps/pwa` | `apps/dashboard` |
| Build command | `npm run build` | `npm run build` |
| Build output | `dist` | `dist` |
| Node | 20/22 | 20/22 |

### متغيرات البيئة (Cloudflare Pages > Settings > Environment variables)
(قيم عامة فقط للواجهة — بدون SERVICE ROLE)
- `VITE_SUPABASE_URL` = `https://<project-ref>.supabase.co`
- `VITE_SUPABASE_ANON_KEY` = `<anon public key>`
- `VITE_MAPS_BASE_URL` = `https://<project-ref>.supabase.co/storage/v1/object/public/ain-el-share3-maps` (اختياري؛ يُشتق تلقائيًا من `VITE_SUPABASE_URL`)

> ملاحظة: ملفات `apps/*/public/_redirects` و`_headers` تُنسخ تلقائيًا إلى `dist/` وتضبط SPA routing + Security Headers.

## 3) GitHub Secrets (للخرائط اليومية / Supabase Storage)
أضف سرّين فقط (Settings > Secrets and variables > Actions):

| Secret | الغرض |
|---|---|
| `SUPABASE_URL` | عنوان مشروع Supabase |
| `SUPABASE_SERVICE_ROLE_KEY` | مفتاح خدمة (CI فقط، غير مُعرّض للواجهة) |

أنشئ bucket عامًا للقراءة فقط باسم `ain-el-share3-maps` في Supabase Storage. أسرار R2 الأربعة (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET_NAME`) اختيارية للخيار المستقبلي المعطّل افتراضيًا.

أوامر آمنة (تقرأ القيمة من الطرفية دون طباعتها في التاريخ عند استخدام غلاف آمن):
```bash
gh secret set SUPABASE_URL
gh secret set SUPABASE_SERVICE_ROLE_KEY
```

## 4) الخرائط اليومية (GitHub Actions + Supabase Storage)
- Workflow: `.github/workflows/daily-pmtiles.yml` (cron يومي + تشغيل يدوي).
- إذا الأسرار ناقصة: يشغّل `--dry-run` تلقائيًا ويتجاوز الرفع بأمان (لا فشل صامت، لا تسريب).
- عند اكتمال الأسرار: يبني GeoJSON مجمّع (`k-anonymity >= 3`) ويرفع إلى bucket `ain-el-share3-maps` تحت `dar-el-salam/YYYY-MM-DD/` و`dar-el-salam/latest/` (بدون أي ملفات خام داخل Git).
- `pipelines/map_builder/build_daily_pmtiles.py` يدعم `--dry-run` و`--upload-supabase-storage` (افتراضي) و`--upload-r2` (خيار مستقبلي معطّل افتراضيًا) ويمنع طباعة الأسرار.
- الواجهتان تقرآن `VITE_MAPS_BASE_URL` أو تشتقانه من `VITE_SUPABASE_URL` مع Graceful Fallback.

## 5) Post-Deploy Smoke Test
- [ ] PWA تفتح على Cloudflare Pages وتعرض الواجهة RTL بدون أخطاء Console قاتلة.
- [ ] PWA تعمل أوفلاين (Service Worker) وتحفظ بلاغًا محليًا (Outbox) ثم تعرضه في "المحفوظات".
- [ ] أزرار الطوارئ تفتح `tel:` للأرقام: 129/121/125/175.
- [ ] Dashboard يفتح ويعرض بيانات Demo المجمعة والفلاتر وCSV/Print.
- [ ] `_headers` فعالة (افحص Response Headers: CSP, nosniff, referrer-policy, permissions-policy).
- [ ] `_redirects` تعمل (فتح مسار عميق يعيد `/index.html`).
- [ ] Supabase: `verify_deployment.sql` PASS (RLS true على الجداول الحساسة، anon لا يقرأ reporter_contacts/audit).
- [ ] لا `SERVICE_ROLE_KEY` في أي ملف Frontend/`dist`/Git history.
- [ ] Workflow daily-pmtiles: dry-run يمر بدون أسرار؛ مع الأسرار يرفع manifest/geojson إلى `ain-el-share3-maps` ويُقرأ عامًا (HTTP 200).

## مراجع محلية
- `backend/supabase/apply_migrations.sh`
- `backend/supabase/verify_deployment.sql`
- `apps/pwa/.env.example`, `apps/dashboard/.env.example`
- `pipelines/map_builder/build_daily_pmtiles.py`
