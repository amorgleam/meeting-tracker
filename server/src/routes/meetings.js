// ==============================================================================
// MEETINGS ROUTES (src/routes/meetings.js)
// ==============================================================================

const express = require('express');
const router = express.Router();
const db = require('../db');
const { verifyToken, requireRole } = require('../auth');
const { broadcast } = require('../websocket');
const { recordAccountActivity } = require('../utils/accountActivity');
const { v4: uuidv4 } = require('uuid');

// GET /api/v1/meetings - List meetings
router.get('/', async (req, res) => {
  try {
    let meetings = [];
    if (db.isInMemoryFallback()) {
      meetings = Array.from(db.memoryStore.meetings.values())
        .filter(m => !m.is_deleted)
        .sort((a, b) => new Date(b.meeting_date) - new Date(a.meeting_date));
    } else {
      const result = await db.query('SELECT * FROM meetings WHERE is_deleted = FALSE ORDER BY meeting_date DESC;');
      meetings = result.rows;
    }
    res.json(meetings);
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// DELETE /api/v1/meetings/last - Admin Only: Delete the most recent meeting and its tasks/logs
router.delete('/last', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  const now = new Date().toISOString();
  const deviceId = req.headers['x-device-id'] || 'SERVER_ADMIN';
  try {
    let target = null;

    if (db.isInMemoryFallback()) {
      const candidates = Array.from(db.memoryStore.meetings.values())
        .filter(m => !m.is_deleted)
        .sort((a, b) => {
          const c = new Date(b.created_at || b.meeting_date) - new Date(a.created_at || a.meeting_date);
          return c !== 0 ? c : new Date(b.meeting_date) - new Date(a.meeting_date);
        });
      target = candidates[0] || null;

      if (!target) {
        return res.status(404).json({ error: 'Not Found', message: 'No meetings found to delete.' });
      }

      db.memoryStore.meetings.set(target.id, {
        ...target,
        is_deleted: true,
        updated_at: now,
        version: (target.version || 1) + 1,
        device_id: deviceId,
      });

      for (const [tid, t] of db.memoryStore.tasks.entries()) {
        if (t.meeting_id === target.id && !t.is_deleted) {
          db.memoryStore.tasks.set(tid, {
            ...t,
            is_deleted: true,
            updated_at: now,
            version: (t.version || 1) + 1,
            device_id: deviceId,
          });
        }
      }

      for (const [aid, a] of db.memoryStore.activity_logs.entries()) {
        if (a.meeting_id === target.id && !a.is_deleted) {
          db.memoryStore.activity_logs.set(aid, {
            ...a,
            is_deleted: true,
            updated_at: now,
            version: (a.version || 1) + 1,
            device_id: deviceId,
          });
        }
      }
    } else {
      const findRes = await db.query(
        'SELECT * FROM meetings WHERE is_deleted = FALSE ORDER BY created_at DESC, meeting_date DESC LIMIT 1;'
      );
      target = findRes.rows[0] || null;
      if (!target) {
        return res.status(404).json({ error: 'Not Found', message: 'No meetings found to delete.' });
      }

      await db.query(
        `UPDATE activity_logs
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE meeting_id = $1 AND is_deleted = FALSE;`,
        [target.id, deviceId]
      );
      await db.query(
        `UPDATE tasks
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE meeting_id = $1 AND is_deleted = FALSE;`,
        [target.id, deviceId]
      );
      await db.query(
        `UPDATE meetings
            SET is_deleted = TRUE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE id = $1;`,
        [target.id, deviceId]
      );
    }

    await recordAccountActivity({
      actorUserId: req.user.id,
      actorEmail: req.user.email,
      actorName: req.user.name,
      actorRole: req.user.role,
      actionType: 'MEETING_DELETED',
      targetInfo: target.title || target.id,
      details: `Admin deleted last meeting "${target.title || target.id}".`,
      deviceId,
      platform: req.headers['x-device-platform'] || '',
      req,
    });

    broadcast('entity_updated', {
      entity_type: 'meeting',
      payload: { ...target, is_deleted: true, updated_at: now },
    });

    res.json({
      status: 'ok',
      deleted_meeting_id: target.id,
      title: target.title,
      deleted_at: now,
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// GET /api/v1/meetings/deleted-last - Admin Only: Check most recently deleted meeting available for Undo
router.get('/deleted-last', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  try {
    let target = null;
    if (db.isInMemoryFallback()) {
      const candidates = Array.from(db.memoryStore.meetings.values())
        .filter(m => m.is_deleted && m.device_id !== 'SERVER_RESET')
        .sort((a, b) => new Date(b.updated_at || b.created_at) - new Date(a.updated_at || a.created_at));
      target = candidates[0] || null;
    } else {
      const findRes = await db.query(
        `SELECT * FROM meetings
          WHERE is_deleted = TRUE AND COALESCE(device_id, '') != 'SERVER_RESET'
          ORDER BY updated_at DESC
          LIMIT 1;`
      );
      target = findRes.rows[0] || null;
    }
    res.json({ deleted_meeting: target });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// POST /api/v1/meetings/undo-last - Admin Only: Restore the last deleted meeting and its tasks/logs
router.post('/undo-last', verifyToken, requireRole(['ADMIN']), async (req, res) => {
  const now = new Date().toISOString();
  const deviceId = req.headers['x-device-id'] || 'SERVER_ADMIN';
  try {
    let target = null;

    if (db.isInMemoryFallback()) {
      const candidates = Array.from(db.memoryStore.meetings.values())
        .filter(m => m.is_deleted && m.device_id !== 'SERVER_RESET')
        .sort((a, b) => new Date(b.updated_at || b.created_at) - new Date(a.updated_at || a.created_at));
      target = candidates[0] || null;

      if (!target) {
        return res.status(404).json({ error: 'Not Found', message: 'No deleted meeting available to restore.' });
      }

      const restoredMeeting = {
        ...target,
        is_deleted: false,
        updated_at: now,
        version: (target.version || 1) + 1,
        device_id: deviceId,
      };
      db.memoryStore.meetings.set(target.id, restoredMeeting);
      target = restoredMeeting;

      for (const [tid, t] of db.memoryStore.tasks.entries()) {
        if (t.meeting_id === target.id && t.is_deleted) {
          db.memoryStore.tasks.set(tid, {
            ...t,
            is_deleted: false,
            updated_at: now,
            version: (t.version || 1) + 1,
            device_id: deviceId,
          });
        }
      }

      for (const [aid, a] of db.memoryStore.activity_logs.entries()) {
        if (a.meeting_id === target.id && a.is_deleted) {
          db.memoryStore.activity_logs.set(aid, {
            ...a,
            is_deleted: false,
            updated_at: now,
            version: (a.version || 1) + 1,
            device_id: deviceId,
          });
        }
      }
    } else {
      const findRes = await db.query(
        `SELECT * FROM meetings
          WHERE is_deleted = TRUE AND COALESCE(device_id, '') != 'SERVER_RESET'
          ORDER BY updated_at DESC
          LIMIT 1;`
      );
      target = findRes.rows[0] || null;
      if (!target) {
        return res.status(404).json({ error: 'Not Found', message: 'No deleted meeting available to restore.' });
      }

      await db.query(
        `UPDATE activity_logs
            SET is_deleted = FALSE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE meeting_id = $1 AND is_deleted = TRUE;`,
        [target.id, deviceId]
      );
      await db.query(
        `UPDATE tasks
            SET is_deleted = FALSE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE meeting_id = $1 AND is_deleted = TRUE;`,
        [target.id, deviceId]
      );
      const updRes = await db.query(
        `UPDATE meetings
            SET is_deleted = FALSE, updated_at = CURRENT_TIMESTAMP, version = version + 1, device_id = $2
          WHERE id = $1
          RETURNING *;`,
        [target.id, deviceId]
      );
      target = updRes.rows[0] || { ...target, is_deleted: false, updated_at: now };
    }

    await recordAccountActivity({
      actorUserId: req.user.id,
      actorEmail: req.user.email,
      actorName: req.user.name,
      actorRole: req.user.role,
      actionType: 'MEETING_RESTORED',
      targetInfo: target.title || target.id,
      details: `Admin restored deleted meeting "${target.title || target.id}".`,
      deviceId,
      platform: req.headers['x-device-platform'] || '',
      req,
    });

    broadcast('entity_updated', {
      entity_type: 'meeting',
      payload: target,
    });

    res.json({
      status: 'ok',
      restored_meeting: target,
      restored_at: now,
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// GET /api/v1/meetings/:id - Meeting details with tasks and activity log
router.get('/:id', async (req, res) => {
  const { id } = req.params;
  try {
    let meeting = null;
    let tasks = [];
    let activityLogs = [];

    if (db.isInMemoryFallback()) {
      meeting = db.memoryStore.meetings.get(id);
      tasks = Array.from(db.memoryStore.tasks.values()).filter(t => t.meeting_id === id && !t.is_deleted);
      activityLogs = Array.from(db.memoryStore.activity_logs.values()).filter(a => a.meeting_id === id);
    } else {
      const meetRes = await db.query('SELECT * FROM meetings WHERE id = $1 AND is_deleted = FALSE;', [id]);
      meeting = meetRes.rows[0];

      if (meeting) {
        const taskRes = await db.query('SELECT * FROM tasks WHERE meeting_id = $1 AND is_deleted = FALSE ORDER BY order_index ASC;', [id]);
        tasks = taskRes.rows;

        const actRes = await db.query('SELECT * FROM activity_logs WHERE meeting_id = $1 ORDER BY timestamp DESC;', [id]);
        activityLogs = actRes.rows;
      }
    }

    if (!meeting) {
      return res.status(404).json({ error: 'Not Found', message: 'Meeting session not found.' });
    }

    res.json({
      ...meeting,
      tasks,
      activity_logs: activityLogs
    });
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

// POST /api/v1/meetings - Convene formal meeting
router.post('/', verifyToken, requireRole(['ADMIN', 'SECRETARY']), async (req, res) => {
  const { meeting_date, title, attendee_member_ids, notes, device_id, meeting_type } = req.body;

  if (!meeting_date) {
    return res.status(400).json({ error: 'Bad Request', message: 'meeting_date is required to convene a session.' });
  }

  const normalizedType =
    (meeting_type || '').toUpperCase() === 'PRINCIPAL' || (title || '').toLowerCase().includes('principal')
      ? 'PRINCIPAL'
      : 'MANAGEMENT';

  const id = uuidv4();
  const now = new Date().toISOString();
  const meeting = {
    id,
    meeting_date: new Date(meeting_date).toISOString(),
    title: title || (normalizedType === 'PRINCIPAL'
      ? `Meeting with Principal - ${meeting_date.substring(0, 10)}`
      : `Executive Session - ${meeting_date.substring(0, 10)}`),
    attendee_member_ids: attendee_member_ids || [],
    status: 'In Progress',
    notes: notes || '',
    meeting_type: normalizedType,
    created_at: now,
    updated_at: now,
    version: 1,
    is_deleted: false,
    device_id: device_id || 'SERVER'
  };

  try {
    if (db.isInMemoryFallback()) {
      db.memoryStore.meetings.set(id, meeting);
    } else {
      await db.query(`
        INSERT INTO meetings (id, meeting_date, title, attendee_member_ids, status, notes, meeting_type, created_at, updated_at, version, is_deleted, device_id)
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12);
      `, [
        meeting.id,
        meeting.meeting_date,
        meeting.title,
        JSON.stringify(meeting.attendee_member_ids),
        meeting.status,
        meeting.notes,
        meeting.meeting_type,
        meeting.created_at,
        meeting.updated_at,
        meeting.version,
        meeting.is_deleted,
        meeting.device_id
      ]);
    }

    broadcast('entity_updated', { entity_type: 'meeting', payload: meeting });
    res.status(201).json(meeting);
  } catch (err) {
    res.status(500).json({ error: 'Internal Server Error', message: err.message });
  }
});

module.exports = router;
