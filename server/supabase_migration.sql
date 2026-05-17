-- ============================================================
-- SecureChat — Supabase Migration (MongoDB → PostgreSQL)
-- Run this in: Supabase Dashboard → SQL Editor → New Query
-- ============================================================

-- Users table
CREATE TABLE IF NOT EXISTS users (
  id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username               TEXT UNIQUE NOT NULL,
  email                  TEXT UNIQUE NOT NULL,
  password               TEXT NOT NULL,
  avatar_color           TEXT NOT NULL DEFAULT '#00B894',
  is_online              BOOLEAN NOT NULL DEFAULT FALSE,
  last_seen              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  -- E2EE fields
  public_key             TEXT,                  -- JWK (JSON) of RSA-OAEP-2048 public key
  encrypted_private_key  TEXT,                  -- AES-GCM(privKey, kek) base64 blob (iv|ciphertext|tag)
  key_salt               TEXT,                  -- 16-byte salt (base64) for PBKDF2
  hmac_secret            TEXT,                  -- 32-byte secret (hex) for request signing
  created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- For existing databases, add columns if missing
ALTER TABLE users ADD COLUMN IF NOT EXISTS public_key             TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS encrypted_private_key  TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS key_salt               TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS hmac_secret            TEXT;

CREATE INDEX IF NOT EXISTS idx_users_is_online ON users(is_online);
CREATE INDEX IF NOT EXISTS idx_users_email     ON users(email);

-- Groups table
CREATE TABLE IF NOT EXISTS groups (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name          TEXT NOT NULL,
  admin_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  avatar_color  TEXT NOT NULL DEFAULT '#6C5CE7',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Group members junction table
CREATE TABLE IF NOT EXISTS group_members (
  group_id    UUID NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  joined_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (group_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_group_members_user ON group_members(user_id);

-- Messages table
-- receiver_id can point to a user OR a group (no FK constraint by design)
-- ciphertext / iv / auth_tag are produced CLIENT-SIDE (true E2EE) — server cannot decrypt
-- encrypted_keys is a JSON map {userId: RSA-OAEP-wrapped AES key} so each recipient can unwrap
CREATE TABLE IF NOT EXISTS messages (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  receiver_id         UUID NOT NULL,
  is_group            BOOLEAN NOT NULL DEFAULT FALSE,
  ciphertext          TEXT NOT NULL,
  iv                  TEXT NOT NULL,
  auth_tag            TEXT NOT NULL,
  encrypted_keys      JSONB NOT NULL DEFAULT '{}'::jsonb,
  nonce               TEXT UNIQUE NOT NULL,
  message_timestamp   BIGINT NOT NULL,
  read                BOOLEAN NOT NULL DEFAULT FALSE,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- For existing databases, add column if missing
ALTER TABLE messages ADD COLUMN IF NOT EXISTS encrypted_keys JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE INDEX IF NOT EXISTS idx_messages_nonce        ON messages(nonce);
CREATE INDEX IF NOT EXISTS idx_messages_conversation ON messages(sender_id, receiver_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_receiver     ON messages(receiver_id, created_at DESC);

-- Audit logs table
CREATE TABLE IF NOT EXISTS audit_logs (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event       TEXT NOT NULL,
  user_id     UUID REFERENCES users(id) ON DELETE SET NULL,
  username    TEXT,
  ip          TEXT,
  details     JSONB DEFAULT '{}',
  timestamp   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_timestamp ON audit_logs(timestamp DESC);

-- Auto-update updated_at on users and groups
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS users_updated_at ON users;
CREATE TRIGGER users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();

DROP TRIGGER IF EXISTS groups_updated_at ON groups;
CREATE TRIGGER groups_updated_at
  BEFORE UPDATE ON groups
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- Disable Row Level Security on all tables
-- (We use our own JWT auth in the Node.js layer)
ALTER TABLE users        DISABLE ROW LEVEL SECURITY;
ALTER TABLE groups       DISABLE ROW LEVEL SECURITY;
ALTER TABLE group_members DISABLE ROW LEVEL SECURITY;
ALTER TABLE messages     DISABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs   DISABLE ROW LEVEL SECURITY;
