-- ==============================================================================
-- MIGRATION 010: ADD meeting_type ('MANAGEMENT' | 'PRINCIPAL') & MARK DEC 12
-- Separates Management Meetings (M) from Meetings with Principal (P), and
-- marks the December 12, 2026 meeting as a Principal meeting ('PRINCIPAL').
-- ==============================================================================

ALTER TABLE meetings
  ADD COLUMN IF NOT EXISTS meeting_type TEXT NOT NULL DEFAULT 'MANAGEMENT';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'set_dec12_principal_meeting_v1') THEN
    UPDATE meetings
       SET meeting_type = 'PRINCIPAL',
           updated_at = CURRENT_TIMESTAMP,
           version = COALESCE(version, 1) + 1,
           device_id = 'SERVER_ADMIN_UPDATE'
     WHERE id = 'b607ebbe-fe39-4314-a76a-759d53122a55'
        OR (meeting_date >= TIMESTAMPTZ '2026-12-12 00:00:00+00'
            AND meeting_date < TIMESTAMPTZ '2026-12-13 00:00:00+00')
        OR LOWER(COALESCE(title, '')) LIKE '%principal%';

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('set_dec12_principal_meeting_v1', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
