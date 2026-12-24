# CKYC 2.0 through a CapHive-hosted Digio service: per-fund connection, one registry identity per
# fund + PAN, registration/update submissions, and the registry's district/pincode masters.
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/design.md#data-model-and-schema-changes
class CreateCkyc20 < ActiveRecord::Migration[8.1]
  def change
    # ① One hosted Digio service per fund (D1). CERSAI's own secrets and private keys never come
    # here (D2): only the service address and the API login to it.
    create_table :ckyc_connections do |t|
      t.references :entity, null: false, foreign_key: true, index: { unique: true }
      t.string :environment, limit: 10, null: false, default: "uat"
      t.string :re_id, limit: 30
      t.string :branch_code, limit: 30
      t.string :region_code, limit: 30
      t.string :service_url, null: false
      t.string :api_client_id, limit: 100, null: false
      t.text :api_client_secret
      t.string :status, limit: 20, null: false, default: "not_tested"
      t.datetime :last_tested_at
      t.string :last_test_message
      t.date :encryption_cert_expires_on
      t.date :signing_cert_expires_on
      t.date :mtls_cert_expires_on
      # { "signing" => "2027-11-02" } - the expiry each certificate was last alerted for
      t.json :expiry_alerts
      t.timestamps
    end

    # ④ One registry person per fund + PAN, shared by every KYC with that PAN (D3)
    create_table :ckyc_identities do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.string :pan, limit: 10, null: false
      t.string :customer_type, limit: 15, null: false, default: "individual"
      # Digio's customer_id: CH-<entity_id>-<id>, set once the id is known
      t.string :customer_ref, limit: 40
      t.string :ckyc_number, limit: 20
      t.string :ckyc_reference_id, limit: 40
      t.datetime :last_searched_at
      t.datetime :consent_on_file_at
      t.string :ckyc_status, limit: 20, null: false, default: "not_registered"
      t.bigint :current_submission_id
      # OTP limits per person, not per KYC (moved from kyc_datas)
      t.integer :otp_send_count, null: false, default: 0
      t.datetime :otp_sent_at
      t.timestamps
      t.index %i[entity_id pan], unique: true
      t.index :customer_ref, unique: true
      t.index %i[entity_id ckyc_status]
    end

    # ⑧ Append-only registration / update attempts (D7)
    create_table :ckyc_submissions do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :ckyc_identity, null: false, foreign_key: true, index: false
      t.references :investor_kyc, null: false, foreign_key: true
      t.string :kind, limit: 20, null: false
      t.string :status, limit: 20, null: false, default: "waiting_to_send"
      t.string :digio_reference_id, limit: 60
      t.string :digio_status, limit: 40
      t.text :remarks
      t.string :result_ckyc_number, limit: 20
      t.json :request_snapshot
      t.json :response_log
      t.json :matches
      t.date :decision_deadline_on
      t.string :decision, limit: 4
      t.bigint :decided_by_id
      t.datetime :decided_at
      t.integer :attempts, null: false, default: 0
      t.datetime :next_poll_at
      t.bigint :submitted_by_id
      t.datetime :submitted_at
      t.datetime :finished_at
      t.timestamps
      t.index %i[ckyc_identity_id created_at]
      t.index %i[status next_poll_at]
    end

    # ⑦ Registry masters (Digio's State_district + Pincode sheets), reloaded whole by ckyc:import_districts
    create_table :ckyc_districts do |t| # rubocop:disable Rails/CreateTableWithTimestamps
      t.string :state_code, limit: 4, null: false
      t.string :state_name, limit: 60, null: false
      t.integer :district_code, null: false
      t.string :district_name, limit: 80, null: false
      t.string :pincode, limit: 6
      t.index :pincode
      t.index %i[state_code district_code]
    end

    change_table :investor_kycs, bulk: true do |t|
      t.bigint :ckyc_identity_id
      # Registry-only structured fields, read through Ckyc::RegistrationDetails (D6)
      t.json :ckyc_details
      t.index :ckyc_identity_id
    end

    # 1 = CKYC 1.0 (Digio v3) shapes, 2 = CKYC 2.0 (Digio v4); old rows stay readable (D11)
    add_column :kyc_data, :api_version, :integer, null: false, default: 1

    # Verifying officers the fund picks from when registering (assumption A5)
    add_column :entity_settings, :ckyc_officers, :json
  end
end
