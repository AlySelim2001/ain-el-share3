# مراجعة مهندس البيانات الأول — مخطط قاعدة بيانات بلاغات دار السلام
**المهمة:** task_04 (مراجعة task_03 / مخرج برومبت DB)  
**المرجع:** `00_context/master_rules.md`، `DEPENDENCIES_AND_LICENSES.md`، `outputs/03_db_schema_prompt.md`  
**النطاق:** كهرباء، مياه، غاز، صرف صحي — حي دار السلام (مع قابلية التعميم عبر `tenant_id`).  
**مكدس مرجعي:** PostgreSQL 16+ / PostGIS (خادم) + SQLite/Drift (محلي).

> بما أن task_03 سلّم *برومبت تصميم* وليس DDL نهائيًا، هذه المراجعة تُقدّم: (أ) مخطط SQL مرجعي مُحكّم (baseline) يمكن اعتباره "التعريف الحالي المقترح"، (ب) مراجعة مرتبة حسب الأهمية، (ج) إصلاحات DDL/فهارس/استعلامات مجمّعة جاهزة.

---

## الافتراضات المعلنة
- `k_anonymity = 3` (معامل قابل للضبط في جدول إعدادات).
- الزمن يُخزن `timestamptz` (UTC) ويُعرض Africa/Cairo.
- `affected_households` تقديري (INTEGER NULL)، `safety_risk_level` من 1 إلى 4.
- "مدة المشكلة" = من `first_observed_at` (أو `created_at_device` إن غابت) حتى `resolved_at` أو الآن.
- Offline-First: كل سجل يحمل `client_generated_id UUID` + `sync_state` + `idempotency`.
- لا يُعرض للعامة أي صف بلاغ فردي؛ فقط Views/MatViews مجمعة مع فلتر k.

---

## 1) أولاً — المشكلات التي تؤثر في صحة البيانات (الأعلى أهمية)

| # | المشكلة | الأثر | الإصلاح (SQL/تصميم) |
|---|---|---|---|
| C1 | غياب مفتاح أساسي عميل (UUID) في `reports` | تعارض مزامنة/تكرار إدراج عند إعادة الإرسال Offline | `client_generated_id UUID NOT NULL DEFAULT gen_random_uuid()` + `UNIQUE(tenant_id, client_generated_id)` |
| C2 | تخزين `street` كنص حر داخل البلاغ | تباين كتابي ("عزبة جبريل"/"عزبه جبريل") يكسر التجميع والربط الجغرافي | جدول `streets(street_id PK)` وFK `reports.street_id`؛ النص الحر فقط `landmark_note` |
| C3 | عدم وجود FK صريح للقطاع/الخدمة/الجهة | بلاغات يتيمة أو خدمة غير معرفة؛ تقارير خاطئة | FKs: `sector_id→sectors`, `service_id→services`, `authority_id→authorities` مع `ON UPDATE RESTRICT` |
| C4 | `status` كنص حر | حالات غير منضبطة ("تم الحل" vs "resolved") | `report_status` ENUM أو جدول lookup + CHECK |
| C5 | إمكانية إدراج موقع خارج حدود دار السلام بدون وسم | كسر النطاق الإداري | `boundary_confidence NUMERIC(3,2)` + `needs_boundary_review BOOLEAN` + تحقق تطبيق/Trigger ضد Polygon القطاع |
| C6 | تخزين PII مع البلاغ | انتهاك خصوصية/تسريب | فصل `reporter_profiles` (مشفر/RLS)؛ البلاغ يحمل `reporter_pseudonym UUID` فقط |
| C7 | عدم منع تكرار منطقي للبلاغ نفسه (نفس العميل/نفس الحادث) | تضخيم أعداد ومؤشرات | مفتاح idempotency + `dedupe_hash` + قاعدة دمج في `duplicate_of_report_id` |
| C8 | `priority` يُخزن كحقل يدوي بلا مصدر حقيقة | عدم اتساق (عاجل محفوظ بينما المعايير تقول منخفض) | حساب عبر دالة `compute_priority()` + تخزين `priority_score` و`priority_level` كقيمة مشتقة مُحدّثة بمعاملة ذرية أو Generated/Trigger مع جدول أوزان |
| C9 | حذف سجل الحالة يفقد الأثر التدقيقي | لا يمكن تتبع من غيّر الحالة | جدول `report_status_events` append-only + منع UPDATE/DELETE بـ RLS/سياسة |
| C10 | التجميع قد يُظهر مجموعات صغيرة (k<3) | إعادة تعريف المبلغ | Views مجمعة فقط + شرط `HAVING COUNT(DISTINCT reporter_pseudonym) >= k` + دمج fallback |

