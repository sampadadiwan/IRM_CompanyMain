-- 1. ckyc_batch_download
CREATE TABLE IF NOT EXISTS ckyc_batch_download (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    filename varchar(255),
    response text,
    status varchar(50)
);

CREATE INDEX IF NOT EXISTS idx_ckyc_batch_download_status ON ckyc_batch_download (status);


-- 2. ckyc_batch_upload
CREATE TABLE IF NOT EXISTS ckyc_batch_upload (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    filename varchar(255),
    response text,
    status varchar(50)
);

CREATE INDEX IF NOT EXISTS idx_ckyc_batch_upload_status ON ckyc_batch_upload (status);


-- 3. ckyc_data_registry
CREATE TABLE IF NOT EXISTS ckyc_data_registry (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    ckyc_data text
);


-- 4. ckyc_field_mapping
CREATE TABLE IF NOT EXISTS ckyc_field_mapping (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    active boolean,
    ckycfieldname varchar(100),
    presetmeta text,
    validator text
);


-- 5. down_stream_service_block
CREATE TABLE IF NOT EXISTS down_stream_service_block (
    lasterrorcode integer NOT NULL,
    serviceid varchar(255) NOT NULL,
    openuntil timestamp(6),
    PRIMARY KEY (lasterrorcode, serviceid)
);


