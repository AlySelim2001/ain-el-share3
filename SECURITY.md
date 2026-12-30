# SECURITY.md — سياسة安全和报告 vulnerablity Ain El Share3

## نطاق الأمان
هذا المستند يغطي أمان تطبيق "عين الشارع" (Ain El Share3) — منصة بلاغات مجتمعية لقطاع دار السلام، القاهرة. الغرض من المنصة هو تمكين السكان من الإبلاغ عن مشكلات الخدمات العامة مع حماية الخصوصية والامتثال لـ WCAG 2.2 AA و RTL Arabic.

---

## سياسات كلمة المرور وهوية الدخول
- **لا يتم طلب كلمة مرور داخل التطبيق** — الدخول يتم عبر رابط سحبي آمن أو SSO للمؤسسات المختارة.
- **لا يوجد حساب مستخدم محلي** — التطبيق مجهول الهوية (anonymous reporting) افتراضياً.
- **لا يتم تخزين بيانات الاعتماد** (credential storage) في المتصفح أو الجهاز إلا إذا اختاره المستخدم صراحة لتسجيل دخول مجدد.

---

## سياسة إبلاغ عن الثغرات (Vulnerability Disclosure)
نرحب بأبلغي الثغرات ونرد عليها بسرعة. لتقرير ثغرة أمنية:

1. **البريد الإلكتروني**: security@ain-el-share3.local (بريد داخلي للتطوير فقط).
2. **لا ترسل بيانات حساسة** (كلمات مرور، مفاتيح API، PII) في رسالة التقرير الأولية.
3. سنرسل confirmation entro 48 hours.
4. سنقيّم الخطورة ونصدر اصلاح entro 7-14 days، بناءً على التعقيد.
5. **لا يتم فضح اسم من يرسل التقرير** إلا بإذنه الصريح.

**تصنيف الخطورة**:
- **Critical**: تسريب بيانات شخصية، ضعف يسمح بالوصول غير المصرح به للقواعد، ثغرة RCE. — الاستجابة: 24-48 hours.
- **High**: ضعف في RLS يسمح بقراءة حقول مخفية، ثغرة XSS تؤثر على المستخدمين. — الاستجابة: 3-7 days.
- **Medium**: ضعف في منطق الأعمال، بيانات غير دقيقة في aggregation. — الاستجابة: 7-14 days.
- **Low**: typo، وثائق ناقصة، UI flaw بدون تأثير أمني. — الاستجابة: 14-30 days.

---

## القيود التقنية (Technical Constraints)

### 1. لا أسرار في الواجهات (Frontend)
- **لا يحتوي كود JavaScript/WWW على api_key، SERVICE_ROLE_KEY، أو أي Secrets صريحة**.
- الأسرار (Supabase project keys، JWT secrets) مخزنة في Supabase bindings فقط، خلف RLS.
- تم التحقق: `grep -R "SERVICE_ROLE_KEY\|anon.*key" apps/pwa/src/ apps/dashboard/src/ || echo "✅ No SERVICE_ROLE_KEY in frontend"`

### 2. Row-Level Security (RLS) في Supabase
- **مفعل على tables حساسة**: `reports`، `reporter_contacts`، `report_audit_log`، `crisis_events`، `crisis_affected_confirmations`.
- **ال ruolo `anon`** (الجمهور العام) **لا يملك** `SELECT` على tables حساسة ولا على `v_reports_public_safe` — تم سحب صلاحية `anon` من هذه الـ view في `0004_harden_public_views.sql` (`REVOKE ALL ... FROM anon, PUBLIC`).
- **القراءة العامة** متاحة فقط عبر **الViews المجملة** المطبقة `k-anonymity >= 3` (مثل `v_street_service_summary`، `v_public_crisis_cards`) — لا بلاغ فردي يظهر للجمهور.
- **الدوال ذات الصلاحية `SECURITY DEFINER`** (مثل `promote_crisis_candidates()`) لها `search_path = public` وتقوم بالعمليات الآمنة فقط.
- **التحقق**: `verify_deployment.sql` يفشل إذا رصد `anon` SELECT على tables الحساسة أو على `v_reports_public_safe`.

### 3. offline-first & no PII in aggregation
- البلاغات تُحفظlocally أولاً، ثم Synchronised عند توفر الانترنت.
- **لا تحتوي البيانات المجملة المرسلة للخادم** على أسماء، عناوين، أو أرقام هواتف.
- **يتم مسح EXIF من الصور** على الجهاز قبل الرفع (local-only processing).

### 4. خريطة k‑anonymity (k >= 3)
- كل البلاغات تُصنّف في خلايا H3 بحجم grid9 (~110m).
- لا تُعرض بلاغ على اللوحة العامة إلا إذا كانت هناك **k >= 3** بلاغات في نفس الخلية.
- هذا يضمن أنه حتى إذا رأيت بلاغاً، فلا يمكنك معرفة أي من المشتركين الثلاثة هو المُبلغ.

