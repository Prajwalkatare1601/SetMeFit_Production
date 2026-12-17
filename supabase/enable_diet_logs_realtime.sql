-- ============================================================================
-- SetMeFit: Enable Supabase Realtime & Verify RLS for setmefit.diet_logs
-- Run this script in Supabase Dashboard -> SQL Editor
-- ============================================================================

-- 1. Ensure authenticated role has schema usage & CRUD privileges on setmefit.diet_logs
GRANT USAGE ON SCHEMA setmefit TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE setmefit.diet_logs TO authenticated;
GRANT ALL ON TABLE setmefit.diet_logs TO service_role;

-- 2. Replicate full row images so filtered UPDATE/DELETE Realtime events include user_id
ALTER TABLE setmefit.diet_logs REPLICA IDENTITY FULL;

-- 3. Add setmefit.diet_logs to the supabase_realtime publication (idempotent)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'setmefit'
      AND tablename = 'diet_logs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE setmefit.diet_logs;
  END IF;
END
$$;

-- 4. Enable Row Level Security and restrict access strictly to the record owner
ALTER TABLE setmefit.diet_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own diet logs" ON setmefit.diet_logs;
CREATE POLICY "Users can view own diet logs"
  ON setmefit.diet_logs
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert own diet logs" ON setmefit.diet_logs;
CREATE POLICY "Users can insert own diet logs"
  ON setmefit.diet_logs
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own diet logs" ON setmefit.diet_logs;
CREATE POLICY "Users can update own diet logs"
  ON setmefit.diet_logs
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete own diet logs" ON setmefit.diet_logs;
CREATE POLICY "Users can delete own diet logs"
  ON setmefit.diet_logs
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- 5. Verification: confirm setmefit.diet_logs appears in supabase_realtime
SELECT schemaname, tablename
FROM pg_publication_tables
WHERE pubname = 'supabase_realtime'
  AND schemaname = 'setmefit'
ORDER BY tablename;