-- 6. face_match_registry
CREATE TABLE IF NOT EXISTS face_match_registry (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    ckyc_id varchar(50) NOT NULL,
    match_score integer,
    retry_count integer,
    status varchar(255),
    upload_id varchar(50) NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_face_match_registry_status ON face_match_registry (status);
CREATE INDEX IF NOT EXISTS idx_face_match_registry_ckyc_id ON face_match_registry (ckyc_id);


-- 7. organization_unit
CREATE TABLE IF NOT EXISTS organization_unit (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    code varchar(50),
    name varchar(50),
    type varchar(50),
    parent_id varchar(100)
);


-- 8. processed_files
CREATE TABLE IF NOT EXISTS processed_files (
    file_name varchar(255) NOT NULL PRIMARY KEY,
    file_type varchar(50) NOT NULL,
    processed_at timestamp(6) NOT NULL,
    status varchar(10) NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_processed_files_status ON processed_files (status);


-- 9. request_registry
CREATE TABLE IF NOT EXISTS request_registry (
    id varchar(100) NOT NULL,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    action_type varchar(50),
    actioner_id varchar(100),
    batch_id varchar(15),
    branch_code varchar(20),
    ckyc_request_type varchar(50) NOT NULL,
    customer_id varchar(50),
    customer_type varchar(20),
    fi_code varchar(20),
    is_modification_request boolean NOT NULL,
    is_stateless_request boolean NOT NULL,
    region_code varchar(20),
    request_meta text,
    status varchar(50),
    validation_error text,
    org_unit varchar(100)
) PARTITION BY RANGE (createdat);

CREATE TABLE IF NOT EXISTS request_registry_2025_q1 PARTITION OF request_registry FOR VALUES FROM ('2025-01-01 00:00:00.000001') TO ('2025-04-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS request_registry_2025_q2 PARTITION OF request_registry FOR VALUES FROM ('2025-04-01 00:00:00.000001') TO ('2025-07-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS request_registry_2025_q3 PARTITION OF request_registry FOR VALUES FROM ('2025-07-01 00:00:00.000001') TO ('2025-10-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS request_registry_2025_q4 PARTITION OF request_registry FOR VALUES FROM ('2025-10-01 00:00:00.000001') TO ('2026-01-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS request_registry_future  PARTITION OF request_registry FOR VALUES FROM ('2026-01-01 00:00:00.000001') TO ('infinity');

ALTER TABLE request_registry_2025_q1 ADD CONSTRAINT request_registry_2025_q1_pkey PRIMARY KEY (id);
ALTER TABLE request_registry_2025_q2 ADD CONSTRAINT request_registry_2025_q2_pkey PRIMARY KEY (id);
ALTER TABLE request_registry_2025_q3 ADD CONSTRAINT request_registry_2025_q3_pkey PRIMARY KEY (id);
ALTER TABLE request_registry_2025_q4 ADD CONSTRAINT request_registry_2025_q4_pkey PRIMARY KEY (id);
ALTER TABLE request_registry_future  ADD CONSTRAINT request_registry_future_pkey  PRIMARY KEY (id);

CREATE INDEX IF NOT EXISTS idx_request_registry_action_type ON request_registry (action_type);
CREATE INDEX IF NOT EXISTS idx_request_registry_ckyc_request_type ON request_registry (ckyc_request_type);
CREATE INDEX IF NOT EXISTS idx_request_registry_ckyc_customer_id ON request_registry (customer_id);
CREATE INDEX IF NOT EXISTS idx_request_registry_ckyc_is_modification_request ON request_registry (is_modification_request);
CREATE INDEX IF NOT EXISTS idx_request_registry_ckyc_is_stateless_request ON request_registry (is_stateless_request);
CREATE INDEX IF NOT EXISTS idx_request_registry_ckyc_status ON request_registry (status);
CREATE INDEX IF NOT EXISTS idx_request_registry_org_unit ON request_registry (org_unit);


-- 10. customer_registry
CREATE TABLE IF NOT EXISTS customer_registry (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    active boolean,
    ckyc_id varchar(50),
    ckyc_status varchar(50),
    ckyc_temp_id varchar(32),
    confirm_match_id varchar(32),
    customer_id varchar(100),
    customer_type varchar(20),
    date_of_birth varchar(10),
    email varchar(100),
    is_terminal_state boolean,
    kyc_date varchar(100),
    kyc_updated_date varchar(100),
    mobile_number varchar(20),
    name varchar(250),
    pincode varchar(10),
    reference_number varchar(15),
    request_step varchar(50),
    request_step_state varchar(255),
    retry_count integer,
    org_unit_id varchar(100),
    request_id varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_customer_registry_ckyc_id ON customer_registry (ckyc_id);
CREATE INDEX IF NOT EXISTS idx_customer_registry_ckyc_status ON customer_registry (ckyc_status);
CREATE INDEX IF NOT EXISTS idx_customer_registry_ckyc_temp_id ON customer_registry (ckyc_temp_id);
CREATE INDEX IF NOT EXISTS idx_customer_registry_confirm_match_id ON customer_registry (confirm_match_id);
CREATE INDEX IF NOT EXISTS idx_customer_registry_customer_id ON customer_registry (customer_id);
CREATE INDEX IF NOT EXISTS idx_customer_registry_request_step ON customer_registry (request_step);
CREATE INDEX IF NOT EXISTS idx_customer_registry_request_step_state ON customer_registry (request_step_state);
CREATE INDEX IF NOT EXISTS idx_customer_registry_org_unit_id ON customer_registry (org_unit_id);
CREATE INDEX IF NOT EXISTS idx_customer_registry_request_id ON customer_registry (request_id);


-- 11. activity_registry
CREATE TABLE IF NOT EXISTS activity_registry (
    id varchar(100) NOT NULL,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    action_reference_id varchar(100),
    action_type varchar(50),
    actioner varchar(20),
    actioner_id varchar(100),
    metadata text,
    response text,
    status varchar(50),
    customer_id varchar(100),
    request_id varchar(100)
) PARTITION BY RANGE (createdat);

CREATE TABLE IF NOT EXISTS activity_registry_2025_q1 PARTITION OF activity_registry FOR VALUES FROM ('2025-01-01 00:00:00.000001') TO ('2025-04-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS activity_registry_2025_q2 PARTITION OF activity_registry FOR VALUES FROM ('2025-04-01 00:00:00.000001') TO ('2025-07-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS activity_registry_2025_q3 PARTITION OF activity_registry FOR VALUES FROM ('2025-07-01 00:00:00.000001') TO ('2025-10-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS activity_registry_2025_q4 PARTITION OF activity_registry FOR VALUES FROM ('2025-10-01 00:00:00.000001') TO ('2026-01-01 00:00:00.000000');
CREATE TABLE IF NOT EXISTS activity_registry_future  PARTITION OF activity_registry FOR VALUES FROM ('2026-01-01 00:00:00.000001') TO ('infinity');

ALTER TABLE activity_registry_2025_q1 ADD CONSTRAINT activity_registry_2025_q1_pkey PRIMARY KEY (id);
ALTER TABLE activity_registry_2025_q2 ADD CONSTRAINT activity_registry_2025_q2_pkey PRIMARY KEY (id);
ALTER TABLE activity_registry_2025_q3 ADD CONSTRAINT activity_registry_2025_q3_pkey PRIMARY KEY (id);
ALTER TABLE activity_registry_2025_q4 ADD CONSTRAINT activity_registry_2025_q4_pkey PRIMARY KEY (id);
ALTER TABLE activity_registry_future  ADD CONSTRAINT activity_registry_future_pkey  PRIMARY KEY (id);

CREATE INDEX IF NOT EXISTS idx_activity_registry_action_type ON activity_registry (action_type);
CREATE INDEX IF NOT EXISTS idx_activity_registry_customer_id ON activity_registry (customer_id);
CREATE INDEX IF NOT EXISTS idx_activity_registry_request_id ON activity_registry (request_id);


-- 12. ckyc_download
CREATE TABLE IF NOT EXISTS ckyc_download (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    authtoken varchar(300),
    batchdownloadid varchar(50),
    customertype varchar(50),
    metadata text,
    referencenumber varchar(50),
    response text,
    status varchar(50),
    customer_id varchar(100),
    request_id varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_ckyc_download_batchdownloadid ON ckyc_download (batchdownloadid);
CREATE INDEX IF NOT EXISTS idx_ckyc_download_referencenumber ON ckyc_download (referencenumber);
CREATE INDEX IF NOT EXISTS idx_ckyc_download_customer_id ON ckyc_download (customer_id);
CREATE INDEX IF NOT EXISTS idx_ckyc_download_request_id ON ckyc_download (request_id);


-- 13. ckyc_upload
CREATE TABLE IF NOT EXISTS ckyc_upload (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) NOT NULL,
    updatedat timestamp(6),
    authtoken varchar(100),
    batchuploadid varchar(50),
    ficode varchar(10),
    metadata text NOT NULL,
    probablematchdecision text,
    probablematchinitialmeta text,
    recordstatus varchar(50),
    referencenumber varchar(50),
    requesttype varchar(20),
    response text,
    responsetype varchar(50),
    status varchar(50),
    customer_id varchar(100),
    request_id varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_ckyc_upload_batchuploadid ON ckyc_upload (batchuploadid);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_recordstatus ON ckyc_upload (recordstatus);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_referencenumber ON ckyc_upload (referencenumber);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_requesttype ON ckyc_upload (requesttype);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_status ON ckyc_upload (status);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_customer_id ON ckyc_upload (customer_id);
CREATE INDEX IF NOT EXISTS idx_ckyc_upload_request_id ON ckyc_upload (request_id);


-- 14. download_auth_registry
CREATE TABLE IF NOT EXISTS download_auth_registry (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    auth_status varchar(255) NOT NULL,
    auth_type varchar(255) NOT NULL,
    auth_value varchar(100),
    priority integer DEFAULT 0 NOT NULL,
    customer_id varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_download_auth_registry_customer_id ON download_auth_registry (customer_id);


-- 15. image_registry
CREATE TABLE IF NOT EXISTS image_registry (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    file_name varchar(50),
    image_blob text NOT NULL,
    refence_id varchar(50),
    customer_id varchar(100),
    reques_id varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_image_registry_file_name ON image_registry (file_name);
CREATE INDEX IF NOT EXISTS idx_image_registry_file_refence_id ON image_registry (refence_id);
CREATE INDEX IF NOT EXISTS idx_image_registry_file_customer_id ON image_registry (customer_id);
CREATE INDEX IF NOT EXISTS idx_image_registry_reques_id ON image_registry (reques_id);


-- 16. user_profile
CREATE TABLE IF NOT EXISTS user_profile (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    address varchar(250),
    email varchar(250),
    full_name varchar(100),
    phone varchar(20)
);


-- 17. ckyc_users
CREATE TABLE IF NOT EXISTS ckyc_users (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    active boolean,
    password varchar(256),
    password_changed_at timestamp(6),
    password_expired boolean,
    role varchar(100),
    username varchar(50),
    org_unit_id varchar(100),
    user_profile varchar(100)
);

CREATE INDEX IF NOT EXISTS idx_ckyc_users_username ON ckyc_users (username);
CREATE INDEX IF NOT EXISTS idx_ckyc_users_org_unit_id ON ckyc_users (org_unit_id);


-- 18. register_bulk_request
CREATE TABLE IF NOT EXISTS register_bulk_request (
    id varchar(100) NOT NULL PRIMARY KEY,
    created_at timestamp(6) NOT NULL,
    updated_at timestamp(6),
    file_location varchar(200) NOT NULL,
    file_name varchar(150) NOT NULL,
    status varchar(30),
    zip_file_location varchar(200),
    zip_file_name varchar(150),
    branch_id varchar(100),
    owner_id varchar(100),
    region_id varchar(100)
);