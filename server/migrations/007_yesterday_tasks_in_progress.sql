-- ==============================================================================
-- MIGRATION 007: MOVE ALL YESTERDAY (2026-12-08) TASKS TO 'In Progress'
-- Updates all non-deleted tasks & subtasks from the 2026-12-08 session to
-- 'In Progress' once, bumping version, updated_at, and device_id so all
-- connected Web & Windows clients immediately pull the updated state.
-- ==============================================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'yesterday_2026_12_08_tasks_in_progress_v1') THEN
    UPDATE tasks
       SET status = 'In Progress',
           updated_at = CURRENT_TIMESTAMP,
           version = COALESCE(version, 1) + 1,
           device_id = 'SERVER_ADMIN_UPDATE'
     WHERE is_deleted = FALSE
       AND status = 'Pending'
       AND (
             meeting_id = '0f26642f-b6f7-4be7-8fa3-a9dc99542a6b'
             OR (created_at >= TIMESTAMPTZ '2026-12-08 00:00:00+00'
                 AND created_at < TIMESTAMPTZ '2026-12-09 00:00:00+00')
           );

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('yesterday_2026_12_08_tasks_in_progress_v1', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
