-- =============================================================================
-- 0003_crisis_promotion.sql
-- Closes the P0 gaps from docs/V2_3_FULL_AUDIT_AND_ROADMAP_2027.md:
--   (a) crisis_events had NO insert path, so v_public_crisis_cards (read by
--       the dashboard) stayed empty forever even when v_crisis_candidates fired.
--   (b) reports.h3_r9_cell was never filled (clients don't send it and the
--       h3-pg extension is optional), and v_h3_crisis_aggregation filters
--       h3 IS NOT NULL — so crisis candidates could never fire at all.
--   (c) reports.tenant_id is TEXT (slug 'cairo_dar_el_salam') while
--       crisis_events.tenant_id is UUID — promotion must resolve the slug to
--       the canonical tenants.tenant_id UUID via tenants.slug.
--
-- What this migration adds:
--   1) BEFORE INSERT trigger on reports that fills h3_r9_cell with a
--      deterministic coarse grid key (grid9_lat_lng, ~110m, privacy-safe)
--      matching pipelines/map_builder h3 fallback convention. Boundary-review
--      reports are excluded so out-of-scope points never enter aggregation.
--   2) promote_crisis_candidates(): promotes v_crisis_candidates into durable
--      crisis_events (idempotent), refreshes live counters on open crises,
--      and auto-contains open crises that stopped qualifying for > 6 hours.
--   3) Optional pg_cron schedule (every 15 min), guarded and non-fatal.
--
-- Security (supabase-rls-audit skill):
--   - SECURITY DEFINER + fixed search_path: maintenance function only.
--   - EXECUTE revoked from PUBLIC/anon/authenticated: only cron/operators.
--   - Aggregated columns only; no reporter_hash / PII is read or written.
--
-- Idempotent: safe to re-run. Requires 0001 + 0002 applied first.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1) Fill reports.h3_r9_cell server-side (PostGIS-guarded so local/dev
--    environments without PostGIS can still apply the rest of this migration).
-- -----------------------------------------------------------------------------
DO $do$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'postgis') THEN
    CREATE OR REPLACE FUNCTION reports_fill_h3_cell() RETURNS trigger
    LANGUAGE plpgsql AS $f$
    BEGIN
      IF COALESCE(NEW.h3_r9_cell, NEW.h3_r9) IS NULL
         AND NEW.geom IS NOT NULL
         AND COALESCE(NEW.status, '') <> 'needs_boundary_review' THEN
        -- Deterministic coarse grid key (privacy-safe). Same convention as the
        -- pipelines/map_builder fallback (grid{res}_{round(lat*1000)}_{round(lng*1000)}).
        NEW.h3_r9_cell := format('grid9_%s_%s',
          round(ST_Y(NEW.geom)::numeric * 1000)::int,
          round(ST_X(NEW.geom)::numeric * 1000)::int);
      END IF;
      RETURN NEW;
    END $f$;

    DROP TRIGGER IF EXISTS trg_reports_fill_h3_cell ON reports;
    CREATE TRIGGER trg_reports_fill_h3_cell
      BEFORE INSERT ON reports
      FOR EACH ROW EXECUTE FUNCTION reports_fill_h3_cell();

    RAISE NOTICE 'reports_fill_h3_cell trigger installed (PostGIS present).';
  ELSE
    RAISE NOTICE 'PostGIS not installed; reports h3_r9_cell trigger skipped (0001 lists PostGIS as required for production).';
  END IF;
END
$do$;

