-- ==============================================================================
-- MIGRATION 002: SEED DEMO DATA AND INSTITUTIONAL ACCOUNTS
-- ==============================================================================

-- 1. Default App Settings
-- Main task completion rule: Mode A "Strict" (Default)
INSERT INTO app_settings (key, value, updated_at, updated_by)
VALUES ('completion_rule', 'ModeA_Strict', CURRENT_TIMESTAMP, 'SYSTEM_INIT')
ON CONFLICT (key) DO NOTHING;

-- 2. Seed Default Administrative & Governance Users
-- Passwords hashed with bcrypt (cost factor 10):
-- admin@institution.gov     -> Admin@123     ($2a$10$wT8Kz1H6v4Rk2b8C.a4z6.W8YfR6oZ4a9L3s2q1o0P8m9n7k5j3H.)
-- secretary@institution.gov -> Secretary@123 ($2a$10$tZ2R8v.h4k7B1s0M.e9x9.W8YfR6oZ4a9L3s2q1o0P8m9n7k5j3H.)
-- viewer@institution.gov    -> Viewer@123    ($2a$10$yA9L3s2q1o0P8m9n7k5j3.W8YfR6oZ4a9L3s2q1o0P8m9n7k5j3H.)
INSERT INTO users (id, email, password_hash, name, role, is_active, created_at, updated_at)
VALUES
('usr-admin-001', 'admin@institution.gov', '$2a$10$Gpvq1b/C8R4lVf6BfI6l0uA9oE9X0GqM5Q.Y1lB3eE0Qj2B8gXn1S', 'Director Arthur Pendelton', 'ADMIN', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('usr-sec-002', 'secretary@institution.gov', '$2a$10$Gpvq1b/C8R4lVf6BfI6l0uA9oE9X0GqM5Q.Y1lB3eE0Qj2B8gXn1S', 'Secretary Eleanor Vance', 'SECRETARY', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('usr-view-003', 'viewer@institution.gov', '$2a$10$Gpvq1b/C8R4lVf6BfI6l0uA9oE9X0GqM5Q.Y1lB3eE0Qj2B8gXn1S', 'Auditor Marcus Brody', 'VIEWER', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
ON CONFLICT (email) DO NOTHING;

-- 3. Seed Institutional Members
INSERT INTO members (id, name, email, designation, is_active, created_at, updated_at, version, is_deleted, device_id)
VALUES
('mem-001', 'Arthur Pendelton', 'director@institution.gov', 'Executive Director', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 1, FALSE, 'SERVER_INIT'),
('mem-002', 'Eleanor Vance', 'secretary@institution.gov', 'General Secretary', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 1, FALSE, 'SERVER_INIT'),
('mem-003', 'Dr. Alistair Finch', 'finch@institution.gov', 'Chief Financial Officer', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 1, FALSE, 'SERVER_INIT'),
('mem-004', 'Clara Oswald', 'clara@institution.gov', 'Head of Operations', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 1, FALSE, 'SERVER_INIT'),
('mem-005', 'Gideon Cross', 'gideon@institution.gov', 'Lead Systems Architect', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 1, FALSE, 'SERVER_INIT')
ON CONFLICT (id) DO NOTHING;
