ALTER TABLE user_profile ADD COLUMN designation VARCHAR(100) DEFAULT NULL;
ALTER TABLE user_profile ADD COLUMN emp_code VARCHAR(100) DEFAULT NULL;
ALTER TABLE user_profile ADD COLUMN profile_photo VARCHAR(100) DEFAULT NULL;

ALTER TABLE register_bulk_job ADD COLUMN bulk_request_type VARCHAR(50) DEFAULT NULL;
ALTER TABLE register_bulk_job ADD COLUMN bulk_request_meta text DEFAULT NULL;

ALTER TABLE customer_registry ADD COLUMN processed_at_ms BIGINT DEFAULT 0 NOT NULL;

ALTER TABLE customer_registry ADD COLUMN next_retry_at BIGINT;

ALTER TABLE customer_registry ADD COLUMN ckyc_no VARCHAR(20);
ALTER TABLE ckyc_upload ADD COLUMN ckycnumber VARCHAR(20);


ALTER TABLE ckyc_data_registry
    ADD COLUMN unsolicited_notification_json VARCHAR(700),
    ADD COLUMN kyc_activation VARCHAR(50),
    ADD COLUMN last_kyc_update_date VARCHAR(100),
    ADD COLUMN kyc_update_date_provider VARCHAR(10);