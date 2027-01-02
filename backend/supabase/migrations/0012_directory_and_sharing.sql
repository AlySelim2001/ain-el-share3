-- 0012_directory_and_sharing.sql
-- v4.0-alpha: local directory (services/food/circles) + neighborhood item sharing.
-- Privacy: NO national ID, NO raw PII columns, NO precise home addresses.
-- Free stack only: Supabase Postgres + RLS (anon key). No paid APIs.
-- Idempotent where practical.

BEGIN;

-- ---------------------------------------------------------------------------
-- A) Directory entries: verified local services / food offers / community circles
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.directory_entries (
  entry_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  sector_code TEXT NOT NULL CHECK (sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')),
  entry_type TEXT NOT NULL CHECK (entry_type IN ('service', 'food', 'circle')),
  category TEXT NOT NULL, -- e.g. pharmacy, clinic, electrician, plumber, bakery, community_meal, study_circle
  display_name_ar TEXT NOT NULL,
  description_ar TEXT,
  public_phone TEXT, -- optional public business/contact number (NOT national ID, NOT private address)
  contact_channel TEXT NOT NULL DEFAULT 'phone' CHECK (contact_channel IN ('phone', 'whatsapp', 'none')),
  available_now BOOLEAN NOT NULL DEFAULT false,
  safety_confirmed BOOLEAN NOT NULL DEFAULT false, -- required true for food offers
  vouch_count INTEGER NOT NULL DEFAULT 0 CHECK (vouch_count >= 0),
  status TEXT NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review', 'approved', 'rejected', 'hidden')),
  reporter_hash TEXT, -- salted/hashed device pseudonym; never exposed publicly
  client_generated_id UUID, -- idempotency key from offline client
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_directory_food_safety CHECK (entry_type <> 'food' OR safety_confirmed = true),
  CONSTRAINT chk_directory_public_phone_format CHECK (public_phone IS NULL OR public_phone ~ '^[0-9+][0-9\s\-]{6,20}$')
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_directory_entries_client_generated_id
  ON public.directory_entries (client_generated_id) WHERE client_generated_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_directory_entries_public_lookup
  ON public.directory_entries (tenant_id, sector_code, entry_type, status, available_now, created_at DESC);

-- ---------------------------------------------------------------------------
-- B) Neighborhood listings: non-monetary / simple item sharing (no payments)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.neighborhood_listings (
  listing_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  sector_code TEXT NOT NULL CHECK (sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')),
  listing_type TEXT NOT NULL CHECK (listing_type IN ('offer', 'request', 'exchange')),
  title_ar TEXT NOT NULL,
  description_ar TEXT,
  public_phone TEXT, -- optional public contact number
  contact_channel TEXT NOT NULL DEFAULT 'phone' CHECK (contact_channel IN ('phone', 'whatsapp', 'none')),
  available_now BOOLEAN NOT NULL DEFAULT true,
  status TEXT NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review', 'approved', 'rejected', 'hidden', 'fulfilled')),
  reporter_hash TEXT,
  client_generated_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_listing_public_phone_format CHECK (public_phone IS NULL OR public_phone ~ '^[0-9+][0-9\s\-]{6,20}$')
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_neighborhood_listings_client_generated_id
  ON public.neighborhood_listings (client_generated_id) WHERE client_generated_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_neighborhood_listings_public_lookup
  ON public.neighborhood_listings (tenant_id, sector_code, listing_type, status, available_now, created_at DESC);

-- ---------------------------------------------------------------------------
-- C) Community vouches: lightweight trust signal (no PII). Server-side only count
--    is exposed publicly; raw rows are not public-readable.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.community_vouches (
  vouch_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entry_id UUID NOT NULL REFERENCES public.directory_entries(entry_id) ON DELETE CASCADE,
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  voucher_hash TEXT NOT NULL, -- salted/hashed device pseudonym
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (entry_id, voucher_hash)
);

CREATE INDEX IF NOT EXISTS idx_community_vouches_entry_id ON public.community_vouches (entry_id);

-- Keep denormalized vouch_count in sync (SECURITY DEFINER; no public EXECUTE).
CREATE OR REPLACE FUNCTION public.sync_directory_vouch_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  target_id UUID;
BEGIN
  target_id := COALESCE(NEW.entry_id, OLD.entry_id);
  UPDATE public.directory_entries
  SET vouch_count = (SELECT COUNT(*)::int FROM public.community_vouches WHERE entry_id = target_id),
      updated_at = now()
  WHERE entry_id = target_id;
  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.sync_directory_vouch_count() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_directory_vouch_count_sync ON public.community_vouches;
CREATE TRIGGER trg_directory_vouch_count_sync
  AFTER INSERT OR DELETE ON public.community_vouches
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_directory_vouch_count();

-- ---------------------------------------------------------------------------
-- D) Force pending_review on anon/authenticated inserts (no self-approval).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.directory_entries_force_pending()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated')
     OR COALESCE(current_setting('request.jwt.claim.role', true), '') IN ('anon', 'authenticated') THEN
    NEW.status := 'pending_review';
    NEW.vouch_count := 0;
    NEW.created_at := now();
    NEW.updated_at := now();
  END IF;
  -- Food offers must be explicitly safety-confirmed by the submitter.
  IF NEW.entry_type = 'food' AND NEW.safety_confirmed IS NOT TRUE THEN
    RAISE EXCEPTION 'food entries require safety_confirmed=true';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_directory_entries_01_force_pending ON public.directory_entries;
CREATE TRIGGER trg_directory_entries_01_force_pending
  BEFORE INSERT ON public.directory_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.directory_entries_force_pending();

CREATE OR REPLACE FUNCTION public.neighborhood_listings_force_pending()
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
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_neighborhood_listings_01_force_pending ON public.neighborhood_listings;
CREATE TRIGGER trg_neighborhood_listings_force_pending
  BEFORE INSERT ON public.neighborhood_listings
  FOR EACH ROW
  EXECUTE FUNCTION public.neighborhood_listings_force_pending();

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

DROP TRIGGER IF EXISTS trg_directory_entries_touch_updated_at ON public.directory_entries;
CREATE TRIGGER trg_directory_entries_touch_updated_at
  BEFORE UPDATE ON public.directory_entries
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();

DROP TRIGGER IF EXISTS trg_neighborhood_listings_touch_updated_at ON public.neighborhood_listings;
CREATE TRIGGER trg_neighborhood_listings_touch_updated_at
  BEFORE UPDATE ON public.neighborhood_listings
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- E) RLS: default deny; public reads only via approved-row views; anon insert only.
-- ---------------------------------------------------------------------------
ALTER TABLE public.directory_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.neighborhood_listings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_vouches ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.directory_entries FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.neighborhood_listings FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.community_vouches FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT ON TABLE public.directory_entries TO anon, authenticated;
GRANT SELECT, INSERT ON TABLE public.neighborhood_listings TO anon, authenticated;
GRANT SELECT, INSERT ON TABLE public.community_vouches TO anon, authenticated;