### مخطط SQL مرجعي مُحكّم (Baseline DDL)

```sql
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS h3; -- إن توفر؛ وإلا تخزين h3_cell كنص

-- Lookup / reference
CREATE TABLE tenants (
  tenant_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE, -- dar_el_salam
  name_ar TEXT NOT NULL
);

CREATE TABLE sectors (
  sector_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  code TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  geom geometry(MultiPolygon,4326) NOT NULL,
  UNIQUE (tenant_id, code)
);

CREATE TABLE streets (
  street_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  sector_id UUID NOT NULL REFERENCES sectors(sector_id),
  name_ar TEXT NOT NULL,
  normalized_name TEXT NOT NULL,
  street_type TEXT NOT NULL CHECK (street_type IN ('axis','main_street','side_street','alley')),
  geom geometry(LineString,4326),
  UNIQUE (tenant_id, normalized_name, sector_id)
);

CREATE TABLE services (
  service_id SMALLINT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE CHECK (code IN ('electricity','water','gas','sewage')),
  name_ar TEXT NOT NULL
);

CREATE TABLE authorities (
  authority_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  name_ar TEXT NOT NULL,
  hotline TEXT,
  escalation_contact TEXT
);

CREATE TABLE reporter_profiles ( -- PII isolated, encrypted at app layer where possible
  reporter_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  reporter_pseudonym UUID NOT NULL DEFAULT gen_random_uuid(),
  phone_encrypted BYTEA, -- nullable
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, reporter_pseudonym)
);

DO $$ BEGIN
  CREATE TYPE report_status AS ENUM (
    'draft','received','under_review','referred','in_progress','resolved','closed','rejected','duplicate'
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE reports (
  report_id UUID PRIMARY KEY DEFAULT gen_random_uuid(), -- server id
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  client_generated_id UUID NOT NULL, -- from device (UUIDv7 recommended)
  reporter_id UUID REFERENCES reporter_profiles(reporter_id),
  reporter_pseudonym UUID NOT NULL, -- denormalized for aggregate/privacy joins
  sector_id UUID NOT NULL REFERENCES sectors(sector_id),
  street_id UUID REFERENCES streets(street_id),
  service_id SMALLINT NOT NULL REFERENCES services(service_id),
  authority_id UUID REFERENCES authorities(authority_id),
  status report_status NOT NULL DEFAULT 'received',
  created_at_device TIMESTAMPTZ NOT NULL,
  first_observed_at TIMESTAMPTZ,
  received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  synced_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ,
  affected_households INTEGER CHECK (affected_households IS NULL OR affected_households BETWEEN 0 AND 5000),
  safety_risk_level SMALLINT NOT NULL CHECK (safety_risk_level BETWEEN 1 AND 4),
  -- 1=منخفض,2=متوسط,3=مرتفع,4=خطر داهم
  problem_duration_minutes INTEGER GENERATED ALWAYS AS (
    GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(resolved_at, now()) - COALESCE(first_observed_at, created_at_device))) / 60)::INT
  ) STORED,
  location_point geometry(Point,4326),
  location_source TEXT NOT NULL DEFAULT 'manual' CHECK (location_source IN ('gps','manual','landmark')),
  boundary_confidence NUMERIC(3,2) CHECK (boundary_confidence IS NULL OR boundary_confidence BETWEEN 0 AND 1),
  needs_boundary_review BOOLEAN NOT NULL DEFAULT false,
  h3_cell_r8 TEXT, -- spatial aggregation key (no exact address shown publicly)
  description_note TEXT, -- limited length in app; never public
  duplicate_of_report_id UUID REFERENCES reports(report_id),
  dedupe_hash TEXT, -- hash of normalized(service,street,round(time),geo_cell)
  priority_score NUMERIC(5,2),
  priority_level TEXT CHECK (priority_level IN ('low','medium','urgent')),
  priority_version TEXT NOT NULL DEFAULT 'v1',
  sync_state TEXT NOT NULL DEFAULT 'synced' CHECK (sync_state IN ('pending','synced','conflict')),
  source_channel TEXT NOT NULL DEFAULT 'mobile' CHECK (source_channel IN ('mobile','pwa','admin')),
  CONSTRAINT uq_report_client UNIQUE (tenant_id, client_generated_id),
  CONSTRAINT ck_resolved_after_created CHECK (resolved_at IS NULL OR resolved_at >= created_at_device),
  CONSTRAINT ck_duplicate_ref CHECK (duplicate_of_report_id IS NULL OR duplicate_of_report_id <> report_id)
);

CREATE TABLE report_status_events (
  event_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id UUID NOT NULL REFERENCES reports(report_id),
  from_status report_status,
  to_status report_status NOT NULL,
  actor_role TEXT NOT NULL CHECK (actor_role IN ('system','citizen','moderator','authority','admin')),
  actor_ref UUID, -- pseudonymous/internal
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  prev_hash TEXT,
  event_hash TEXT
);

CREATE TABLE priority_rules (
  rule_version TEXT PRIMARY KEY,
  is_active BOOLEAN NOT NULL DEFAULT true,
  w_households NUMERIC(4,3) NOT NULL DEFAULT 0.350,
  w_safety NUMERIC(4,3) NOT NULL DEFAULT 0.400,
  w_duration NUMERIC(4,3) NOT NULL DEFAULT 0.250,
  urgent_threshold NUMERIC(5,2) NOT NULL DEFAULT 70.00,
  medium_threshold NUMERIC(5,2) NOT NULL DEFAULT 40.00,
  safety_override_level SMALLINT NOT NULL DEFAULT 4,
  k_anonymity SMALLINT NOT NULL DEFAULT 3,
  CHECK (w_households + w_safety + w_duration = 1.000)
);
INSERT INTO priority_rules(rule_version) VALUES ('v1') ON CONFLICT DO NOTHING;
```

