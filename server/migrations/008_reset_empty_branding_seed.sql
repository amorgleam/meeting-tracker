-- ==============================================================================
-- MIGRATION 008: CLEAR ACCIDENTAL EMPTY DEFAULT BRANDING PLACEHOLDER
-- If institutional_branding was accidentally initialized with null letterhead
-- and default #1F3A5F primary color before Desktop uploaded its custom banner,
-- remove that empty placeholder once so Desktop's real banner seeds cleanly.
-- ==============================================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'clear_empty_default_branding_2026_12_09') THEN
    DELETE FROM app_settings
     WHERE key = 'institutional_branding'
       AND (value::jsonb ->> 'letterhead_base64') IS NULL
       AND COALESCE(value::jsonb ->> 'primary_color_hex', '#1F3A5F') = '#1F3A5F';

    INSERT INTO app_settings (key, value, updated_at, updated_by)
    VALUES ('clear_empty_default_branding_2026_12_09', 'APPLIED', CURRENT_TIMESTAMP, 'SYSTEM_MIGRATION')
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;
