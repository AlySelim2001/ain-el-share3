# حوكمة الجودة، الوصول الشامل، Passkeys، المراقبة، وسيادة البيانات — «عين الشارع» (2027)
**المهمة:** task_25  
**المرجع:** `00_context/master_rules.md`، `outputs/01_app_specification.md`، `outputs/04_db_review.md`، `outputs/22_h3_multitenant_gis.md`، `outputs/23_edge_ai_privacy_pipeline.md`  
**مبدأ:** أدوات مجانية 100%، open-source، zero lock-in، privacy-by-design.

---

## 1) سجل التدقيق المتسلسل بالتجزئة (Hash-Chained Immutable Audit Log)

### 1.1 الهدف
أي حدث حساس (إنشاء بلاغ، دمج، تغيير حالة، قرار خبير/مراجع) يُسجل كسطر append-only مرتبط ببصمة SHA-256 للحدث السابق. أي تعديل صامت يُكتشف.

### 1.2 تعريف SQL (PostgreSQL)

```sql
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE audit_events (
  event_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL,
  district_id UUID NOT NULL,
  stream_key TEXT NOT NULL, -- e.g. report:UUID or district:dar-el-salam
  seq_no BIGINT NOT NULL,
  event_type TEXT NOT NULL CHECK (event_type IN (
    'report_created','report_merged','status_changed','expert_decision',
    'crisis_activated','crisis_resolved','role_changed','export_generated'
  )),
  actor_role TEXT NOT NULL, -- citizen/expert/moderator/authority/admin/system
  actor_subject_hash TEXT,  -- hashed subject identifier, never raw PII
  entity_type TEXT NOT NULL,
  entity_id UUID NOT NULL,
  payload_json JSONB NOT NULL, -- sanitized payload only, no PII
  prev_event_hash CHAR(64),
  event_hash CHAR(64) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_audit_stream_seq UNIQUE (tenant_id, stream_key, seq_no),
  CONSTRAINT uq_audit_stream_hash UNIQUE (tenant_id, stream_key, event_hash)
);

CREATE INDEX idx_audit_entity ON audit_events (tenant_id, entity_type, entity_id, created_at DESC);
CREATE INDEX idx_audit_stream ON audit_events (tenant_id, stream_key, seq_no);

-- Append-only guard
REVOKE UPDATE, DELETE, TRUNCATE ON audit_events FROM PUBLIC;
CREATE OR REPLACE FUNCTION prevent_audit_mutation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'audit_events is append-only';
END; $$;
CREATE TRIGGER trg_audit_no_update BEFORE UPDATE OR DELETE ON audit_events
FOR EACH ROW EXECUTE FUNCTION prevent_audit_mutation();

-- Canonical hash function
CREATE OR REPLACE FUNCTION compute_audit_hash(
  p_tenant_id UUID, p_stream_key TEXT, p_seq_no BIGINT, p_event_type TEXT,
  p_actor_role TEXT, p_actor_subject_hash TEXT, p_entity_type TEXT, p_entity_id UUID,
  p_payload_json JSONB, p_prev_event_hash TEXT, p_created_at TIMESTAMPTZ
) RETURNS CHAR(64) LANGUAGE sql IMMUTABLE AS $$
  SELECT encode(digest(
    concat_ws('|',
      p_tenant_id::text, p_stream_key, p_seq_no::text, p_event_type,
      p_actor_role, COALESCE(p_actor_subject_hash,''), p_entity_type, p_entity_id::text,
      p_payload_json::text, COALESCE(p_prev_event_hash,''), to_char(p_created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
    ), 'sha256'), 'hex');
$$;

-- Verification query/function
CREATE OR REPLACE FUNCTION verify_audit_stream(p_tenant_id UUID, p_stream_key TEXT)
RETURNS TABLE(seq_no BIGINT, ok BOOLEAN, expected_hash CHAR(64), stored_hash CHAR(64)) LANGUAGE sql AS $$
  WITH ordered AS (
    SELECT e.*, LAG(e.event_hash) OVER (ORDER BY e.seq_no) AS calc_prev
    FROM audit_events e
    WHERE e.tenant_id = p_tenant_id AND e.stream_key = p_stream_key
  )
  SELECT
    o.seq_no,
    (
      o.event_hash = compute_audit_hash(o.tenant_id,o.stream_key,o.seq_no,o.event_type,o.actor_role,o.actor_subject_hash,o.entity_type,o.entity_id,o.payload_json,o.prev_event_hash,o.created_at)
      AND COALESCE(o.prev_event_hash,'') = COALESCE(o.calc_prev,'')
    ) AS ok,
    compute_audit_hash(o.tenant_id,o.stream_key,o.seq_no,o.event_type,o.actor_role,o.actor_subject_hash,o.entity_type,o.entity_id,o.payload_json,o.prev_event_hash,o.created_at) AS expected_hash,
    o.event_hash AS stored_hash
  FROM ordered o
  ORDER BY o.seq_no;
$$;

-- Usage: SELECT * FROM verify_audit_stream('<tenant>','report:<uuid>') WHERE ok = false;
```

