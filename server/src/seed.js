// ==============================================================================
// DATABASE SEEDER (src/seed.js)
// Seeds default institutional accounts, settings, and initial docket items.
// ==============================================================================

const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const db = require('./db');

async function runSeed() {
  console.log('[SEED] Seeding institutional database accounts and demo records...');

  const passwordHash = await bcrypt.hash('Admin@123', 10);
  const secHash = await bcrypt.hash('Secretary@123', 10);
  const viewHash = await bcrypt.hash('Viewer@123', 10);

  // Populate memory store if fallback mode is active
  db.memoryStore.users.set('usr-admin-001', {
    id: 'usr-admin-001',
    email: 'admin@institution.gov',
    username: 'admin',
    password_hash: passwordHash,
    name: 'Director Arthur Pendelton',
    role: 'ADMIN',
    is_active: true,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
    is_deleted: false
  });

  db.memoryStore.users.set('usr-sec-002', {
    id: 'usr-sec-002',
    email: 'secretary@institution.gov',
    username: 'secretary',
    password_hash: secHash,
    name: 'Secretary Eleanor Vance',
    role: 'SECRETARY',
    is_active: true,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
    is_deleted: false
  });

  db.memoryStore.users.set('usr-view-003', {
    id: 'usr-view-003',
    email: 'viewer@institution.gov',
    username: 'viewer',
    password_hash: viewHash,
    name: 'Auditor Marcus Brody',
    role: 'VIEWER',
    is_active: true,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
    is_deleted: false
  });

  // Seed Members into memoryStore
  const members = [
    { id: 'mem-001', name: 'Arthur Pendelton', email: 'director@institution.gov', designation: 'Executive Director', is_active: true },
    { id: 'mem-002', name: 'Eleanor Vance', email: 'secretary@institution.gov', designation: 'General Secretary', is_active: true },
    { id: 'mem-003', name: 'Dr. Alistair Finch', email: 'finch@institution.gov', designation: 'Chief Financial Officer', is_active: true },
    { id: 'mem-004', name: 'Clara Oswald', email: 'clara@institution.gov', designation: 'Head of Operations', is_active: true },
    { id: 'mem-005', name: 'Gideon Cross', email: 'gideon@institution.gov', designation: 'Lead Systems Architect', is_active: true }
  ];
  for (const m of members) {
    db.memoryStore.members.set(m.id, {
      ...m,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
      version: 1,
      is_deleted: false,
      device_id: 'SERVER_INIT'
    });
  }

  // Also execute SQL seed if PostgreSQL pool is active
  const seedFile = path.join(__dirname, '..', 'migrations', '002_seed_demo_data.sql');
  if (fs.existsSync(seedFile)) {
    try {
      const sql = fs.readFileSync(seedFile, 'utf8');
      await db.query(sql);
      console.log('[SEED] SQL seed data applied.');
    } catch (err) {
      console.log('[SEED] Direct SQL skipped or handled by memory store:', err.message);
    }
  }

  // Ensure default seeded user hashes in PostgreSQL are real working bcrypt hashes
  // (only updates if missing or still holding the legacy migration placeholder hash)
  const legacyPlaceholderHash = '$2a$10$Gpvq1b/C8R4lVf6BfI6l0uA9oE9X0GqM5Q.Y1lB3eE0Qj2B8gXn1S';
  const defaultUsers = [
    { id: 'usr-admin-001', email: 'admin@institution.gov', username: 'admin', hash: passwordHash, name: 'Director Arthur Pendelton', role: 'ADMIN' },
    { id: 'usr-sec-002', email: 'secretary@institution.gov', username: 'secretary', hash: secHash, name: 'Secretary Eleanor Vance', role: 'SECRETARY' },
    { id: 'usr-view-003', email: 'viewer@institution.gov', username: 'viewer', hash: viewHash, name: 'Auditor Marcus Brody', role: 'VIEWER' },
  ];
  if (!db.isInMemoryFallback()) {
    for (const u of defaultUsers) {
      try {
        await db.query(
          `INSERT INTO users (id, email, username, password_hash, name, role, is_active, created_at, updated_at)
           VALUES ($1, $2, $3, $4, $5, $6, TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
           ON CONFLICT (email) DO UPDATE SET
             username = COALESCE(users.username, EXCLUDED.username),
             password_hash = CASE
               WHEN users.password_hash = $7 THEN EXCLUDED.password_hash
               ELSE users.password_hash
             END;`,
          [u.id, u.email, u.username, u.hash, u.name, u.role, legacyPlaceholderHash]
        );
      } catch (err) {
        console.warn(`[SEED USER WARNING] ${u.email}:`, err.message);
      }
    }
  }

  console.log('[SEED] Demo data initialization complete.');
}

if (require.main === module) {
  runSeed().then(() => process.exit(0)).catch(err => {
    console.error('[SEED FATAL]', err);
    process.exit(1);
  });
}

module.exports = { runSeed };