### وظيفة حساب الأولوية (منطق قابل للتعديل)

```sql
CREATE OR REPLACE FUNCTION compute_priority(
  p_affected_households INTEGER,
  p_safety_risk_level SMALLINT,
  p_problem_duration_minutes INTEGER,
  p_rule_version TEXT DEFAULT 'v1'
) RETURNS TABLE(priority_score NUMERIC(5,2), priority_level TEXT) LANGUAGE plpgsql STABLE AS $$
DECLARE
  r priority_rules%ROWTYPE;
  hh_score NUMERIC;
  safety_score NUMERIC;
  duration_score NUMERIC;
  score NUMERIC;
BEGIN
  SELECT * INTO r FROM priority_rules WHERE rule_version = p_rule_version;
  IF NOT FOUND THEN
    SELECT * INTO r FROM priority_rules WHERE is_active = true ORDER BY rule_version DESC LIMIT 1;
  END IF;

  hh_score := CASE
    WHEN p_affected_households IS NULL THEN 30
    WHEN p_affected_households <= 2 THEN 10
    WHEN p_affected_households <= 10 THEN 35
    WHEN p_affected_households <= 30 THEN 65
    WHEN p_affected_households <= 100 THEN 85
    ELSE 100 END;

  safety_score := CASE p_safety_risk_level
    WHEN 1 THEN 10 WHEN 2 THEN 40 WHEN 3 THEN 75 WHEN 4 THEN 100
    ELSE 25 END;

  duration_score := CASE
    WHEN p_problem_duration_minutes IS NULL THEN 20
    WHEN p_problem_duration_minutes <= 60 THEN 10      -- <=1h
    WHEN p_problem_duration_minutes <= 360 THEN 25     -- <=6h
    WHEN p_problem_duration_minutes <= 1440 THEN 45    -- <=24h
    WHEN p_problem_duration_minutes <= 4320 THEN 70    -- <=72h
    ELSE 100 END;                                        -- >72h

  score := (hh_score * r.w_households) + (safety_score * r.w_safety) + (duration_score * r.w_duration);

  priority_level := CASE
    WHEN p_safety_risk_level >= r.safety_override_level THEN 'urgent' -- override خطر داهم
    WHEN score >= r.urgent_threshold THEN 'urgent'
    WHEN score >= r.medium_threshold THEN 'medium'
    ELSE 'low' END;

  priority_score := ROUND(score, 2);
  RETURN NEXT;
END;
$$;
```

