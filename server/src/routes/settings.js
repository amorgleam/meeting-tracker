// ==============================================================================
// INSTITUTIONAL SETTINGS ROUTES (src/routes/settings.js)
// Governs global institutional settings: completion rule, theme colors,
// organization header, and letterhead synced globally across all users/devices.
// Theme & branding updates are strictly restricted to ADMIN accounts.
// ==============================================================================

const express = require('express');
const router = express.Router();
const db = require('../db');
const { verifyToken, requireRole } = require('../auth');
const { broadcast } = require('../websocket');

async function getSettingByKey(key) {
  if (db.isInMemoryFallback()) {
    return db.memoryStore.app_settings.get(key) || null;
  }
  const result = await db.query('SELECT * FROM app_settings WHERE key = $1;', [key]);
  return result.rows[0] || null;
}

async function upsertSetting(key, value, updatedBy, nowIso) {
  if (db.isInMemoryFallback()) {
    db.memoryStore.app_settings.set(key, {
      key,
      value,
      updated_at: nowIso,
      updated_by: updatedBy,
    });
    return;
  }
  await db.query(
    `
      INSERT INTO app_settings (key, value, updated_at, updated_by)
      VALUES ($1, $2, $3, $4)
      ON CONFLICT (key) DO UPDATE
      SET value = EXCLUDED.value, updated_at = EXCLUDED.updated_at, updated_by = EXCLUDED.updated_by;
    `,
    [key, value, nowIso, updatedBy]
  );
}

function parseBrandingRecord(record) {
  if (!record || !record.value) return null;
  try {
    const parsed = typeof record.value === 'string' ? JSON.parse(record.value) : record.value;
    if (parsed && typeof parsed === 'object') return parsed;
  } catch (_) {}
  return null;
}

// GET /api/v1/settings - Public so Login screen, Mobile & Member accounts all receive global theme & letterhead
router.get('/', async (req, res) => {
  try {
    const ruleRecord = await getSettingByKey('completion_rule');
    const brandingRecord = await getSettingByKey('institutional_branding');

    const rule = ruleRecord ? ruleRecord.value : (process.env.DEFAULT_COMPLETION_RULE || 'ModeA_Strict');
    const branding = parseBrandingRecord(brandingRecord);

    res.json({
      completion_rule: rule,
      branding_configured: Boolean(branding),
      branding: branding || null,
      updated_at:
        (brandingRecord && brandingRecord.updated_at) ||
        (ruleRecord && ruleRecord.updated_at) ||
        new Date().toISOString(),
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// PUT /api/v1/settings - Admin only (Completion Rule)
router.put('/', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  const { completion_rule } = req.body;

  if (!completion_rule || !['ModeA_Strict', 'ModeB_Relaxed'].includes(completion_rule)) {
    return res.status(400).json({
      error: 'Bad Request',
      message: 'Invalid completion_rule. Allowed values are "ModeA_Strict" or "ModeB_Relaxed".',
    });
  }

  const now = new Date().toISOString();
  try {
    await upsertSetting('completion_rule', completion_rule, req.user.name, now);

    const brandingRecord = await getSettingByKey('institutional_branding');
    const branding = parseBrandingRecord(brandingRecord);

    broadcast('settings_updated', {
      completion_rule,
      branding_configured: Boolean(branding),
      branding: branding || null,
      updated_at: now,
      updated_by: req.user.name,
    });

    res.json({
      status: 'success',
      completion_rule,
      branding_configured: Boolean(branding),
      branding: branding || null,
      updated_at: now,
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// PUT /api/v1/settings/branding - Strictly ADMIN only (Theme Color, Organization Header & Letterhead)
router.put('/branding', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  const body = req.body || {};
  const hexPattern = /^#[0-9A-Fa-f]{6}$/;

  const primaryColorHex =
    typeof body.primary_color_hex === 'string' && hexPattern.test(body.primary_color_hex.trim())
      ? body.primary_color_hex.trim().toUpperCase()
      : '#1F3A5F';
  const accentColorHex =
    typeof body.accent_color_hex === 'string' && hexPattern.test(body.accent_color_hex.trim())
      ? body.accent_color_hex.trim().toUpperCase()
      : '#B8923A';

  const brandingPayload = {
    enable_letterhead: Boolean(body.enable_letterhead),
    letterhead_base64:
      typeof body.letterhead_base64 === 'string' && body.letterhead_base64.length > 0
        ? body.letterhead_base64
        : null,
    letterhead_alignment:
      typeof body.letterhead_alignment === 'string' && body.letterhead_alignment.trim().length > 0
        ? body.letterhead_alignment.trim()
        : 'FULL_WIDTH',
    letterhead_height:
      typeof body.letterhead_height === 'number' && Number.isFinite(body.letterhead_height)
        ? body.letterhead_height
        : 70.0,
    organization_name:
      typeof body.organization_name === 'string' && body.organization_name.trim().length > 0
        ? body.organization_name.trim()
        : 'INSTITUTIONAL STEERING COMMITTEE',
    organization_subtitle:
      typeof body.organization_subtitle === 'string'
        ? body.organization_subtitle.trim()
        : 'Office of the Secretariat & Executive Council',
    primary_color_hex: primaryColorHex,
    accent_color_hex: accentColorHex,
    theme_palette_name:
      typeof body.theme_palette_name === 'string' && body.theme_palette_name.trim().length > 0
        ? body.theme_palette_name.trim()
        : 'Custom Institutional Palette',
  };

  const now = new Date().toISOString();
  try {
    await upsertSetting('institutional_branding', JSON.stringify(brandingPayload), req.user.name, now);

    if (body.completion_rule && ['ModeA_Strict', 'ModeB_Relaxed'].includes(body.completion_rule)) {
      await upsertSetting('completion_rule', body.completion_rule, req.user.name, now);
    }

    const ruleRecord = await getSettingByKey('completion_rule');
    const rule = ruleRecord ? ruleRecord.value : 'ModeA_Strict';

    broadcast('settings_updated', {
      completion_rule: rule,
      branding_configured: true,
      branding: brandingPayload,
      updated_at: now,
      updated_by: req.user.name,
    });

    res.json({
      status: 'success',
      completion_rule: rule,
      branding_configured: true,
      branding: brandingPayload,
      updated_at: now,
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

module.exports = router;
