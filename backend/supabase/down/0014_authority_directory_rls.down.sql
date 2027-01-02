-- Rollback for 0014_authority_directory_rls.sql
BEGIN;

DROP POLICY IF EXISTS authority_directory_public_read ON public.authority_directory;

COMMIT;