-- -----------------------------------------------------------------------------
-- 2) Crisis promotion: v_crisis_candidates -> crisis_events (idempotent)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION promote_crisis_candidates()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_inserted INTEGER := 0;
BEGIN
  -- 1) Promote NEW qualifying aggregations to open crises.
  --    tenant slug (TEXT, from reports) resolves to tenants.tenant_id (UUID);
  --    NULL district falls back to the seeded 'dar_el_salam' district.
  INSERT INTO crisis_events (
    tenant_id, district_id, h3_r9, service_code, status,
    title_ar, summary_ar, safety_guidance_ar,
    reports_2h, distinct_reporters_2h, trusted_signal_ratio, k_anonymity_ok,
    affected_count_agg, activated_at, last_update_at
  )
  SELECT
    t.tenant_id,
    COALESCE(c.district_id, df.district_id),
    c.h3_r9,
    c.service_code,
    'active',
    'أزمة خدمة مجمّعة — ' || COALESCE(
      CASE c.service_code
        WHEN 'electricity' THEN 'كهرباء'
        WHEN 'water' THEN 'مياه الشرب'
        WHEN 'gas' THEN 'تسريب/طوارئ غاز'
        WHEN 'sewage' THEN 'صرف صحي'
        WHEN 'roads' THEN 'طرق/بنية تحتية'
        WHEN 'infra' THEN 'بنية تحتية/شوارع'
        ELSE c.service_code
      END, c.service_code) || ' (نطاق مجمّع)',
    'رصد النظام ' || c.reports_2h || ' بلاغًا من ' || c.distinct_reporters_2h ||
      ' مُبلّغًا مستقلًا خلال ساعتين داخل النطاق، بنسبة إشارة موثوقة ' ||
      ROUND(c.trusted_signal_ratio * 100) || '%.',
    COALESCE(
      CASE c.service_code
        WHEN 'electricity' THEN 'أبلغ عن الأسلاك المكشوفة ولا تقترب منها. اتصل بـ 121 للطوارئ.'
        WHEN 'water' THEN 'أغلق المحبس الرئيسي وأبلغ عن كسر الماسورة على 125.'
        WHEN 'gas' THEN 'أغلق المحبس وخرّج المكان من أي نار أو كهرباء. اتصل بـ 129 فورًا.'
        WHEN 'sewage' THEN 'لا تلامس مياه الصرف وأبعد الأطفال عن البالوعات. اتصل بـ 175.'
        ELSE 'اتبع إرشادات السلامة الرسمية وتجنب مصدر الخطر.'
      END),
    c.reports_2h,
    c.distinct_reporters_2h,
    c.trusted_signal_ratio,
    c.k_anonymity_ok,
    0,
    now(),
    now()
  FROM v_crisis_candidates c
  JOIN tenants t ON t.slug = c.tenant_id::text
  LEFT JOIN districts df ON df.tenant_id = t.tenant_id AND df.slug = 'dar_el_salam'
  WHERE COALESCE(c.district_id, df.district_id) IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM crisis_events e
      WHERE e.tenant_id = t.tenant_id
        AND e.district_id = COALESCE(c.district_id, df.district_id)
        AND COALESCE(e.h3_r9, '') = COALESCE(c.h3_r9, '')
        AND e.service_code = c.service_code
        AND e.status IN ('monitoring', 'candidate', 'active', 'escalated')
    );
  GET DIAGNOSTICS v_inserted = ROW_COUNT;

  -- 2) Refresh live counters on still-open crises that keep qualifying.
  UPDATE crisis_events e
  SET reports_2h = c.reports_2h,
      distinct_reporters_2h = c.distinct_reporters_2h,
      trusted_signal_ratio = c.trusted_signal_ratio,
      k_anonymity_ok = c.k_anonymity_ok,
      last_update_at = now()
  FROM v_crisis_candidates c
  JOIN tenants t ON t.slug = c.tenant_id::text
  WHERE e.tenant_id = t.tenant_id
    AND e.district_id = COALESCE(c.district_id, e.district_id)
    AND COALESCE(e.h3_r9, '') = COALESCE(c.h3_r9, '')
    AND e.service_code = c.service_code
    AND e.status IN ('monitoring', 'candidate', 'active', 'escalated');

  -- 3) Auto-contain open crises that stopped qualifying for more than 6 hours.
  UPDATE crisis_events e
  SET status = 'contained',
      resolved_at = now(),
      last_update_at = now()
  WHERE e.status IN ('monitoring', 'candidate', 'active', 'escalated')
    AND e.last_update_at < now() - interval '6 hours'
    AND NOT EXISTS (
      SELECT 1 FROM v_crisis_candidates c
      JOIN tenants t ON t.slug = c.tenant_id::text
      WHERE e.tenant_id = t.tenant_id
        AND e.district_id = COALESCE(c.district_id, e.district_id)
        AND COALESCE(e.h3_r9, '') = COALESCE(c.h3_r9, '')
        AND e.service_code = c.service_code
    );

  RETURN v_inserted;
END;
$fn$;

-- Maintenance entry point only (cron/operator); never callable by public clients.
DO $do$
BEGIN
  REVOKE EXECUTE ON FUNCTION promote_crisis_candidates() FROM PUBLIC;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE EXECUTE ON FUNCTION promote_crisis_candidates() FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    REVOKE EXECUTE ON FUNCTION promote_crisis_candidates() FROM authenticated;
  END IF;
END
$do$;

-- -----------------------------------------------------------------------------
-- 3) Optional scheduling via pg_cron (every 15 minutes). Non-fatal when the
--    extension is unavailable (operator/CI can call the function instead).
-- -----------------------------------------------------------------------------
DO $do$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule('dar-el-salam-crisis-promotion');
    PERFORM cron.schedule(
      'dar-el-salam-crisis-promotion',
      '*/15 * * * *',
      $job$SELECT promote_crisis_candidates();$job$
    );
    RAISE NOTICE 'pg_cron job scheduled: dar-el-salam-crisis-promotion (*/15 * * * *)';
  ELSE
    RAISE NOTICE 'pg_cron not installed; invoke promote_crisis_candidates() from an operator session or CI schedule.';
  END IF;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'Could not schedule pg_cron job: %. Run promote_crisis_candidates() via CI/operator instead.', SQLERRM;
END
$do$;

COMMIT;
