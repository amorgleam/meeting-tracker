// ==============================================================================
// ADMIN GOVERNANCE ROUTES (src/routes/admin.js)
// Strictly Admin-only system operations (e.g. reset meetings & tasks cleanly).
// ==============================================================================

const express = require('express');
const router = express.Router();
const db = require('../db');
const { verifyToken, requireRole } = require('../auth');
const { broadcast } = require('../websocket');
const { recordAccountActivity } = require('../utils/accountActivity');

// POST /api/v1/admin/reset-docket - Soft-deletes all meetings, tasks, and activity logs; keeps all members intact
router.post('/reset-docket', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  const now = new Date().toISOString();
  try {
    if (db.isInMemoryFallback()) {
      for (const [id, m] of db.memoryStore.meetings.entries()) {
        if (!m.is_deleted) {
          db.memoryStore.meetings.set(id, {
            ...m,
            is_deleted: true,
            updated_at: now,
            version: (m.version || 1) + 1,
            device_id: 'SERVER_RESET',
          });
        }
      }
      for (const [id, t] of db.memoryStore.tasks.entries()) {
        if (!t.is_deleted) {
          db.memoryStore.tasks.set(id, {
            ...t,
            is_deleted: true,
            updated_at: now,
            version: (t.version || 1) + 1,
            device_id: 'SERVER_RESET',
          });
        }
      }
      for (const [id, a] of db.memoryStore.activity_logs.entries()) {
        if (!a.is_deleted) {
          db.memoryStore.activity_logs.set(id, {
            ...a,
            is_deleted: true,
            updated_at: now,
            version: (a.version || 1) + 1,
            device_id: 'SERVER_RESET',
          });
        }
      }
    } else {
      await db.query(
        `UPDATE activity_logs
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = 'SERVER_RESET'
          WHERE is_deleted = FALSE;`
      );
      await db.query(
        `UPDATE tasks
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = 'SERVER_RESET'
          WHERE is_deleted = FALSE;`
      );
      await db.query(
        `UPDATE meetings
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = 'SERVER_RESET'
          WHERE is_deleted = FALSE;`
      );
    }

    await recordAccountActivity({
      actorUserId: req.user.id,
      actorEmail: req.user.email,
      actorName: req.user.name,
      actorRole: req.user.role,
      actionType: 'DOCKET_RESET',
      targetInfo: 'meetings, tasks, activity_logs',
      details: 'Admin cleared past meetings and tasks for a fresh start (member data preserved).',
      deviceId: req.headers['x-device-id'] || '',
      platform: req.headers['x-device-platform'] || '',
      req,
    });

    broadcast('entity_updated', { entity_type: 'docket_reset', timestamp: now });

    res.json({
      status: 'ok',
      message: 'All past meetings and tasks cleared. Institutional members preserved.',
      reset_at: now,
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

module.exports = router;