**أمثلة حسابية (v1):**
- كهرباء، 80 أسرة، خطورة 3، مدة 48 ساعة (2880د): score = 85*0.35 + 75*0.40 + 70*0.25 = 29.75 + 30 + 17.5 = **77.25 → عاجل**.
- مياه، 8 أسر، خطورة 2، مدة 5 ساعات (300د): score = 35*0.35 + 40*0.40 + 25*0.25 = 12.25 + 16 + 6.25 = **34.5 → منخفض** (أو متوسط حسب ضبط العتبة؛ هنا تحت 40).
- غاز، 5 أسر، خطورة 4 (خطر داهم)، مدة 20 دقيقة: score خام منخفض نسبيًا لكن **override = عاجل**.

---

## 2) التطبيع (1NF / 2NF / 3NF)

| المخالفة | الشكل | الأثر | التعديل |
|---|---|---|---|
| عناوين/أسماء شوارع نصية مكررة في `reports` | 1NF/3NF | شذوذ تحديث وتضارب تجميع | استخراج `streets`, `sectors`, `services`, `authorities` |
| تخزين `priority_label` بدون اعتماد على مفاتيح المعايير فقط | 3NF (اعتماد على غير المفتاح بشكل غير مضبوط) | تناقض مع `safety_risk_level/duration` | جعلها مشتقة من دالة/Trigger + تخزين `priority_version` |
| PII داخل جدول البلاغات | 3NF/تصميم خصوصية | توسيع سطح التسريب | فصل `reporter_profiles` |
| حقل `problem_duration` مخزن يدويًا مع `created_at/resolved_at` | اشتقاق قابل للتناقض | قيم سالبة/مختلفة | عمود GENERATED STORED أو حساب في View |
| تعدد أرقام/أحداث حالة في أعمدة | 1NF | فقد تاريخ الحالات | جدول `report_status_events` |
| إحداثي دقيق + عنوان نصي معًا للعامة | خصوصية/نمذجة | إعادة تعريف | الإحداثي الخام مقيد؛ العام يرى `h3_cell`/street aggregate |

**أثر على الاستعلامات:** التطبيع يزيد JOINs لكنه يجعل التجميع صحيحًا؛ يُعوّض بالفهارس وMatViews.

---

## 3) الفهارس المقترحة (للتجميع حسب شارع/فترة/خدمة)