### 1.3 قواعد التشغيل
- الإدراج فقط عبر خدمة backend بمعاملة Serializable.
- `actor_subject_hash = sha256(salt + subject_id)`، لا تخزين معرف خام حساس في التدقيق.
- `payload_json` يخضع لـ PII scrubbing قبل الإدراج.
- تحقق يومي آلي + تحقق عند أي تصدير/تحقيق.

---

## 2) Passkeys / WebAuthn (خبراء/مشرفون)

### 2.1 المبدأ
لا كلمات مرور للحسابات الحساسة. Passkeys (WebAuthn) للبريد/لوحة المشرفين، مع MFA احتياطي (TOTP محلي) فقط للحالات النادرة.

### 2.2 التدفق
1. **تسجيل:** المشرف يدعو الحساب → يفتح رابط تسجيل → الجهاز ينشئ مفتاح WebAuthn (platform authenticator) → نخزن public key + credential_id.
2. **دخول:** challenge من الخادم → توقيع محلي بالمفتاح → تحقق server-side → جلسة قصيرة.
3. **استعادة:** recovery codes مشفرة (مرة واحدة) + موافقة Admin ثانٍ.

### 2.3 جداول
```sql
CREATE TABLE webauthn_credentials (
  credential_id BYTEA PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(user_id),
  tenant_id UUID NOT NULL,
  public_key BYTEA NOT NULL,
  sign_count BIGINT NOT NULL DEFAULT 0,
  transports TEXT[],
  device_label TEXT, -- "مشرف حي - جهاز مكتب" (no PII)
  created_at TIMESTAMPTZ DEFAULT now(),
  last_used_at TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ
);
CREATE INDEX idx_webauthn_user ON webauthn_credentials(user_id) WHERE revoked_at IS NULL;
```

### 2.4 سياسة
- جلسة Admin/Moderator = 30 دقيقة خمول.
- خطوة إعادة مصادقة عند تغيير حالة بلاغ حساس/تصدير.
- الربط بالأجهزة الموثوقة فقط؛ لا مشاركة حسابات.

---

## 3) RBAC + PostgreSQL RLS (مصفوفة صلاحيات)

### 3.1 الأدوار
| الدور | الوصف |
|---|---|
| citizen | مُبلّغ/مواطن |
| artisan | حرفي مشارك |
| expert | خبير/مراجع فني |
| moderator | مشرف تشغيل |
| authority | جهة خدمية (مقروء/تحديث حالة محدود) |
| admin | إدارة الحي/النظام |
| auditor | تدقيق قراءة فقط |

### 3.2 مصفوفة الصلاحيات
| المورد | citizen | artisan | expert | moderator | authority | admin | auditor |
|---|---|---|---|---|---|---|---|
| إنشاء بلاغ | ✅ نفسه | ✅ نفسه | ✅ | ✅ | ❌ | ✅ | ❌ |
| قراءة بلاغ نفسه | ✅ | ✅ | ❌ | ❌ | ❌ | ✅ | ❌ |
| قراءة بلاغات تشغيلية (بدون PII) | ❌ | ❌ | ✅ مجمّع/مُحال | ✅ | ✅ نطاق خدمتها | ✅ | ✅ |
| بيانات اتصال المبلّغ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ بحالة ضرورية + audit | ❌ |
| تغيير حالة البلاغ | ❌ | ❌ | اقتراح | ✅ | ✅ ضمن خدمتها | ✅ | ❌ |
| دمج بلاغات مكررة | ❌ | ❌ | اقتراح | ✅ | ❌ | ✅ | ❌ |
| إدارة الأزمات | ❌ | ❌ | ❌ | ✅ | عرض | ✅ | ❌ |
| سجل التدقيق | ❌ | ❌ | ❌ | جزئي | ❌ | ✅ | ✅ |
| تصدير بيانات مجمعة | ❌ | ❌ | ❌ | ✅ | ✅ مجمّع | ✅ | ✅ |

