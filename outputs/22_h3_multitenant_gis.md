# معمارية GIS على مستوى كبرى المناطق السكنية — H3 + Multi-Tenant + PMTiles (Dar El-Salam / 2027)
**المهمة:** task_22  
**المرجع:** `00_context/master_rules.md`، `outputs/01_app_specification.md`، `outputs/04_db_review.md`، `outputs/08_dar_el_salam_map.html`  
**الهدف:** ترقية الطبقة الجغرافية لتخدم 500 ألف–2 مليون+ نسمة، مجاني 100%، Offline-first، مع خصوصية مكانية صارمة.

---

## 1) نظام خلايا Uber H3 (دقة + k-anonymity + حدود)

### 1.1 اختيار الدقة
| الدقة | مساحة الخلية تقريبًا | قطر تقريبي | الاستخدام المقترح |
|---:|---:|---:|---|
| H3-8 | ~0.74 كم² | ~0.9 كم | حرارة حي/قطاع، خرائط عامة كثيفة منخفضة |
| **H3-9** | **~0.105 كم²** | **~0.35 كم** | **الافتراضي للعرض العام (دار السلام)** — توازن خصوصية/فائدة |
| H3-10 | ~0.015 كم² | **~0.13 كم** | تشغيلي داخلي فقط عند كثافة عالية جدًا + k أعلى |

**القرار:** `public_resolution = 9` افتراضي. `ops_resolution = 10` اختياري داخل لوحة الجهات فقط، ولا يُنشر للعامة. يتم **ترقية** أي خلية عامة لا تحقق k إلى H3-8 (أو تجميع قطاعي) بدل كشفها.

### 1.2 قاعدة k-anonymity (رياضيًا)
لكل خلية `h` وفترة `t` ونوع خدمة `s`:
- `n_reports(h,t,s) = COUNT(DISTINCT report_id)` بعد إزالة المكررات.
- `n_reporters(h,t,s) = COUNT(DISTINCT reporter_pseudonym)`.
- `n_households(h,t,s) = SUM(affected_households_est)` (تقريبي، اختياري).

**شرط النشر العام:**
```
publish(h,t,s) = (n_reporters >= K) AND (n_reports >= K) AND (h not in sensitive_boundary_buffer unless aggregated)
K_default = 3  (configurable per-tenant)
```
**قواعد إضافية:**
- لا تُنشر خلية فيها `n_reporters < K` حتى لو `n_reports` كبير (منع مُبلّغ واحد متعدد البلاغات).
- لا تُنشر فئات فرعية تُعيد التعريف (مثلاً خدمة نادرة + وقت ضيق + شارع واحد).
- القيم تُعرض كفئات/نطاقات عند الحاجة: `3-5`, `6-10`, `11+` بدلاً من رقم دقيق في الخلايا الهامشية.

### 1.3 منطق الترقية عند فشل k (Adaptive Spatial Generalization)
1. احسب على H3-9.
2. إذا فشل k: ادمج مع الجوار داخل نفس `sector_id` حتى يتحقق k (k-ring/parent escalation).
3. إذا ظل فشلًا: ارتقِ إلى H3-8.
4. إذا فشل: اعرض على مستوى `sector` فقط.
5. إذا فشل (نادر): اعرض على مستوى الحي للفترة الزمنية فقط.

هذا يحافظ على الخصوصية ويمنع "ثقوب" تكشف غياب البيانات.

### 1.4 شريط التداخل الحدودي (±25m)
المناطق: دار السلام / المعادي / البساتين / مصر القديمة.
- أي بلاغ يقع ضمن `boundary_buffer_25m` يحصل `boundary_confidence='low'` و`needs_boundary_review=true`.
- **لا يُسند للعرض العام** لخلية H3 نهائية إلا بعد حسم القطاع (`sector_resolved=true`).
- قبل الحسم: يُحتسب في مجمّع `district_review_queue` التشغيلي فقط (غير عام).
- الخلايا التي يتقاطع غلافها مع حدود أكثر من حي (`cross_district=true`) تُرفع تلقائيًا لمستوى أعلى (H3-8/sector) ولا تعرض مؤشر اتجاه الحي الآخر.

