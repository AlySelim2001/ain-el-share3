-- Rollback for 0012_directory_and_sharing.sql
BEGIN;

DROP VIEW IF EXISTS public.v_public_neighborhood_listings;
DROP VIEW IF EXISTS public.v_public_directory;

DROP TABLE IF EXISTS public.community_vouches;
DROP TABLE IF EXISTS public.neighborhood_listings;
DROP TABLE IF EXISTS public.directory_entries;

COMMIT;
