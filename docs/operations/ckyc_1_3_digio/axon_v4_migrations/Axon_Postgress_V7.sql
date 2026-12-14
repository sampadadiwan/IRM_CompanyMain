CREATE TABLE IF NOT EXISTS client_credentials (
    id VARCHAR(100) NOT NULL PRIMARY KEY,
    created_at TIMESTAMP(6) NOT NULL,
    updated_at TIMESTAMP(6),
    client_id VARCHAR(100) NOT NULL UNIQUE,
    client_secret VARCHAR(256) NOT NULL,
    linked_user_id VARCHAR(100),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_client_credentials_user FOREIGN KEY (linked_user_id) REFERENCES ckyc_users(id)
);

CREATE INDEX idx_client_credentials_client_id ON client_credentials (client_id);

ALTER TABLE ckyc_data_registry ADD COLUMN processed_file_name VARCHAR(255) DEFAULT NULL;