```sql
-- مفاتيح وصول أساسية
CREATE INDEX ix_reports_tenant_created ON reports (tenant_id, received_at DESC);
CREATE INDEX ix_reports_street_period ON reports (tenant_id, street_id, received_at DESC)
  WHERE duplicate_of_report_id IS NULL;
CREATE INDEX ix_reports_sector_service_period ON reports (tenant_id, sector_id, service_id, received_at DESC)
  WHERE duplicate_of_report_id IS NULL;
CREATE INDEX ix_reports_service_period ON reports (tenant_id, service_id, received_at DESC)
  WHERE duplicate_of_report_id IS NULL;
CREATE INDEX ix_reports_status_priority ON reports (tenant_id, status, priority_level, received_at DESC);
CREATE INDEX ix_reports_h3_period ON reports (tenant_id, h3_cell_r8, received_at DESC)
  WHERE duplicate_of_report_id IS NULL;
CREATE INDEX ix_reports_dedupe ON reports (tenant_id, dedupe_hash) WHERE dedupe_hash IS NOT NULL;
CREATE INDEX ix_events_report_time ON report_status_events (report_id, created_at DESC);

-- PostGIS
CREATE INDEX gix_sectors_geom ON sectors USING GIST (geom);
CREATE INDEX gix_streets_geom ON streets USING GIST (geom);
CREATE INDEX gix_reports_point ON reports USING GIST (location_point);
```

**سبب الاختيار:**
- `tenant_id` أولاً لدعم التعددية المستقبلية وعزل البيانات.
- أعمدة التجميع (street/sector/service) قبل الفترة لدعم GROUP BY وrange scan على الوقت.
- `partial index WHERE duplicate_of_report_id IS NULL` يستبعد المكررات من مسار التقارير.
- فهرس الحالة/الأولوية للوحة التشغيل.
- GiST للهندسات فقط (احتواء النقطة داخل القطاع، خرائط).

---

## 4) استعلامات SQL نموذجية للتقارير (مجمّعة فقط + k-anonymity)

> جميع الاستعلامات أدناه **لا تُعيد أي report_id** وتُخفي المجموعات الصغيرة (`< k`).

### 4.1 أعداد البلاغات حسب الشارع والشهر ونوع الخدمة (مع إخفاء المجموعات الصغيرة)
```sql
WITH params AS (
  SELECT 3::int AS k, DATE '2026-01-01' AS from_d, DATE '2026-04-01' AS to_d
)
SELECT
  s.name_ar AS street_name,
  sv.name_ar AS service_name,
  date_trunc('month', r.received_at)::date AS month_bucket,
  COUNT(*) AS reports_count,
  COUNT(DISTINCT r.reporter_pseudonym) AS distinct_reporters,
  ROUND(AVG(r.affected_households)::numeric, 1) AS avg_affected_households,
  ROUND(AVG(r.problem_duration_minutes) / 60.0, 1) AS avg_problem_duration_hours,
  MODE() WITHIN GROUP (ORDER BY r.priority_level) AS dominant_priority
FROM reports r
JOIN streets s ON s.street_id = r.street_id
JOIN services sv ON sv.service_id = r.service_id
JOIN params p ON true
WHERE r.tenant_id = '00000000-0000-0000-0000-000000000001'::uuid
  AND r.received_at >= p.from_d AND r.received_at < p.to_d
  AND r.duplicate_of_report_id IS NULL
  AND r.status NOT IN ('draft','rejected')
GROUP BY s.name_ar, sv.name_ar, date_trunc('month', r.received_at)
HAVING COUNT(DISTINCT r.reporter_pseudonym) >= (SELECT k FROM params)
   AND COUNT(*) >= (SELECT k FROM params)
ORDER BY month_bucket DESC, reports_count DESC;
```

