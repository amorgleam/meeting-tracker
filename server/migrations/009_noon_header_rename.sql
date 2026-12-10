-- ==============================================================================
-- MIGRATION 009: RENAME LETTERHEAD HEADER TO "NOON INSTITUTE MANAGEMENT COMMITTEE"
-- and remove the "Office of the Secretariat & Executive Council" sub-header.
-- ==============================================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'noon_header_rename_2026_12_09') THEN
    UPDATE app_settings
       SET value = (
             value::jsonb
             || jsonb_build_object('organization_name', 'NOON INSTITUTE MANAGEMENT COMMITTEE')
             || jsonb_build_object('organization_subtitle', '')
           )::text,
           updated_at = CURRENT_TIMESTAMP
     WHERE key = 'institutional_branding';

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('noon_header_rename_2026_12_09', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
