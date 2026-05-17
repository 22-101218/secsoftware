-- ============================================================
-- Wipe data for E2EE migration
-- Run this in Supabase SQL Editor BEFORE the schema additions
-- if you have existing accounts created under the old server-side
-- encryption model. Those accounts cannot be migrated because
-- their keypair was never generated (the server never had the
-- plaintext password to derive a KEK from).
-- ============================================================

TRUNCATE TABLE messages       RESTART IDENTITY CASCADE;
TRUNCATE TABLE group_members  RESTART IDENTITY CASCADE;
TRUNCATE TABLE groups         RESTART IDENTITY CASCADE;
TRUNCATE TABLE audit_logs     RESTART IDENTITY CASCADE;
TRUNCATE TABLE users          RESTART IDENTITY CASCADE;
