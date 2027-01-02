-- Rollback for 0013_vouch_rate_limit.sql
BEGIN;

DROP FUNCTION IF EXISTS public.record_community_vouch(UUID, TEXT, TEXT, INT, TEXT);
DROP TABLE IF EXISTS public.vouch_rate_limits;

GRANT INSERT ON TABLE public.community_vouches TO anon, authenticated;

DROP POLICY IF EXISTS community_vouches_insert ON public.community_vouches;
CREATE POLICY community_vouches_insert ON public.community_vouches
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND voucher_hash IS NOT NULL
  AND length(voucher_hash) >= 16
);

COMMIT;