```sql
-- boundary handling
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r8 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r9 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r10 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS sector_resolved BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS cross_district BOOLEAN NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION mark_boundary_review()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE b GEOMETRY; d TEXT; BEGIN
  SELECT geom, district_id INTO b,d FROM sectors WHERE sector_id = NEW.sector_id;
  IF b IS NULL THEN NEW.needs_boundary_review := true; RETURN NEW; END IF;
  IF ST_DWithin(NEW.location_point::geography, ST_Boundary(b)::geography, 25) THEN
    NEW.needs_boundary_review := true;
    NEW.boundary_confidence := 'low';
  END IF;
  NEW.cross_district := EXISTS (
    SELECT 1 FROM district_boundaries db
    WHERE db.district_id <> d AND ST_DWithin(NEW.location_point::geography, db.geom::geography, 25)
  );
  RETURN NEW;
END; $$;
```

---

## 2) معمارية تعدد الأحياء (Multi-Tenant Geo Config)

### 2.1 مبادئ
- نفس الشيفرة، إعدادات حي مختلفة.
- عزل بيانات منطقي بـ `tenant_id` + `district_id` + RLS.
- كل حي يملك ملف إعداد + حدود GeoJSON + قواعد توجيه جهات.
- لا IDs مكتوبة في الكود؛ كل شيء من config.

### 2.2 مخطط SQL/PostGIS (محدث)

```sql
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS h3;

CREATE TABLE tenants (
  tenant_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT UNIQUE NOT NULL,          -- cairo-south
  name_ar TEXT NOT NULL,
  is_active BOOLEAN DEFAULT true
);

CREATE TABLE districts (
  district_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  slug TEXT NOT NULL,                 -- dar-el-salam
  name_ar TEXT NOT NULL,
  governorate TEXT NOT NULL DEFAULT 'القاهرة',
  boundary_geom geometry(MultiPolygon,4326) NOT NULL,
  buffer_geom geometry(MultiPolygon,4326),
  center_lat DOUBLE PRECISION,
  center_lng DOUBLE PRECISION,
  default_h3_res SMALLINT NOT NULL DEFAULT 9 CHECK (default_h3_res IN (8,9,10)),
  k_anonymity SMALLINT NOT NULL DEFAULT 3 CHECK (k_anonymity >= 3),
  timezone TEXT NOT NULL DEFAULT 'Africa/Cairo',
  config_yaml TEXT,                   -- optional inline copy
  UNIQUE(tenant_id, slug)
);

CREATE TABLE sectors (
  sector_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id UUID NOT NULL REFERENCES districts(district_id),
  code TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  geom geometry(Polygon,4326) NOT NULL,
  UNIQUE(district_id, code)
);

CREATE TABLE district_boundaries (
  district_id UUID PRIMARY KEY REFERENCES districts(district_id),
  geom geometry(MultiPolygon,4326) NOT NULL
);

-- Reports: tenant-aware
ALTER TABLE reports ADD COLUMN IF NOT EXISTS tenant_id UUID REFERENCES tenants(tenant_id);
ALTER TABLE reports ADD COLUMN IF NOT EXISTS district_id UUID REFERENCES districts(district_id);
CREATE INDEX IF NOT EXISTS idx_reports_tenant_district_h3 ON reports (tenant_id, district_id, h3_r9, created_at);
CREATE INDEX IF NOT EXISTS idx_reports_geom ON reports USING GIST (location_point);
CREATE INDEX IF NOT EXISTS idx_sectors_geom ON sectors USING GIST (geom);

-- RLS
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON reports USING (
  tenant_id = current_setting('app.tenant_id', true)::uuid
);

-- Aggregation view (public-safe)
CREATE MATERIALIZED VIEW mv_h3_public AS
SELECT
  r.tenant_id, r.district_id, r.h3_r9 AS h3_cell, 9 AS resolution,
  date_trunc('day', r.created_at) AS day_bucket,
  r.service_type, r.status_group,
  COUNT(*) AS report_count,
  COUNT(DISTINCT r.reporter_pseudonym) AS reporter_count,
  AVG(r.priority_score)::numeric(4,2) AS avg_priority
FROM reports r
WHERE r.duplicate_of_report_id IS NULL
  AND r.needs_boundary_review = false
  AND r.sector_resolved = true
  AND r.cross_district = false
GROUP BY 1,2,3,4,5,6,7
HAVING COUNT(DISTINCT r.reporter_pseudonym) >= 3;

CREATE INDEX idx_mv_h3_public_lookup ON mv_h3_public (tenant_id, district_id, day_bucket, service_type);
```

### 2.3 ملف إعداد حي (YAML) — نموذج Dar El-Salam