-- No direct public SELECT on base tables (use views below). Inserts only.
DROP POLICY IF EXISTS directory_entries_insert ON public.directory_entries;
CREATE POLICY directory_entries_insert ON public.directory_entries
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')
  AND entry_type IN ('service', 'food', 'circle')
  AND status = 'pending_review'
  AND vouch_count = 0
  AND (entry_type <> 'food' OR safety_confirmed = true)
);

DROP POLICY IF EXISTS neighborhood_listings_insert ON public.neighborhood_listings;
CREATE POLICY neighborhood_listings_insert ON public.neighborhood_listings
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND sector_code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')
  AND listing_type IN ('offer', 'request', 'exchange')
  AND status = 'pending_review'
);

-- Vouches: insert allowed (device-hash only). No select/update/delete for anon/authenticated.
DROP POLICY IF EXISTS community_vouches_insert ON public.community_vouches;
CREATE POLICY community_vouches_insert ON public.community_vouches
FOR INSERT TO anon, authenticated
WITH CHECK (
  tenant_id = 'cairo_dar_el_salam'
  AND voucher_hash IS NOT NULL
  AND length(voucher_hash) >= 16
);

-- ---------------------------------------------------------------------------
-- F) Public-safe views (approved rows only; no reporter_hash / voucher_hash).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_public_directory AS
SELECT
  entry_id,
  tenant_id,
  sector_code,
  entry_type,
  category,
  display_name_ar,
  description_ar,
  public_phone,
  contact_channel,
  available_now,
  safety_confirmed,
  vouch_count,
  (vouch_count >= 3) AS community_verified,
  created_at,
  updated_at
FROM public.directory_entries
WHERE status = 'approved';

CREATE OR REPLACE VIEW public.v_public_neighborhood_listings AS
SELECT
  listing_id,
  tenant_id,
  sector_code,
  listing_type,
  title_ar,
  description_ar,
  public_phone,
  contact_channel,
  available_now,
  created_at,
  updated_at
FROM public.neighborhood_listings
WHERE status IN ('approved', 'fulfilled');

REVOKE ALL ON TABLE public.v_public_directory FROM PUBLIC;
REVOKE ALL ON TABLE public.v_public_neighborhood_listings FROM PUBLIC;
GRANT SELECT ON TABLE public.v_public_directory TO anon, authenticated;
GRANT SELECT ON TABLE public.v_public_neighborhood_listings TO anon, authenticated;

COMMIT;
