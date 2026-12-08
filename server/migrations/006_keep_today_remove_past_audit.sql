-- ==============================================================================
-- MIGRATION 006: KEEP TODAY (2026-12-08+) MEETING DATA & REMOVE PAST AUDIT
-- Preserves all members, user accounts, settings, and all meetings/tasks/logs
-- from 2026-12-08 onward (including today's deleted meeting so Undo works),
-- while removing all pre-2026-12-08 past audit records.
-- ==============================================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'remove_past_audit_before_2026_12_08') THEN
    -- 1. Remove past account activity audit entries prior to 2026-12-08
    DELETE FROM account_activities
     WHERE timestamp < TIMESTAMPTZ '2026-12-08 00:00:00+00';

    -- 2. Remove past docket activity logs prior to 2026-12-08 or tied to older meetings
    DELETE FROM activity_logs
     WHERE timestamp < TIMESTAMPTZ '2026-12-08 00:00:00+00'
        OR meeting_id IN (
             SELECT id FROM meetings
              WHERE created_at < TIMESTAMPTZ '2026-12-08 00:00:00+00'
                AND meeting_date < TIMESTAMPTZ '2026-12-08 00:00:00+00'
           );

    -- 3. Remove old deleted/past tasks from meetings prior to 2026-12-08
    DELETE FROM tasks
     WHERE created_at < TIMESTAMPTZ '2026-12-08 00:00:00+00'
       AND meeting_id IN (
             SELECT id FROM meetings
              WHERE created_at < TIMESTAMPTZ '2026-12-08 00:00:00+00'
                AND meeting_date < TIMESTAMPTZ '2026-12-08 00:00:00+00'
           );

    -- 4. Remove old deleted/past meetings prior to 2026-12-08
    DELETE FROM meetings
     WHERE created_at < TIMESTAMPTZ '2026-12-08 00:00:00+00'
       AND meeting_date < TIMESTAMPTZ '2026-12-08 00:00:00+00';

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('remove_past_audit_before_2026_12_08', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
