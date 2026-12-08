-- Account lockout support for ckyc_users
ALTER TABLE ckyc_users ADD COLUMN IF NOT EXISTS failed_login_attempts INT NOT NULL DEFAULT 0;
ALTER TABLE ckyc_users ADD COLUMN IF NOT EXISTS account_locked_until TIMESTAMP(6);

-- Per-user billing auth key support
ALTER TABLE ckyc_users ADD COLUMN IF NOT EXISTS billing_auth_key VARCHAR(256);