### 5. حدود الوسائط المتعددة
- **صور البلاغات**: بعد أن تُمسح EXIF، يتم ضغط الصورة وإزالة البيانات الوصفية.
- **لا صوت مُجلَب من دون إذن** — الميكروفون غير مستخدم في الإصدار الحالي.

---

## تدقيق RLS (RLS Audit Checklist)
- [x] `reports` table: RLS enabled, `anon` has NO SELECT privilege.
- [x] `v_reports_public_safe` view: `anon` SELECT **REVOKED** by `0004_harden_public_views.sql` (kept for `authenticated` operators only). Public read is via aggregated views only (k >= 3).
- [x] `reporter_contacts` table: RLS enabled, completely hidden from `anon`.
- [x] `report_audit_log` table: RLS enabled, anon access denied.
- [x] `crisis_events` table: RLS enabled, `anon` SELECT **REVOKED** by `0005_harden_further.sql`; public reads via `v_public_crisis_cards` only.
- [x] `crisis_affected_confirmations` table: RLS enabled, restricted.
- [x] `v_public_crisis_cards` view: based on `crisis_events` with `k_anonymity_ok = true`.
- [x] `v_reports_public_safe` view: projection that excludes PII columns; `anon` access revoked by `0004_harden_public_views.sql` — not part of the public read path.
- [x] `promote_crisis_candidates()`: `SECURITY DEFINER`, `search_path = public`, EXECUTE revoked from `PUBLIC`/`anon`/`authenticated`.

---

## استثناءات وتفاصيل تقنية

| العنصر | التفصيل |
|--------|---------|
| `pg_cron` scheduling | Optional. إذاAvailable، يتم جدولة `promote_crisis_candidates()` كل 15 دقيقة. وإلا، تستخدم GitHub Actions أو task cron الخارجية. |
| `pgcrypto` extension | مطلوب للعمليات التشفيرية في بعض queries، لكنه غير مرتبط بـ PII معالجته. |
| `postgis` extension | مطلوب لتشغيل `0003_crisis_promotion.sql` trigger `reports_fill_h3_cell`. إذا لم يكن متوفراً، يتم تخطي trigger وحفظ `h3_r9_cell` يتم manually أو عبر Pipeline別. |
| `SERVICE_ROLE_KEY` | مستخدم فقط في Functions الخلفية (Backend Functions/CI)، **لا يظهر مطلقاً** في كود العميل (frontend/mobile). |

---

## ملخص سريع (TL;DR)
- **لا SERVICE_ROLE_KEY في frontend** ✅
- **RLS مفعل على tables الحساسة** ✅
- **لا PII في البلاغات العامة** ✅
- **k >= 3 anonymity in map aggregation** ✅
- **مسح EXIF локально قبل الرفع** ✅
- **البوابة إلى security@ain-el-share3.local لإبلاغ الثغرات** ✅

*هذا المستند يتطور مع المشروع. آخر تحديث: `git log --oneline -1`*

## Hardening Update (Migrations 0005-0009 ??? Live Verified)
- **Reference tables locked down (`0005`, H1):** RLS enabled and default privileges revoked on `tenants`, `districts`, `sectors`, `services`, and `street_profiles`. Public read (`SELECT`) is granted on `tenants`, `districts`, `sectors`, and `services` only; `street_profiles` stays `service_role`-only.
- **Public crisis & row-level views (`0004`/`0005`, P0/M1):** `anon` `SELECT` is revoked on `v_reports_public_safe` and `crisis_events`; public reads use aggregated views only (`v_public_crisis_cards`, `v_street_stress_index`, `v_street_service_summary`).
- **Strict write policies & payload limits (`0005`, M2/M3):** `INSERT` policies on `reporter_contacts`, `report_audit_log`, and `crisis_affected_confirmations` require privileged `app.role`; `reports` enforces server-side `description_clean <= 500` chars and `consequences <= 4096` bytes (`NOT VALID`).
- **Insert trigger fixes & default privileges (`0006`, C1/C2/N4):** `reports_enforce_boundary()` joins `tenants.slug` -> `districts.tenant_id` (`+/-25m` mark-not-reject once `districts.boundary_geom` is seeded); `audit_report_insert()` and `audit_report_status_change()` run as `SECURITY DEFINER` with `search_path = public`; `ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM anon, authenticated`.
- **Photos remain device-local only (`M5 / L5`):** Report photos stay inside IndexedDB (PWA) / local storage (mobile) and are **not** included in the sync payload. Server-side upload and `MediaPipe` face/plate blurring remain deferred (`PENDING_EXTERNAL`) until an upload path is intentionally introduced.
- **Anonymous INSERT policy fix (`0007`, live-verified):** `reports_public_insert` uses `COALESCE(current_setting('app.role', true), '')` because PostgREST leaves `app.role` unset (`NULL`).
- **`pgcrypto` search_path fix (`0008`, live-verified):** audit and boundary functions include `extensions` in `search_path` so `extensions.digest()` resolves cleanly on Supabase.
- **Tenant allowlist (`0009`, N6):** `reports_public_insert` restricts `tenant_id` to known slugs in `public.tenants`.
