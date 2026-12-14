CREATE TABLE IF NOT EXISTS ckyc_config (
    id VARCHAR(100) NOT NULL PRIMARY KEY,
    value TEXT,
    last_active TIMESTAMP(6),
    dashboard_updatable BOOLEAN NOT NULL DEFAULT FALSE,
    last_updated_by VARCHAR(100),
    help_text TEXT,
    createdat TIMESTAMP(6) DEFAULT CURRENT_TIMESTAMP,
    updatedat TIMESTAMP(6) DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE FUNCTION config_set_updatedat()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updatedat = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_config_set_updatedat
    BEFORE UPDATE ON ckyc_config
    FOR EACH ROW
    EXECUTE FUNCTION config_set_updatedat();

INSERT INTO ckyc_config (id, value, dashboard_updatable, help_text)
VALUES (
    'probable_match_decision_expiry_days',
    '12',
    TRUE,
    'Number of days after which a CKYC upload awaiting a probable-match decision is treated as expired.'
);

INSERT INTO ckyc_config (id, value, dashboard_updatable, help_text)
VALUES (
    'probable_match_auto_retry_enabled',
    'false',
    TRUE,
    'When true, an expired probable-match decision auto-retries the CKYC upload (up to probable_match_max_auto_retries) instead of failing the request.'
);

INSERT INTO ckyc_config (id, value, dashboard_updatable, help_text)
VALUES (
    'probable_match_max_auto_retries',
    '2',
    TRUE,
    'Maximum number of automatic CKYC upload retries after a probable-match decision expires, before the request is failed.'
);

ALTER TABLE customer_registry ADD COLUMN IF NOT EXISTS probable_match_auto_retry_count INT DEFAULT 0;


CREATE TABLE IF NOT EXISTS service_health_check (
    service_name VARCHAR(50) NOT NULL,
    server_role VARCHAR(50) NOT NULL,
    endpoint VARCHAR(100) NOT NULL,
    status VARCHAR(10),
    last_checked_at TIMESTAMP(6),
    last_active_time TIMESTAMP(6),
    error_message VARCHAR(1000),
    details VARCHAR(2000),
    PRIMARY KEY (service_name, server_role, endpoint)
);


CREATE INDEX idx_service_health_check_status ON service_health_check (status);
CREATE INDEX idx_service_health_check_service_name ON service_health_check (service_name);
CREATE INDEX idx_service_health_check_server_role ON service_health_check (server_role);