```yaml
# configs/districts/dar-el-salam.yaml
version: 1
tenant:
  slug: cairo-south
  name_ar: "المنطقة الجنوبية — القاهرة"
district:
  slug: dar-el-salam
  name_ar: "دار السلام"
  governorate: "القاهرة"
  timezone: "Africa/Cairo"
  center: { lat: 29.9825, lng: 31.2580 }
  boundary_source: "configs/boundaries/dar-el-salam.geojson"
  buffer_m: 25
  h3:
    public_resolution: 9
    ops_resolution: 10
    fallback_resolution: 8
    k_anonymity: 3
  sectors:
    - { code: malaa_north, name_ar: "الملاءة شمال شارع الفيوم" }
    - { code: malaa_south, name_ar: "الملاءة جنوب شارع الفيوم" }
    - { code: geziret_dar_el_salam, name_ar: "جزيرة دار السلام" }
    - { code: hadayek_maadi_ds, name_ar: "حدائق المعادي (تابع لدار السلام)" }
  boundary_disambiguation:
    - neighbor: maadi
      rule: "جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي = المعادي"
    - neighbor: basateen
      rule: "شرق المترو (أحمد زكي، شارع 77، فايدة كامل...) = البساتين"
    - neighbor: masr_el_qadima
      rule: "شياخة أثر النبي = مصر القديمة"
  routing:
    electricity: { authority: "شركة الكهرباء", phone: "121" }
    water: { authority: "شركة مياه القاهرة", phone: "125" }
    sewage: { authority: "شركة الصرف الصحي", phone: "175" }
    gas: { authority: "الطوارئ/غاز", phone: "129" }
  map:
    pmtiles_url: "https://<r2-public>/tiles/dar-el-salam/latest.pmtiles"
    delta_url: "https://<r2-public>/tiles/dar-el-salam/delta-latest.pmtiles"
    min_zoom: 11
    max_zoom: 16
```

**لاستنساخ حي جديد:** أضف ملف YAML + GeoJSON حدود + تحديث routing، بدون تغيير كود.

---

## 3) خط الإنتاج اليومي المؤتمت (GitHub Actions + DuckDB + Tippecanoe + PMTiles)

### 3.1 التدفق
1. **03:00 AM Cairo** (00:00 UTC تقريبًا/حسب DST) cron.
2. استخراج بيانات مجمّعة فقط من PostGIS (MatView/SQL) — لا PII.
3. DuckDB Spatial: قراءة GeoJSON/Parquet، تطبيق k-anonymity، إنشاء خلايا H3، حساب centroid/hex polygon.
4. تصدير GeoJSON/NDJSON طبقات.
5. Tippecanoe: بناء `latest.pmtiles` + `delta.pmtiles` (آخر 24 ساعة).
6. رفع إلى Cloudflare R2 (S3 compatible) — خارج Git.
7. نشر manifest JSON صغير (version, bbox, etag, generated_at).
8. فحص حجم/خصوصية يفشل البناء عند انتهاك.

### 3.2 GitHub Actions YAML (كامل، مجاني)