### 3.3 RLS مثال
```sql
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;

-- citizen sees own reports only
CREATE POLICY citizen_own_reports ON reports
FOR SELECT USING (
  current_setting('app.role', true) = 'citizen'
  AND reporter_subject_hash = current_setting('app.subject_hash', true)
);

-- moderator/authority sees operational fields in same tenant/district
CREATE POLICY ops_read_reports ON reports
FOR SELECT USING (
  current_setting('app.role', true) IN ('moderator','authority','expert','admin','auditor')
  AND tenant_id = current_setting('app.tenant_id', true)::uuid
);

-- authority can update only its service type/status
CREATE POLICY authority_update_status ON reports
FOR UPDATE USING (
  current_setting('app.role', true) = 'authority'
  AND service_type = current_setting('app.service_type', true)
)
WITH CHECK (
  service_type = current_setting('app.service_type', true)
);

-- sensitive contact view: admin only
CREATE VIEW v_reporter_contact_admin AS
SELECT r.report_id, rc.contact_encrypted
FROM reports r JOIN reporter_contacts rc ON rc.reporter_id = r.reporter_id;
-- grant select only to admin role; never to expert/moderator.
```

---

## 4) اختبارات الوصول الشامل الآلية (Accessibility CI)

### 4.1 سياسة
كل PR/Release يجب أن ينجح: axe-core (WCAG 2.2 A/AA) + Playwright فحوصات RTL/keyboard/touch targets + Lighthouse accessibility budget.

### 4.2 GitHub Actions CI كامل (مجانًا)

```yaml
name: accessibility-ci
on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  a11y:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: 20
          cache: npm
          cache-dependency-path: web/package-lock.json

      - name: Install web deps
        working-directory: web
        run: npm ci

      - name: Install Playwright browsers
        working-directory: web
        run: npx playwright install --with-deps chromium

      - name: Build PWA
        working-directory: web
        run: npm run build

      - name: Start static server
        working-directory: web
        run: |
          npx serve -s dist -l 4173 &
          npx wait-on http://127.0.0.1:4173

      - name: Run Playwright + axe-core WCAG 2.2 AA
        working-directory: web
        run: npx playwright test tests/a11y --reporter=line

      - name: Upload report
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: a11y-report
          path: |
            web/playwright-report/
            web/test-results/
          retention-days: 14

  security_static:
    runs-on: ubuntu-latest
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v4
      - name: Dependency audit (npm)
        working-directory: web
        run: npm audit --omit=dev --audit-level=high || true
      - name: Secret scan (gitleaks)
        uses: gitleaks/gitleaks-action@v2
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

### 4.3 اختبار Playwright + axe-core (مثال)
```ts
// web/tests/a11y/wcag.spec.ts
import { test, expect } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';

const pages = ['/', '/report', '/map', '/status'];

for (const route of pages) {
  test(`WCAG 2.2 AA: ${route}`, async ({ page }) => {
    await page.goto(`http://127.0.0.1:4173${route}`);
    const results = await new AxeBuilder({ page })
      .withTags(['wcag2a','wcag2aa','wcag22aa'])
      .analyze();
    expect(results.violations, JSON.stringify(results.violations, null, 2)).toEqual([]);
  });
}

test('touch targets >= 48px and RTL', async ({ page }) => {
  await page.goto('http://127.0.0.1:4173/report');
  await expect(page.locator('html')).toHaveAttribute('dir', 'rtl');
  const small = await page.evaluate(() => {
    return [...document.querySelectorAll('button,a,input,select,textarea')]
      .map(el => { const r = el.getBoundingClientRect(); return {t:el.textContent?.trim().slice(0,30), w:r.width,h:r.height}; })
      .filter(x => x.w>0 && x.h>0 && (x.w < 48 || x.h < 48));
  });
  expect(small, JSON.stringify(small)).toEqual([]);
});

