-- 0015_community_campaigns_and_social.sql
-- Green campaigns (trees/facades/rooftops/grow_diy) + neighborhood notices
-- (obituaries and occasions/congratulations). Dar El-Salam only.
-- Privacy: NO national ID, NO raw PII columns, NO precise home addresses.
-- Free stack only: Supabase Postgres + RLS (anon key). Idempotent where practical.

BEGIN;

-- ---------------------------------------------------------------------------
-- A) Community campaigns (public-interest proposals, pending review)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.community_campaigns (
  campaign_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  sector_code TEXT NOT NULL CHECK (sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')),
  campaign_type TEXT NOT NULL CHECK (campaign_type IN ('trees', 'facades', 'rooftops', 'grow_diy')),
  space_type TEXT CHECK (space_type IN ('balcony', 'room', 'rooftop', 'street')),
  title_ar TEXT NOT NULL,
  description_ar TEXT,
  public_contact_hint TEXT, -- optional public/non-PII contact hint (no national ID, no home address)
  status TEXT NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review', 'approved', 'rejected', 'hidden', 'completed')),
  reporter_hash TEXT, -- salted/hashed device pseudonym; never exposed publicly
  client_generated_id UUID, -- idempotency key from offline client
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_campaign_grow_diy_space CHECK (campaign_type <> 'grow_diy' OR space_type IS NOT NULL),
  CONSTRAINT chk_campaign_contact_hint_len CHECK (public_contact_hint IS NULL OR char_length(public_contact_hint) <= 120)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_community_campaigns_client_generated_id
  ON public.community_campaigns (client_generated_id) WHERE client_generated_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_community_campaigns_public_lookup
  ON public.community_campaigns (tenant_id, sector_code, campaign_type, status, created_at DESC);

-- ---------------------------------------------------------------------------
-- B) Campaign pledges (lightweight "I will participate" count; no PII)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.campaign_pledges (
  pledge_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  campaign_id UUID NOT NULL REFERENCES public.community_campaigns(campaign_id) ON DELETE CASCADE,
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  voucher_hash TEXT NOT NULL, -- salted/hashed device pseudonym
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (campaign_id, voucher_hash)
);

CREATE INDEX IF NOT EXISTS idx_campaign_pledges_campaign_id ON public.campaign_pledges (campaign_id);

-- Keep denormalized pledge_count in sync (SECURITY DEFINER; no public EXECUTE).
ALTER TABLE public.community_campaigns
  ADD COLUMN IF NOT EXISTS pledge_count INTEGER NOT NULL DEFAULT 0 CHECK (pledge_count >= 0);

CREATE OR REPLACE FUNCTION public.sync_campaign_pledge_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  target_id UUID;
BEGIN
  target_id := COALESCE(NEW.campaign_id, OLD.campaign_id);
  UPDATE public.community_campaigns
  SET pledge_count = (SELECT COUNT(*)::int FROM public.campaign_pledges WHERE campaign_id = target_id),
      updated_at = now()
  WHERE campaign_id = target_id;
  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.sync_campaign_pledge_count() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_campaign_pledge_count_sync ON public.campaign_pledges;
CREATE TRIGGER trg_campaign_pledge_count_sync
  AFTER INSERT OR DELETE ON public.campaign_pledges
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_campaign_pledge_count();

-- ---------------------------------------------------------------------------
-- C) Neighborhood notices (obituaries / occasions) — moderated, no PII
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.neighborhood_notices (
  notice_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  sector_code TEXT NOT NULL CHECK (sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')),
  notice_type TEXT NOT NULL CHECK (notice_type IN ('obituary', 'occasion')),
  occasion_subtype TEXT CHECK (occasion_subtype IN ('wedding', 'newborn', 'graduation', 'achievement', 'holiday', 'other')),
  honoree_name TEXT NOT NULL, -- family/name as provided for the notice (public after review)
  message_ar TEXT,
  venue_hint TEXT, -- mosque/venue hint, no apartment numbers
  event_at TIMESTAMPTZ, -- prayer/condolences/event time (optional)
  status TEXT NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review', 'approved', 'rejected', 'hidden', 'expired')),
  reporter_hash TEXT, -- salted/hashed device pseudonym; never exposed publicly
  client_generated_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_notice_obituary_no_subtype CHECK (notice_type <> 'obituary' OR occasion_subtype IS NULL),
  CONSTRAINT chk_notice_occasion_has_subtype CHECK (notice_type <> 'occasion' OR occasion_subtype IS NOT NULL),
  CONSTRAINT chk_notice_honoree_len CHECK (char_length(honoree_name) <= 120),
  CONSTRAINT chk_notice_message_len CHECK (message_ar IS NULL OR char_length(message_ar) <= 700),
  CONSTRAINT chk_notice_venue_len CHECK (venue_hint IS NULL OR char_length(venue_hint) <= 160)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_neighborhood_notices_client_generated_id
  ON public.neighborhood_notices (client_generated_id) WHERE client_generated_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_neighborhood_notices_public_lookup
  ON public.neighborhood_notices (tenant_id, sector_code, notice_type, status, event_at DESC, created_at DESC);

-- ---------------------------------------------------------------------------
-- D) Force pending_review on anon/authenticated inserts (no self-approval).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.community_campaigns_force_pending()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated')
     OR COALESCE(current_setting('request.jwt.claim.role', true), '') IN ('anon', 'authenticated') THEN
    NEW.status := 'pending_review';
    NEW.pledge_count := 0;
    NEW.created_at := now();
    NEW.updated_at := now();
  END IF;
  IF NEW.campaign_type = 'grow_diy' AND NEW.space_type IS NULL THEN
    RAISE EXCEPTION 'grow_diy campaigns require space_type';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_community_campaigns_force_pending ON public.community_campaigns;
CREATE TRIGGER trg_community_campaigns_force_pending
  BEFORE INSERT ON public.community_campaigns
  FOR EACH ROW
  EXECUTE FUNCTION public.community_campaigns_force_pending();

CREATE OR REPLACE FUNCTION public.neighborhood_notices_force_pending()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated')
     OR COALESCE(current_setting('request.jwt.claim.role', true), '') IN ('anon', 'authenticated') THEN
    NEW.status := 'pending_review';
    NEW.created_at := now();
    NEW.updated_at := now();
  END IF;
  IF NEW.notice_type = 'obituary' AND NEW.occasion_subtype IS NOT NULL THEN
    RAISE EXCEPTION 'obituary notices must not include occasion_subtype';
  END IF;
  IF NEW.notice_type = 'occasion' AND NEW.occasion_subtype IS NULL THEN
    RAISE EXCEPTION 'occasion notices require occasion_subtype';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_neighborhood_notices_force_pending ON public.neighborhood_notices;
CREATE TRIGGER trg_neighborhood_notices_force_pending
  BEFORE INSERT ON public.neighborhood_notices
  FOR EACH ROW
  EXECUTE FUNCTION public.neighborhood_notices_force_pending();

-- Updated-at maintenance for privileged updates.
CREATE OR REPLACE FUNCTION public.touch_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_community_campaigns_touch_updated_at ON public.community_campaigns;
CREATE TRIGGER trg_community_campaigns_touch_updated_at
  BEFORE UPDATE ON public.community_campaigns
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();

DROP TRIGGER IF EXISTS trg_neighborhood_notices_touch_updated_at ON public.neighborhood_notices;
CREATE TRIGGER trg_neighborhood_notices_touch_updated_at
  BEFORE UPDATE ON public.neighborhood_notices
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- E) RLS: default deny; public reads only via approved-row views; anon insert only.
-- ---------------------------------------------------------------------------
ALTER TABLE public.community_campaigns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaign_pledges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.neighborhood_notices ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.community_campaigns FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.campaign_pledges FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.neighborhood_notices FROM PUBLIC, anon, authenticated;

