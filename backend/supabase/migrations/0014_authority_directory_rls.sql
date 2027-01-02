-- Ensure RLS is enabled on public.authority_directory (public emergency directory, read-only)
BEGIN;

ALTER TABLE public.authority_directory ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS authority_directory_public_read ON public.authority_directory;
CREATE POLICY authority_directory_public_read
  ON public.authority_directory
  FOR SELECT TO anon, authenticated
  USING (true);

COMMIT;