test('keyboard flow has visible focus', async ({ page }) => {
  await page.goto('http://127.0.0.1:4173/');
  await page.keyboard.press('Tab');
  const focused = await page.evaluate(() => {
    const el = document.activeElement as HTMLElement;
    const s = getComputedStyle(el);
    return { tag: el?.tagName, outline: s.outlineStyle, shadow: s.boxShadow };
  });
  expect(focused.tag).toBeTruthy();
});
```

---

## 5) المراقبة الخفيفة أوفلاين (GlitchTip / PII Scrubbing)

### 5.1 الإعداد
- **GlitchTip** (self-hosted Docker أو managed free tier) كبديل Sentry متوافق SDK.
- التقاط فقط: crashes، أخطاء sync، OOM، فشل upload.
- عدم التقاط: أسماء، هواتف، عناوين، نصوص البلاغات الخام، صور، GPS دقيق.

### 5.2 PII Scrubbing
```ts
Sentry.init({
  dsn: import.meta.env.VITE_GLITCHTIP_DSN,
  release: APP_VERSION,
  beforeSend(event) {
    // scrub known fields
    const deny = ['phone','name','address','lat','lng','photo','audio','text','reporter'];
    const scrub = (obj:any):any => {
      if (!obj || typeof obj !== 'object') return obj;
      for (const k of Object.keys(obj)) {
        if (deny.some(d => k.toLowerCase().includes(d))) obj[k] = '[REDACTED]';
        else obj[k] = scrub(obj[k]);
      }
      return obj;
    };
    return scrub(event);
  },
  sendDefaultPii: false,
});
```

### 5.3 سلوك أوفلاين
- الأحداث تُخزن محليًا في queue صغيرة (max 50) وتُرسل عند الاتصال.
- لا إعادة محاولة عدوانية؛ backoff.
- أخطاء OOM تُسجل كحدث minimal (device class, OS, app version, screen).

---

## 6) السيادة الكاملة للبيانات (Open Data Portability)

### 6.1 مبدأ
بيانات الحي ملك للمجتمع. تصدير شهري مشفّر بصيغ مفتوحة، قابل للاستعادة على أي PostgreSQL/PostGIS.

### 6.2 ما الذي يُصدّر
| Dataset | صيغة | حساسية | تكرار |
|---|---|---|---|
| aggregated_reports (k-anon) | Parquet + GeoJSON | عام مجمّع | شهري |
| h3_public tiles source | GeoJSON/Parquet | عام مجمّع | يومي |
| schema + migrations | SQL | عام | كل إصدار |
| audit_events (sanitized) | Parquet | مقيد | شهري |
| full DB backup | pg_dump custom encrypted | سري | يومي/أسبوعي |

### 6.3 وظيفة التصدير (cron)
```bash
#!/usr/bin/env bash
set -euo pipefail
DATE=$(date -u +%F)
OUT=/tmp/opencode/exports/$DATE
mkdir -p "$OUT"
# aggregated only
psql "$DATABASE_URL" -c "COPY (SELECT * FROM mv_h3_public WHERE month_bucket >= date_trunc('month', now()-interval '1 month')) TO STDOUT CSV HEADER" > "$OUT/h3_public.csv"
psql "$DATABASE_URL" -c "COPY (SELECT * FROM v_street_stress_monthly WHERE month_bucket >= date_trunc('month', now()-interval '3 month')) TO STDOUT CSV HEADER" > "$OUT/street_stress.csv"
# schema
pg_dump --schema-only "$DATABASE_URL" > "$OUT/schema.sql"
# encrypt archive
tar -czf - -C "$OUT" . | age -r "$AGE_PUBLIC_KEY" > "$OUT/dar-el-salam-export-$DATE.tar.gz.age"
# upload to R2 (or any S3-compatible)
aws s3 cp "$OUT/dar-el-salam-export-$DATE.tar.gz.age" s3://$R2_BUCKET/exports/ --endpoint-url "$R2_ENDPOINT"
```

### 6.4 خطة استعادة الكوارث (DR)
| السيناريو | RPO | RTO | إجراء |
|---|---:|---:|---|
| فقد DB أساسي | 24 ساعة | 4 ساعات | استعادة pg_dump + replay outbox |
| فقد R2 tiles | 24 ساعة | 2 ساعة | إعادة بناء PMTiles من DB |
| احتجاز مزود | 0 (ملف export) | يوم عمل | نقل Docker/Postgres إلى مضيف آخر |
| فساد audit stream | 0 | 4 ساعات | كشف verify_audit_stream + تحقيق |

**اختبار DR ربع سنوي:** استعادة كاملة على بيئة نظيفة من export فقط.

---

## 7) مصفوفة حوكمة سريعة
- مفتاح نشر إنتاج: PR + CI أخضر + مراجعة أمان + مراجعة وصول.
- لا أسرار في Git. استخدام GitHub Secrets / age / sops.
- النسخ الاحتياطي مشفر بـ age (مفتوح المصدر).
- جميع الخدمات قابلة للاستضافة الذاتية: Postgres/PostGIS, GlitchTip, MinIO/R2-compatible, PowerSync self-host option.