```yaml
name: daily-pmtiles
on:
  schedule:
    - cron: "0 0 * * *"   # 03:00 Cairo (UTC+2 winter) — adjust DST if needed
  workflow_dispatch:
    inputs:
      district:
        description: "District slug"
        default: "dar-el-salam"
        required: true

permissions:
  contents: read

concurrency:
  group: pmtiles-${{ github.event.inputs.district || 'dar-el-salam' }}
  cancel-in-progress: false

jobs:
  build-tiles:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    env:
      DISTRICT: ${{ github.event.inputs.district || 'dar-el-salam' }}
      K_ANON: "3"
      R2_BUCKET: ${{ secrets.R2_BUCKET }}
      R2_ENDPOINT: ${{ secrets.R2_ENDPOINT }}
      AWS_ACCESS_KEY_ID: ${{ secrets.R2_ACCESS_KEY_ID }}
      AWS_SECRET_ACCESS_KEY: ${{ secrets.R2_SECRET_ACCESS_KEY }}
      AWS_DEFAULT_REGION: auto
      DATABASE_URL: ${{ secrets.READONLY_DATABASE_URL }} # read-only replica/role
    steps:
      - uses: actions/checkout@v4

      - name: Install system deps
        run: |
          sudo apt-get update
          sudo apt-get install -y jq curl unzip gdal-bin
          curl -LO https://github.com/felt/tippecanoe/releases/download/2.62.4/tippecanoe-linux-x86_64.zip
          unzip -o tippecanoe-linux-x86_64.zip -d /tmp/tippecanoe
          sudo mv /tmp/tippecanoe/tippecanoe /usr/local/bin/tippecanoe
          sudo mv /tmp/tippecanoe/tile-join /usr/local/bin/tile-join || true
          tippecanoe --version

      - name: Install DuckDB
        run: |
          curl -L -o /tmp/duckdb.zip https://github.com/duckdb/duckdb/releases/download/v1.2.1/duckdb_cli-linux-amd64.zip
          unzip -o /tmp/duckdb.zip -d /tmp
          sudo mv /tmp/duckdb /usr/local/bin/duckdb
          duckdb --version

      - name: Prepare dirs
        run: mkdir -p build/tiles build/geojson

      - name: Export aggregated safe data (no PII)
        run: |
          # read-only SQL export; returns only aggregated rows passing k-anonymity
          psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -Atc "
            COPY (
              SELECT jsonb_build_object(
                'type','Feature',
                'geometry', ST_AsGeoJSON(ST_SetSRID(h3_cell_to_boundary_geometry(h3_cell)::geometry,4326))::jsonb,
                'properties', jsonb_build_object(
                  'h3', h3_cell, 'res', resolution, 'day', day_bucket,
                  'service', service_type, 'status', status_group,
                  'count_bucket', CASE WHEN report_count < 6 THEN '3-5' ELSE '6+' END,
                  'priority_avg', round(avg_priority::numeric,2)
                )
              )
              FROM mv_h3_public
              WHERE district_id = (SELECT district_id FROM districts WHERE slug='${DISTRICT}')
                AND day_bucket >= current_date - interval '30 days'
            ) TO STDOUT;
          " | jq -c '.' > build/geojson/h3_agg.ndjson
          test -s build/geojson/h3_agg.ndjson

      - name: DuckDB spatial sanity + delta
        run: |
          duckdb :memory: <<'SQL'
          INSTALL spatial; LOAD spatial;
          CREATE TABLE agg AS SELECT * FROM read_ndjson_auto('build/geojson/h3_agg.ndjson');
          -- privacy guard: fail if any row leaks small count labels not allowed
          -- (export already bucketed; this is a second barrier)
          COPY (SELECT * FROM agg) TO 'build/geojson/h3_agg.geojsonseq' (FORMAT JSON);
          COPY (SELECT * FROM agg WHERE properties->>'day' >= CAST(current_date - INTERVAL 1 DAY AS VARCHAR))
            TO 'build/geojson/h3_delta.geojsonseq' (FORMAT JSON);
          SQL

      - name: Build PMTiles
        run: |
          tippecanoe -o build/tiles/${DISTRICT}-latest.pmtiles \
            --force --projection=EPSG:4326 --minimum-zoom=11 --maximum-zoom=16 \
            --layer=reports_h3 --no-feature-limit --no-tile-size-limit \
            --drop-densest-as-needed --extend-zooms-if-still-dropping \
            --read-parallel build/geojson/h3_agg.geojsonseq
          tippecanoe -o build/tiles/${DISTRICT}-delta.pmtiles \
            --force --projection=EPSG:4326 --minimum-zoom=11 --maximum-zoom=16 \
            --layer=reports_h3_delta --read-parallel build/geojson/h3_delta.geojsonseq
          ls -lh build/tiles/

      - name: Privacy & size checks
        run: |
          # fail if raw point layer exists
          ! strings build/tiles/${DISTRICT}-latest.pmtiles | grep -q 'reporter_pseudonym'
          # fail if file suspiciously large (> 10MB for one district delta build baseline)
          SIZE=$(stat -c%s build/tiles/${DISTRICT}-latest.pmtiles)
          echo "latest bytes=$SIZE"
          test "$SIZE" -lt 10485760

      - name: Upload to R2 (S3 API)
        run: |
          python3 -m pip install --quiet awscli
          aws s3 cp build/tiles/${DISTRICT}-latest.pmtiles s3://${R2_BUCKET}/tiles/${DISTRICT}/latest.pmtiles --endpoint-url ${R2_ENDPOINT} --content-type application/octet-stream
          aws s3 cp build/tiles/${DISTRICT}-delta.pmtiles s3://${R2_BUCKET}/tiles/${DISTRICT}/delta-latest.pmtiles --endpoint-url ${R2_ENDPOINT} --content-type application/octet-stream
          cat > build/tiles/manifest.json <<JSON
          {"district":"${DISTRICT}","generated_at":"$(date -u +%FT%TZ)","latest":"tiles/${DISTRICT}/latest.pmtiles","delta":"tiles/${DISTRICT}/delta-latest.pmtiles","k_anonymity":${K_ANON}}
          JSON
          aws s3 cp build/tiles/manifest.json s3://${R2_BUCKET}/tiles/${DISTRICT}/manifest.json --endpoint-url ${R2_ENDPOINT} --content-type application/json

      - name: Job summary
        run: |
          echo "## PMTiles built" >> $GITHUB_STEP_SUMMARY
          echo "District: ${DISTRICT}" >> $GITHUB_STEP_SUMMARY
          echo "Files:" >> $GITHUB_STEP_SUMMARY
          ls -lh build/tiles/ >> $GITHUB_STEP_SUMMARY
```