### 4.2 تجميع حسب الفترة ونوع الخدمة (للحي/قطاع) — آمن للعامة
```sql
WITH params AS (SELECT 3::int AS k)
SELECT
  sec.name_ar AS sector_name,
  sv.code AS service_code,
  date_trunc('week', r.received_at)::date AS week_bucket,
  COUNT(*) AS reports_count,
  SUM(CASE WHEN r.priority_level = 'urgent' THEN 1 ELSE 0 END) AS urgent_count,
  ROUND(AVG(r.affected_households)::numeric, 1) AS avg_affected_households,
  ROUND(AVG(r.problem_duration_minutes)/60.0, 1) AS avg_duration_hours
FROM reports r
JOIN sectors sec ON sec.sector_id = r.sector_id
JOIN services sv ON sv.service_id = r.service_id
WHERE r.duplicate_of_report_id IS NULL
  AND r.status NOT IN ('draft','rejected')
GROUP BY sec.name_ar, sv.code, date_trunc('week', r.received_at)
HAVING COUNT(DISTINCT r.reporter_pseudonym) >= (SELECT k FROM params)
ORDER BY week_bucket DESC, urgent_count DESC;
```

### 4.3 ملخص مستوى الأولوية حسب نوع الخدمة (شهري)
```sql
WITH params AS (SELECT 3::int AS k)
SELECT
  sv.name_ar AS service_name,
  to_char(date_trunc('month', r.received_at), 'YYYY-MM') AS month,
  r.priority_level,
  COUNT(*) AS reports_count,
  ROUND(AVG(r.affected_households)::numeric, 1) AS avg_affected_households,
  ROUND(AVG(r.problem_duration_minutes)/60.0, 1) AS avg_duration_hours
FROM reports r
JOIN services sv ON sv.service_id = r.service_id
WHERE r.duplicate_of_report_id IS NULL
GROUP BY sv.name_ar, date_trunc('month', r.received_at), r.priority_level
HAVING COUNT(DISTINCT r.reporter_pseudonym) >= (SELECT k FROM params)
ORDER BY month DESC, sv.name_ar, r.priority_level;
```

### 4.4 التعامل مع المجموعات الصغيرة جدًا (دمج fallback)
```sql
-- إذا فشلت مجموعة شارع/أسبوع في k-anonymity، نُعيد التجميع على مستوى القطاع/شهر
WITH params AS (SELECT 3::int AS k),
street_week AS (
  SELECT r.sector_id, r.street_id, r.service_id, date_trunc('week', r.received_at) bucket,
         COUNT(*) c, COUNT(DISTINCT r.reporter_pseudonym) dr
  FROM reports r
  WHERE r.duplicate_of_report_id IS NULL
  GROUP BY 1,2,3,4
)
SELECT sec.name_ar AS sector_name, sv.name_ar AS service_name,
       date_trunc('month', r.received_at)::date AS month_bucket,
       COUNT(*) AS reports_count,
       'rolled_up_from_small_groups'::text AS privacy_note
FROM reports r
JOIN street_week sw ON sw.street_id = r.street_id AND sw.service_id = r.service_id
JOIN sectors sec ON sec.sector_id = r.sector_id
JOIN services sv ON sv.service_id = r.service_id
JOIN params p ON true
WHERE sw.dr < p.k
GROUP BY sec.name_ar, sv.name_ar, date_trunc('month', r.received_at)
HAVING COUNT(DISTINCT r.reporter_pseudonym) >= (SELECT k FROM params);
```

---

## 5) تحسين الأداء مع حماية البيانات

