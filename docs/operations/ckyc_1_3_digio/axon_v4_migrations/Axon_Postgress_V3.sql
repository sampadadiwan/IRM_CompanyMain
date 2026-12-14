ALTER TABLE request_registry ADD COLUMN consent_timestamp VARCHAR(20);
ALTER TABLE request_registry ADD COLUMN consent_template_id VARCHAR(50);
ALTER TABLE face_match_registry ADD COLUMN next_retry_at bigint;

ALTER TABLE ckyc_upload ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE ckyc_upload ADD COLUMN next_retry_at BIGINT;
ALTER TABLE ckyc_download ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE ckyc_download ADD COLUMN next_retry_at BIGINT;