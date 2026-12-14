-- register_bulk_job
CREATE TABLE IF NOT EXISTS register_bulk_job
(
    id              varchar(100) NOT NULL PRIMARY KEY,
    created_at      timestamp(6) NOT NULL,
    updated_at      timestamp(6),
    errors          text,
    output_file_id  varchar(100),
    request_file_id varchar(100),
    status          varchar(40),
    zip_file_id     varchar(100),
    branch_id       varchar(100),
    owner_id        varchar(100),
    region_id       varchar(100)
);


ALTER TABLE request_registry ALTER COLUMN batch_id TYPE varchar(100);