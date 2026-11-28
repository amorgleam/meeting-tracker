-- ==============================================================================
-- MIGRATION 005: REMOVE THE LAST TEST MEETING (ONE-TIME)
-- Soft-deletes only the most recent active meeting and its tasks/logs so synced
-- desktop and web clients remove it cleanly on next sync.
-- ==============================================================================

DO $$
DECLARE
  last_meet_id VARCHAR(64);
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'remove_last_test_meeting_2026_11_28') THEN
    SELECT id INTO last_meet_id
      FROM meetings
     WHERE is_deleted = FALSE
     ORDER BY created_at DESC, meeting_date DESC
     LIMIT 1;

    IF last_meet_id IS NOT NULL THEN
      UPDATE activity_logs
         SET is_deleted = TRUE,
             updated_at = CURRENT_TIMESTAMP,
             version = version + 1,
             device_id = 'SERVER_RESET'
       WHERE meeting_id = last_meet_id AND is_deleted = FALSE;

      UPDATE tasks
         SET is_deleted = TRUE,
             updated_at = CURRENT_TIMESTAMP,
             version = version + 1,
             device_id = 'SERVER_RESET'
       WHERE meeting_id = last_meet_id AND is_deleted = FALSE;

      UPDATE meetings
         SET is_deleted = TRUE,
             updated_at = CURRENT_TIMESTAMP,
             version = version + 1,
             device_id = 'SERVER_RESET'
       WHERE id = last_meet_id;
    END IF;

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('remove_last_test_meeting_2026_11_28', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
