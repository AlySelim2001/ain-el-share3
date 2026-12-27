# تشغيل ترقية crisis candidates - دليل التشغيل (run_crisis_promotion_guide.md)

## الغرض
ترقية الت aggregations المؤهلة من `v_crisis_candidates` إلى جدول `crisis_events` الواقعي، بحيث تظهر أزمات الخدمة في لوحة القيادة (`v_public_crisis_cards`) وتعمل مؤشرات المراقبة.

هذا الدليل يغطي طريقتين للتشغيل دون منح `EXECUTE` لل rôle `anon`:
1. **pg_cron** — جدولة تلقائية داخل Supabase
2. **GitHub Actions / مشرّف النظام** — جدولة خارجية

---

## المتطلبات الأساسية
- صلاحيات `superuser` أو rôle具有权限 pgsqladmin
- تم تطبيقMigration `0001_initial_schema.sql` -> `0002_h3_audit_crisis_sla.sql` -> `0003_crisis_promotion.sql`
- optional: تم تمديد `pg_cron` في Supabase، وإلا ستستخدم GitHub Actions

---

## الخطوة 1: التشغيل المجدول عبر `pg_cron` (Inside Supabase SQL Editor)

إذا كان تمديد `pg_cron` مُنشأ في مشروعك:

```sql
-- جدولة العملية لتشغيل كل 15 دقيقة
SELECT cron.unschedule('dar-el-salam-crisis-promotion');

SELECT cron.schedule(
  'dar-el-salam-crisis-promotion',
  '*/15 * * * *',           -- كل 15 دقيقة
  $$ SELECT promote_crisis_candidates(); $$);

-- للتحقق من الجدولة
SELECT * FROM cron.job WHERE job_name = 'dar-el-salam-crisis-promotion';
```

**ملاحظة**: الدالة `promote_crisis_candidates()` مُحددة بـ `SECURITY DEFINER` وبـ `search_path = public`، وتقوم بـ `REVOKE EXECUTE FROM PUBLIC/anon/authenticated` تلقائياً (انظر نهاية `0003_crisis_promotion.sql`). هذا يعني أن `pg_cron` (الذي يعمل ك-role مالك الجدول) هو ما ينفذ الترقية، ولا يمكن للمستخدمين العامين invocation.

---

## الخطوة 2: التشغيل اليدوي/الدوري عبر GitHub Actions أو مشرّف النظام

### خيار أ: GitHub Actions (`.github/workflows/crisis-promotion.yml`)

يمكنك إضافة workflow جديد يقوم بتشغيل الدالة دورياً:

```yaml
name: Crisis Promotion

on:
  schedule:
    # كل 15 دقيقة
    - cron: '*/15 * * * *'
  workflow_dispatch:  # سماح للمشغل يدوياً

jobs:
  promote-crisis:
    runs-on: ubuntu-latest
    steps:
      - name: Supabase CLI login
        run: supabase login --access-token ${{ secrets.SUPABASE_ACCESS_TOKEN }}

      - name: Run crisis promotion
        run: supabase db exec --file /dev/stdin <<'EOF'
SELECT promote_crisis_candidates();
EOF

      - name: Verify promotion
        run: supabase db exec --file /dev/stdin <<'EOF'
SELECT * FROM crisis_events ORDER BY activated_at DESC LIMIT 5;
EOF
```

**لا يتطلب** هذا الأسلوب إذن `EXECUTE` للـ `anon`، لأن workflow يعمل بمفتاح الخدمة (`service_role`) المماثل لـ `postgres`.

---

### خيار ب: مشرّف النظام (System Operator)

تعيين دور مخصص والمسؤول يدوياً:

```sql
-- تعيينrole للمشغل (بصلاحيات محدودة)
CREATE ROLE IF NOT EXISTS crisis_operator;
GRANT crisis_operator TO some_service_user;

-- تمنح إذن التنفيذ للدالة للمشغل فقط
GRANT EXECUTE ON FUNCTION promote_crisis_candidates() TO crisis_operator;

-- العملية يدوياً:
SELECT promote_crisis_candidates();
```

**التحقق بعد التشغيل**:
```sql
SELECT status, COUNT(*) AS cnt
FROM crisis_events
GROUP BY status ORDER BY status;
```

---

## التحقق من النجاح

بعد التشغيل (تلقائي أو يدوي)، تأكد من:

1. **بطاقات الأزمة متاحة**:
   ```sql
   SELECT * FROM v_public_crisis_cards LIMIT 5;
   ```

2. **カウンترات التحديث**:
   ```sql
   SELECT id, reports_2h, distinct_reporters_2h, last_update_at
   FROM crisis_events
   ORDER BY activated_at DESC;
   ```

3. **الأزمات المحتوية تلقائياً** (التلك التي توقفت عن التأهل لأكثر من 6 ساعات):
   ```sql
   SELECT id, status, activated_at, last_update_at
   FROM crisis_events
   WHERE status = 'contained';
   ```

---

## ملخص الخطوتَين

| الطريقة | التكرار | الحاجة لإذن EXECUTE للـ anon | الملف / الكود |
|----------|----------|-----------------------------|--------------|
| **pg_cron** | كل 15 دقيقة (تلقائي) | لا (داخل Supabase من قبل role الجدول) | `SELECT cron.schedule(...)` |
| **GitHub Actions** | حسب الجدول (قابل للتعديل) | لا (يفتح `service_role`) | `.github/workflows/crisis-promotion.yml` |
| **مشرّف النظام** | يدوي أو عبر مهمة Cron خارجية | yes (role مخصص) | `SELECT promote_crisis_candidates();` |

---
*دليل التشغيل موافق لـ `backend/supabase/0003_crisis_promotion.sql` و `backend/supabase/verify_deployment.sql`*
