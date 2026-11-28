-- ==============================================================================
-- MIGRATION 004: FRESH START - CLEAR PAST MEETINGS & TASKS (KEEP MEMBERS)
-- Runs once safely via app_settings guard so subsequent meetings remain intact.
-- Soft-deletes existing docket rows so connected desktop/web clients sync cleanly.
-- ==============================================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'fresh_start_2026_11_28') THEN
    UPDATE activity_logs
       SET is_deleted = TRUE,
           updated_at = CURRENT_TIMESTAMP,
           version = version + 1,
           device_id = 'SERVER_RESET'
     WHERE is_deleted = FALSE;

    UPDATE tasks
       SET is_deleted = TRUE,
           updated_at = CURRENT_TIMESTAMP,
           version = version + 1,
           device_id = 'SERVER_RESET'
     WHERE is_deleted = FALSE;

    UPDATE meetings
       SET is_deleted = TRUE,
           updated_at = CURRENT_TIMESTAMP,
           version = version + 1,
           device_id = 'SERVER_RESET'
     WHERE is_deleted = FALSE;

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('fresh_start_2026_11_28', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;