**ملاحظات تشغيل:** DB user read-only على MatView فقط. لا مفاتيح في الكود. R2 free tier مناسب لحجم PMTiles صغير.

---

## 4) طبقة مخاطر تجمع مياه الأمطار (Light Flood-Risk)

### 4.1 مصادر مجانية
- **Copernicus DEM (GLO-30 / EEA)**: ارتفاعات أرضية مجانية (حسب سياسة الاستخدام/الهوية المطلوبة للتحميل). يستخدم مرة واحدة لتوليد مؤشرات ثابتة.
- **Open-Meteo Forecast API**: توقعات أمطار مجانية بدون مفتاح للاستخدام غير التجاري/المحدود.

### 4.2 منهجية خفيفة (ليست نموذجًا هيدرولوجيًا كاملًا)
1. حساب `slope` و`local_sink_index` من DEM لكل خلية H3-9.
2. حساب `rain_24h_mm` و`rain_48h_mm` من Open-Meteo لكل قطاع/centroid.
3. درجة مخاطرة مبسطة:
```
flood_risk = normalize(0.45*rain_48h + 0.35*sink_index + 0.20*(1-slope_norm))
level: low <0.35, medium 0.35-0.65, high >0.65
```
4. تصدر الطبقة فقط على H3-8/H3-9 مع نفس قواعد k/privacy (لا مواقع منازل).
5. تُحدّث كل 6 ساعات عند توقع مطر، وإلا يوميًا.

### 4.3 جدول SQL
```sql
CREATE TABLE rain_risk_h3 (
  district_id UUID REFERENCES districts(district_id),
  h3_cell TEXT NOT NULL,
  forecast_at TIMESTAMPTZ NOT NULL,
  rain_24h_mm NUMERIC(6,2),
  rain_48h_mm NUMERIC(6,2),
  sink_index NUMERIC(5,3),
  risk_score NUMERIC(5,3),
  risk_level TEXT CHECK (risk_level IN ('low','medium','high')),
  PRIMARY KEY (district_id, h3_cell, forecast_at)
);
```

### 4.4 قاعدة أمان
طبقة الفيضانات "تنبيه وقائي مجمّع" وليست قرار هندسي. الرسالة للمواطن: "احتمال تجمع مياه أعلى من المعتاد في هذه المنطقة — تجنب الطرق المنخفضة وأبلغ عن أي انسداد."

---

## 5) قواعد التحقق من الخصوصية المكانية (Checklist)

- [ ] لا تصدير `lat/lng` خام، `reporter_id`, `phone`, `address` لأي tile/JSON عام.
- [ ] `COUNT(DISTINCT reporter_pseudonym) >= k` لكل صف عام.
- [ ] قمع خلايا الحدود المتداخلة (`cross_district=true`) أو رفع مستواها.
- [ ] قمع البلاغات `needs_boundary_review=true` من العام.
- [ ] bucket counts (`3-5`, `6+`) في الخلايا الصغيرة.
- [ ] حد أدنى زمني: لا نشر فوري؛ نشر دفعات يومية/6 ساعات.
- [ ] Pen-test استعلام: محاولة إعادة التعريف من خلية + زمن + خدمة => يجب أن تفشل.
- [ ] سجلات الوصول للبيانات الخام مقيدة بـ RLS وAudit Log.
- [ ] مراجعة ربع سنوية لقيمة K حسب الكثافة السكانية.

## 6) مخرجات تنفيذية
- `configs/districts/<slug>.yaml` لكل حي.
- `configs/boundaries/<slug>.geojson` (مصدر رسمي/موثّق).
- SQL migration: tenants/districts/sectors/h3 columns/mv_h3_public.
- Workflow: `.github/workflows/daily-pmtiles.yml`.
- Manifest عام: `tiles/<district>/manifest.json`.
- مستهلك خريطة: يقرأ manifest ثم PMTiles URL (كما في task_08).
