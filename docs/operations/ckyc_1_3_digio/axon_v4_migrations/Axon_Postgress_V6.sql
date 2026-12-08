SELECT current_database();

CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    IF row(NEW.*) IS DISTINCT FROM row(OLD.*) THEN
        NEW.updated_at = now();
END IF;

RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE TABLE IF NOT EXISTS ckyc_field_mapping (
    id varchar(100) NOT NULL PRIMARY KEY,
    createdat timestamp(6) DEFAULT CURRENT_TIMESTAMP,
    updatedat timestamp(6) DEFAULT CURRENT_TIMESTAMP,
    active boolean,
    ckycfieldname varchar(100),
    presetmeta text,
    validator text
);

CREATE TABLE IF NOT EXISTS pincode_mapping (
    seq_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pincode VARCHAR(15),
    district VARCHAR(100),
    state_name VARCHAR(100),
    state_code VARCHAR(10),
    createdat TIMESTAMP(6) DEFAULT CURRENT_TIMESTAMP,
    updatedat TIMESTAMP(6) DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE TRIGGER update_pincode_mapping_updatedat BEFORE UPDATE ON pincode_mapping FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_pincode ON pincode_mapping(pincode);