GRANT INSERT ON TABLE public.community_campaigns TO anon, authenticated;
GRANT INSERT ON TABLE public.campaign_pledges TO anon, authenticated;
GRANT INSERT ON TABLE public.neighborhood_notices TO anon, authenticated;

DROP POLICY IF EXISTS community_campaigns_insert ON public.community_campaigns;
CREATE POLICY community_campaigns_insert ON public.community_campaigns
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')
  AND campaign_type IN ('trees', 'facades', 'rooftops', 'grow_diy')
  AND status = 'pending_review'
  AND pledge_count = 0
  AND (campaign_type <> 'grow_diy' OR space_type IN ('balcony', 'room', 'rooftop', 'street'))
);

DROP POLICY IF EXISTS campaign_pledges_insert ON public.campaign_pledges;
CREATE POLICY campaign_pledges_insert ON public.campaign_pledges
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND voucher_hash IS NOT NULL
  AND length(voucher_hash) >= 16
);

DROP POLICY IF EXISTS neighborhood_notices_insert ON public.neighborhood_notices;
CREATE POLICY neighborhood_notices_insert ON public.neighborhood_notices
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')
  AND notice_type IN ('obituary', 'occasion')
  AND status = 'pending_review'
  AND ((notice_type = 'obituary' AND occasion_subtype IS NULL)
    OR (notice_type = 'occasion' AND occasion_subtype IN ('wedding', 'newborn', 'graduation', 'achievement', 'holiday', 'other')))
);

-- ---------------------------------------------------------------------------
-- F) Public-safe views (approved rows only; no reporter_hash / voucher_hash).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_public_campaigns AS
SELECT
  campaign_id,
  tenant_id,
  sector_code,
  campaign_type,
  space_type,
  title_ar,
  description_ar,
  public_contact_hint,
  pledge_count,
  created_at,
  updated_at
FROM public.community_campaigns
WHERE status = 'approved';

CREATE OR REPLACE VIEW public.v_public_neighborhood_notices AS
SELECT
  notice_id,
  tenant_id,
  sector_code,
  notice_type,
  occasion_subtype,
  honoree_name,
  message_ar,
  venue_hint,
  event_at,
  created_at,
  updated_at
FROM public.neighborhood_notices
WHERE status = 'approved';

GRANT SELECT ON public.v_public_campaigns TO anon, authenticated;
GRANT SELECT ON public.v_public_neighborhood_notices TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- G) Grants hygiene: no direct public read on base tables.
-- ---------------------------------------------------------------------------
REVOKE ALL ON TABLE public.community_campaigns FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.campaign_pledges FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.neighborhood_notices FROM PUBLIC, anon, authenticated;
GRANT INSERT ON TABLE public.community_campaigns TO anon, authenticated;
GRANT INSERT ON TABLE public.campaign_pledges TO anon, authenticated;
GRANT INSERT ON TABLE public.neighborhood_notices TO anon, authenticated;
GRANT SELECT ON public.v_public_campaigns TO anon, authenticated;
GRANT SELECT ON public.v_public_neighborhood_notices TO anon, authenticated;

COMMIT;
