-- Rate-limiting and Edge-Function-only write gate for public.community_vouches
-- Stores only salted SHA-256 ip_hash (never raw client IP).
BEGIN;

-- 1) Remove direct anon/authenticated INSERT so clients must go through submit-vouch Edge Function.
DROP POLICY IF EXISTS community_vouches_insert ON public.community_vouches;
REVOKE INSERT ON TABLE public.community_vouches FROM anon, authenticated;

-- 2) Rate-limit log (service_role only; default-deny RLS).
CREATE TABLE IF NOT EXISTS public.vouch_rate_limits (
  id BIGSERIAL PRIMARY KEY,
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  ip_hash TEXT NOT NULL CHECK (length(ip_hash) >= 32),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_vouch_rate_limits_ip_time
  ON public.vouch_rate_limits (ip_hash, created_at DESC);

ALTER TABLE public.vouch_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.vouch_rate_limits FROM PUBLIC, anon, authenticated;

-- 3) Atomic rate-limited vouch RPC (service_role only).
CREATE OR REPLACE FUNCTION public.record_community_vouch(
  p_entry_id UUID,
  p_voucher_hash TEXT,
  p_ip_hash TEXT,
  p_max_per_hour INT DEFAULT 5,
  p_tenant_id TEXT DEFAULT 'cairo_dar_el_salam'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_recent_count INT;
  v_inserted_id UUID;
BEGIN
  IF p_tenant_id <> 'cairo_dar_el_salam' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_tenant');
  END IF;

  IF p_voucher_hash IS NULL OR length(p_voucher_hash) < 16 OR length(p_voucher_hash) > 128 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_voucher_hash');
  END IF;

  IF p_ip_hash IS NULL OR length(p_ip_hash) < 32 OR length(p_ip_hash) > 128 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_ip_hash');
  END IF;

  -- Keep table small on free tier: prune entries older than 24 hours.
  DELETE FROM public.vouch_rate_limits
  WHERE created_at < now() - interval '24 hours';

  -- Check hourly quota per salted IP hash.
  SELECT COUNT(*)::int INTO v_recent_count
  FROM public.vouch_rate_limits
  WHERE ip_hash = p_ip_hash
    AND created_at >= now() - interval '1 hour';

  IF v_recent_count >= GREATEST(1, p_max_per_hour) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'rate_limited');
  END IF;

  -- Insert vouch (duplicate device+entry does not consume quota).
  INSERT INTO public.community_vouches (entry_id, tenant_id, voucher_hash)
  VALUES (p_entry_id, p_tenant_id, p_voucher_hash)
  ON CONFLICT (entry_id, voucher_hash) DO NOTHING
  RETURNING vouch_id INTO v_inserted_id;

  IF v_inserted_id IS NULL THEN
    RETURN jsonb_build_object('ok', true, 'duplicate', true);
  END IF;

  INSERT INTO public.vouch_rate_limits (tenant_id, ip_hash)
  VALUES (p_tenant_id, p_ip_hash);

  RETURN jsonb_build_object('ok', true, 'duplicate', false, 'vouch_id', v_inserted_id);
END;
$$;

REVOKE ALL ON FUNCTION public.record_community_vouch(UUID, TEXT, TEXT, INT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_community_vouch(UUID, TEXT, TEXT, INT, TEXT) TO service_role;

COMMIT;