1. **MatViews للتقارير العامة (مُجدولة):**
```sql
CREATE MATERIALIZED VIEW mv_public_reports_sector_service_month AS
SELECT
  r.tenant_id, r.sector_id, r.service_id,
  date_trunc('month', r.received_at) AS month_bucket,
  COUNT(*) AS reports_count,
  COUNT(DISTINCT r.reporter_pseudonym) AS distinct_reporters,
  ROUND(AVG(r.affected_households)::numeric,1) AS avg_affected_households,
  ROUND(AVG(r.problem_duration_minutes)/60.0,1) AS avg_duration_hours,
  SUM(CASE WHEN r.priority_level='urgent' THEN 1 ELSE 0 END) AS urgent_count
FROM reports r
WHERE r.duplicate_of_report_id IS NULL AND r.status NOT IN ('draft','rejected')
GROUP BY 1,2,3,4;

CREATE UNIQUE INDEX ux_mv_pub_sector_service_month
ON mv_public_reports_sector_service_month (tenant_id, sector_id, service_id, month_bucket);

-- عرض عام آمن (يفرض k)
CREATE VIEW v_public_sector_service_month_safe AS
SELECT sector_id, service_id, month_bucket, reports_count, avg_affected_households, avg_duration_hours, urgent_count
FROM mv_public_reports_sector_service_month
WHERE distinct_reporters >= 3 AND reports_count >= 3;
```
تحديث: `REFRESH MATERIALIZED VIEW CONCURRENTLY ...` عبر Cron (GitHub Actions/pg_cron) بعد ساعات الذروة.

2. **تخزين مؤقت:** Redis/Cloudflare KV اختياري للـ API العامة؛ TTL 15–60 دقيقة. لا كاش لسجلات فردية.
3. **التقسيم (Partitioning):** عندما يكبر الحجم، `PARTITION BY RANGE (received_at)` شهريًا/ربع سنوي.
4. **فصل القراءة:** تقارير BI تقرأ من replica أو MatViews؛ الكتابة تبقى على الأساسي.
5. **RLS (حماية على مستوى الصف):**
```sql
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;
-- مثال: القارئ العام لا يرى جدول reports مباشرة (لا سياسة SELECT)، فقط VIEW آمن.
CREATE POLICY reports_admin_all ON reports FOR ALL
  USING (current_setting('app.role', true) = 'admin');
CREATE POLICY reports_dispatcher_sector ON reports FOR SELECT
  USING (current_setting('app.role', true) = 'dispatcher'
     AND sector_id::text = current_setting('app.sector_id', true));
```
6. **إخفاء الموقع الدقيق:** عمود `location_point` لا يظهر في أي View عام؛ العام يستخدم `h3_cell_r8` أو اسم شارع/قطاع مع k.

---

## 6) حالات الحافة والمعالجة

| الحالة | المعالجة |
|---|---|
| بدون GPS | `location_source='manual'/'landmark'`, `location_point NULL`, يتطلب `street_id` أو `sector_id` |
| شارع غير معروف | ربط بقطاع + `street_id NULL` + `landmark_note`؛ يُحل لاحقًا بجدول أسماء بديلة |
| بلاغ مكرر | `duplicate_of_report_id` يشير للبلاغ المرجعي؛ لا يدخل التجميع |
| عدد الأسر غير معروف | `NULL` → دالة الأولوية تعطي `hh_score=30` (محايد) |
| مدة غير مؤكدة | استخدام `created_at_device` كحد أدنى؛ لا قيم سالبة (CHECK/GENERATED) |
| تعارض مزامنة | `UNIQUE(tenant_id,client_generated_id)` + idempotent upsert + `sync_state='conflict'` للمراجعة |
| مجموعة < k | إخفاء أو roll-up لمستوى أعلى (قطاع/شهر) |
| خارج حدود دار السلام | `needs_boundary_review=true` + منع احتسابها في مجمعات دار السلام حتى المراجعة |

---

## 7) خطة تحقق سريعة (قبل الإنتاج)
- اختبارات SQL: إدراج مكرر client_generated_id (يجب أن يفشل/يُدمج).
- اختبار k-anonymity: مجموعة فيها 2 مُبلّغين يجب ألا تظهر في الـ View العام.
- اختبار أولوية: حالة خطر داهم تعطي `urgent` حتى لو score منخفض.
- `EXPLAIN ANALYZE` لاستعلامات التجميع الشهرية على 100k صف.
- مراجعة RLS بأدوار dispatcher/public/admin.
- فحص نسخ احتياطي واستعادة (`pg_dump`) + تصدير Parquet للمجاميع فقط.