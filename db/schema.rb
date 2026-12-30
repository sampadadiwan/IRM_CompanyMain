# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2027_01_06_110000) do
  create_table "access_rights", force: :cascade do |t|
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.string "access_to_email", limit: 30
    t.bigint "access_to_investor_id"
    t.string "access_type", limit: 25
    t.string "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.string "access_to_category", limit: 20
    t.datetime "deleted_at"
    t.boolean "cascade", default: false
    t.bigint "user_id"
    t.bigint "permissions", default: 0, null: false
    t.boolean "notify", default: false
    t.bigint "granted_by_id"
    t.integer "parent_access_right_id"
    t.index ["access_to_investor_id"], name: "index_access_rights_on_access_to_investor_id"
    t.index ["deleted_at"], name: "index_access_rights_on_deleted_at"
    t.index ["entity_id", "access_to_category"], name: "index_access_rights_on_entity_id_and_category"
    t.index ["entity_id", "user_id"], name: "index_access_rights_on_entity_id_and_user_id"
    t.index ["entity_id"], name: "index_access_rights_on_entity_id"
    t.index ["granted_by_id"], name: "index_access_rights_on_granted_by_id"
    t.index ["owner_type", "owner_id", "access_to_investor_id"], name: "index_access_rights_on_owner_and_investor"
    t.index ["owner_type", "owner_id", "user_id"], name: "index_access_rights_on_owner_and_user"
    t.index ["owner_type", "owner_id"], name: "index_access_rights_on_owner"
    t.index ["user_id"], name: "index_access_rights_on_user_id"
  end

  create_table "account_entries", primary_key: ["id", "reporting_date"], force: :cascade do |t|
    t.bigint "id", null: false
    t.bigint "capital_commitment_id"
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "investor_id"
    t.bigint "form_type_id"
    t.string "folio_id", limit: 40
    t.date "reporting_date", null: false
    t.string "entry_type", limit: 60
    t.string "name", limit: 125
    t.decimal "amount_cents", precision: 30, scale: 8, default: "0.0"
    t.text "notes"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "explanation"
    t.boolean "cumulative", default: false
    t.string "period", limit: 25
    t.string "parent_type"
    t.bigint "parent_id"
    t.boolean "generated", default: false
    t.decimal "folio_amount_cents", precision: 30, scale: 8, default: "0.0"
    t.bigint "exchange_rate_id"
    t.bigint "fund_formula_id"
    t.string "rule_for", limit: 10, default: "Accounting"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.datetime "deleted_at", precision: nil
    t.virtual "generated_deleted", type: :datetime, precision: nil, null: false, as: "ifnull(`deleted_at`,'1900-01-01 00:00:00')"
    t.decimal "tracking_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "allocation_run_id"
    t.string "parent_name"
    t.string "commitment_name"
    t.integer "ref_id", default: 0, null: false
    t.bigint "temp_sqlite_id"
    t.index ["allocation_run_id"], name: "index_account_entries_on_allocation_run_id"
    t.index ["capital_commitment_id", "name", "reporting_date"], name: "idx_ae_cc_name_date"
    t.index ["capital_commitment_id"], name: "index_account_entries_on_capital_commitment_id"
    t.index ["entity_id", "deleted_at", "name"], name: "idx_ae_entity_deleted_name"
    t.index ["entity_id"], name: "index_account_entries_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_account_entries_on_exchange_rate_id"
    t.index ["form_type_id"], name: "index_account_entries_on_form_type_id"
    t.index ["fund_formula_id"], name: "index_account_entries_on_fund_formula_id"
    t.index ["fund_id", "cumulative", "deleted_at", "reporting_date", "name", "capital_commitment_id", "commitment_name", "amount_cents"], name: "idx_ae_report_fund_cumulative_date"
    t.index ["fund_id", "entry_type", "reporting_date"], name: "idx_fund_id_and_entry_type_and_reporting_date"
    t.index ["fund_id", "generated", "reporting_date", "fund_formula_id"], name: "idx_ae_fund_gen_date_formula"
    t.index ["fund_id", "name", "reporting_date"], name: "idx_fund_id_and_name_and_reporting_date"
    t.index ["fund_id", "reporting_date", "fund_formula_id", "deleted_at"], name: "idx_ae_fund_date_formula_deleted"
    t.index ["fund_id"], name: "index_account_entries_on_fund_id"
    t.index ["import_upload_id"], name: "index_account_entries_on_import_upload_id"
    t.index ["investor_id"], name: "index_account_entries_on_investor_id"
    t.index ["parent_type", "parent_id", "fund_id", "name", "deleted_at", "cumulative"], name: "idx_ae_parent_fund_name_flags"
    t.index ["reporting_date"], name: "index_account_entries_on_reporting_date"
  end

  create_table "account_entry_report_insights", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id"
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.string "section_key", null: false
    t.string "status"
    t.json "content"
    t.string "data_fingerprint"
    t.datetime "generated_at"
    t.bigint "generated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_commitment_id"], name: "index_account_entry_report_insights_on_capital_commitment_id"
    t.index ["entity_id"], name: "index_account_entry_report_insights_on_entity_id"
    t.index ["fund_id", "capital_commitment_id", "start_date", "end_date", "section_key"], name: "idx_ae_report_insights_scope"
    t.index ["fund_id"], name: "index_account_entry_report_insights_on_fund_id"
  end

  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "action_text_rich_texts", force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_admin_comments", force: :cascade do |t|
    t.string "namespace"
    t.text "body"
    t.string "resource_type"
    t.bigint "resource_id"
    t.string "author_type"
    t.bigint "author_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_type", "author_id"], name: "index_active_admin_comments_on_author"
    t.index ["namespace"], name: "index_active_admin_comments_on_namespace"
    t.index ["resource_type", "resource_id"], name: "index_active_admin_comments_on_resource"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "admin_users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_admin_users_on_reset_password_token", unique: true
  end

  create_table "agent_charts", force: :cascade do |t|
    t.string "title"
    t.text "prompt"
    t.json "raw_data"
    t.json "spec"
    t.string "llm_model", limit: 20
    t.string "status", limit: 10
    t.text "error"
    t.bigint "entity_id", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "document_names"
    t.integer "report_id"
    t.integer "import_upload_id"
    t.string "kpi_names"
    t.string "tag_list"
    t.integer "kpi_before", default: 12
    t.string "kpi_before_period", limit: 10, default: "Month"
    t.integer "chart_height"
    t.index ["entity_id"], name: "index_agent_charts_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_agent_charts_on_owner"
  end

  create_table "agent_chat_message_feedbacks", force: :cascade do |t|
    t.bigint "agent_chat_message_id", null: false
    t.bigint "user_id"
    t.bigint "entity_id", null: false
    t.string "channel", limit: 20, default: "web", null: false
    t.string "rating", limit: 10
    t.text "notes"
    t.integer "judge_completeness"
    t.integer "judge_grounding"
    t.integer "judge_actionability"
    t.integer "judge_total"
    t.json "judge_issues"
    t.string "status", limit: 25, default: "open", null: false
    t.json "guide_files_searched"
    t.text "resolution_notes"
    t.bigint "reviewed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_chat_message_id"], name: "index_agent_chat_message_feedbacks_on_agent_chat_message_id", unique: true
    t.index ["entity_id", "status"], name: "idx_feedbacks_entity_status"
    t.index ["entity_id"], name: "index_agent_chat_message_feedbacks_on_entity_id"
    t.index ["rating"], name: "index_agent_chat_message_feedbacks_on_rating"
    t.index ["reviewed_by_id"], name: "index_agent_chat_message_feedbacks_on_reviewed_by_id"
    t.index ["status"], name: "index_agent_chat_message_feedbacks_on_status"
    t.index ["user_id"], name: "index_agent_chat_message_feedbacks_on_user_id"
  end

  create_table "agent_chat_messages", force: :cascade do |t|
    t.bigint "agent_chat_session_id", null: false
    t.string "role", limit: 20, null: false
    t.text "content", null: false
    t.json "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "channel", limit: 20, default: "web", null: false
    t.json "tool_calls_summary"
    t.boolean "guide_search_hit", default: false, null: false
    t.boolean "guide_search_strong_hit", default: false, null: false
    t.string "guide_search_terms"
    t.index ["agent_chat_session_id"], name: "index_agent_chat_messages_on_agent_chat_session_id"
  end

  create_table "agent_chat_sessions", force: :cascade do |t|
    t.bigint "support_agent_id", null: false
    t.bigint "analyst_id", null: false
    t.string "chattable_type", limit: 50
    t.bigint "chattable_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", limit: 20, default: "active", null: false
    t.string "channel", limit: 20, default: "web", null: false
    t.string "wa_state", limit: 30
    t.json "wa_metadata"
    t.datetime "deleted_at"
    t.bigint "support_user_id"
    t.index ["analyst_id"], name: "index_agent_chat_sessions_on_analyst_id"
    t.index ["channel"], name: "index_agent_chat_sessions_on_channel"
    t.index ["chattable_type", "chattable_id"], name: "index_agent_chat_sessions_on_chattable"
    t.index ["deleted_at"], name: "index_agent_chat_sessions_on_deleted_at"
    t.index ["status"], name: "index_agent_chat_sessions_on_status"
    t.index ["support_agent_id", "chattable_type", "chattable_id", "analyst_id"], name: "index_agent_chat_sessions_lookup"
    t.index ["support_agent_id"], name: "index_agent_chat_sessions_on_support_agent_id"
    t.index ["support_user_id"], name: "index_agent_chat_sessions_on_support_user_id"
  end

  create_table "agent_execution_logs", force: :cascade do |t|
    t.bigint "agent_schedule_id"
    t.bigint "support_agent_id", null: false
    t.bigint "entity_id", null: false
    t.string "trigger_type", limit: 20, null: false
    t.bigint "triggered_by_id"
    t.string "status", limit: 20, default: "queued", null: false
    t.integer "attempt_number", default: 1, null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.text "error_message"
    t.json "result_summary"
    t.datetime "created_at", null: false
    t.index ["agent_schedule_id", "created_at"], name: "idx_execution_logs_schedule", order: { created_at: :desc }
    t.index ["agent_schedule_id"], name: "index_agent_execution_logs_on_agent_schedule_id"
    t.index ["entity_id"], name: "index_agent_execution_logs_on_entity_id"
    t.index ["status"], name: "idx_execution_logs_status"
    t.index ["support_agent_id", "entity_id", "created_at"], name: "idx_execution_logs_history", order: { created_at: :desc }
    t.index ["support_agent_id"], name: "index_agent_execution_logs_on_support_agent_id"
    t.index ["triggered_by_id"], name: "index_agent_execution_logs_on_triggered_by_id"
    t.check_constraint "attempt_number >= 1", name: "valid_attempt_number"
    t.check_constraint "status in ('queued','running','completed','failed','partial_success')", name: "valid_status"
    t.check_constraint "trigger_type in ('scheduled','manual')", name: "valid_trigger_type"
  end

  create_table "agent_ingested_emails", force: :cascade do |t|
    t.bigint "deal_id", null: false
    t.bigint "sender_user_id", null: false
    t.string "message_id", null: false
    t.text "raw_payload"
    t.datetime "received_at", null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.json "parse_json"
    t.decimal "confidence", precision: 5, scale: 2
    t.string "match_tier", limit: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "filed_as_type"
    t.bigint "filed_as_id"
    t.json "attachment_data"
    t.string "subject"
    t.index ["deal_id"], name: "index_agent_ingested_emails_on_deal_id"
    t.index ["filed_as_type", "filed_as_id"], name: "index_agent_ingested_emails_on_filed_as"
    t.index ["message_id"], name: "index_agent_ingested_emails_on_message_id", unique: true
    t.index ["sender_user_id"], name: "index_agent_ingested_emails_on_sender_user_id"
    t.index ["status"], name: "index_agent_ingested_emails_on_status"
  end

  create_table "agent_outbox_approvals", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.string "status", limit: 12, default: "proposed", null: false
    t.string "source", limit: 8, null: false
    t.bigint "jarvis_session_id"
    t.integer "turn_seq"
    t.json "send_items"
    t.json "hold_items"
    t.json "discard_items"
    t.string "digest", limit: 64, null: false
    t.binary "nonce", limit: 32, null: false
    t.string "challenge", limit: 64, null: false
    t.datetime "challenge_expires_at", null: false
    t.string "confirmation_method", limit: 12
    t.bigint "webauthn_credential_id"
    t.integer "code_attempts", default: 0, null: false
    t.json "result"
    t.string "ip", limit: 45
    t.string "user_agent"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "confirmed_at"], name: "index_agent_outbox_approvals_on_entity_id_and_confirmed_at"
    t.index ["entity_id"], name: "index_agent_outbox_approvals_on_entity_id"
    t.index ["user_id", "status"], name: "index_agent_outbox_approvals_on_user_id_and_status"
    t.index ["user_id"], name: "index_agent_outbox_approvals_on_user_id"
    t.index ["webauthn_credential_id"], name: "index_agent_outbox_approvals_on_webauthn_credential_id"
  end

  create_table "agent_outbox_messages", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "kind", limit: 40, null: false
    t.string "record_type", limit: 40, null: false
    t.bigint "record_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "fund_id"
    t.string "batch_ref", limit: 12, null: false
    t.string "status", limit: 12, default: "pending", null: false
    t.integer "open_slot", limit: 1, default: 1
    t.string "status_reason", limit: 30
    t.string "status_detail"
    t.text "note"
    t.string "note_author", limit: 5
    t.json "quoted_figures"
    t.json "recipient_user_ids"
    t.string "content_hash", limit: 64, null: false
    t.string "source", limit: 20, null: false
    t.bigint "requested_by_id", null: false
    t.bigint "jarvis_session_id"
    t.integer "turn_seq"
    t.bigint "approval_id"
    t.datetime "expires_at", null: false
    t.datetime "approved_at"
    t.datetime "sent_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approval_id"], name: "index_agent_outbox_messages_on_approval_id"
    t.index ["deleted_at"], name: "index_agent_outbox_messages_on_deleted_at"
    t.index ["entity_id", "approved_at"], name: "index_agent_outbox_messages_on_entity_id_and_approved_at"
    t.index ["entity_id", "batch_ref"], name: "index_agent_outbox_messages_on_entity_id_and_batch_ref"
    t.index ["entity_id", "kind", "record_type", "record_id", "open_slot"], name: "index_agent_outbox_messages_open_slot", unique: true
    t.index ["entity_id", "status", "created_at"], name: "idx_on_entity_id_status_created_at_0d71af0840"
    t.index ["entity_id"], name: "index_agent_outbox_messages_on_entity_id"
    t.index ["fund_id"], name: "index_agent_outbox_messages_on_fund_id"
    t.index ["investor_id"], name: "index_agent_outbox_messages_on_investor_id"
    t.index ["record_type", "record_id"], name: "index_agent_outbox_messages_on_record_type_and_record_id"
    t.index ["requested_by_id"], name: "index_agent_outbox_messages_on_requested_by_id"
    t.index ["status", "expires_at"], name: "index_agent_outbox_messages_on_status_and_expires_at"
  end

  create_table "agent_schedules", force: :cascade do |t|
    t.bigint "support_agent_id", null: false
    t.bigint "entity_id", null: false
    t.string "frequency", limit: 20, null: false
    t.integer "run_on_day"
    t.time "run_at_time", null: false
    t.string "timezone", limit: 50, null: false
    t.datetime "next_run_at"
    t.datetime "last_run_at"
    t.boolean "enabled", default: false, null: false
    t.integer "retry_count", default: 0, null: false
    t.integer "retry_interval_minutes", default: 0, null: false
    t.boolean "notify_on_failure", default: true, null: false
    t.json "failure_notification_user_ids"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "notify_on_success", default: false, null: false
    t.boolean "notify_on_partial_success", default: true, null: false
    t.boolean "notify_caphive_on_error", default: true, null: false
    t.index ["created_by_id"], name: "index_agent_schedules_on_created_by_id"
    t.index ["entity_id"], name: "index_agent_schedules_on_entity_id"
    t.index ["next_run_at", "enabled"], name: "idx_agent_schedules_polling"
    t.index ["support_agent_id", "entity_id"], name: "idx_unique_agent_entity", unique: true
    t.index ["support_agent_id"], name: "index_agent_schedules_on_support_agent_id"
    t.check_constraint "(run_on_day is null) or ((run_on_day >= 0) and (run_on_day <= 31))", name: "valid_run_on_day"
    t.check_constraint "frequency in ('daily','weekly','monthly','bimonthly','quarterly','half_yearly')", name: "valid_frequency"
    t.check_constraint "retry_count >= 0", name: "valid_retry_count"
    t.check_constraint "retry_interval_minutes >= 0", name: "valid_retry_interval"
  end

  create_table "aggregate_portfolio_investments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.decimal "quantity", precision: 24, scale: 8, default: "0.0"
    t.decimal "fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "avg_cost_cents", precision: 20, scale: 2, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "portfolio_company_name", limit: 100
    t.decimal "bought_quantity", precision: 20, scale: 2, default: "0.0"
    t.decimal "bought_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "sold_quantity", precision: 20, scale: 2, default: "0.0"
    t.decimal "sold_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "cost_of_remaining_cents", precision: 20, scale: 2, default: "0.0"
    t.string "investment_type"
    t.decimal "cost_of_sold_cents", precision: 20, scale: 2, default: "0.0"
    t.string "investment_domicile", limit: 10
    t.datetime "deleted_at"
    t.bigint "investment_instrument_id"
    t.bigint "form_type_id"
    t.decimal "transfer_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "unrealized_gain_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "transfer_quantity", precision: 20, scale: 2, default: "0.0"
    t.decimal "net_bought_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "document_folder_id"
    t.boolean "show_portfolio", default: false
    t.decimal "portfolio_income_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "gain_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.date "snapshot_date"
    t.boolean "snapshot", default: false
    t.bigint "orignal_id"
    t.decimal "instrument_currency_fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "instrument_currency_cost_of_remaining_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "instrument_currency_unrealized_gain_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "ex_expenses_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_fmv_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "tracking_bought_amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "tracking_sold_amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "unrealized_price_effect_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "realized_price_effect_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.index ["deleted_at"], name: "index_aggregate_portfolio_investments_on_deleted_at"
    t.index ["document_folder_id"], name: "index_aggregate_portfolio_investments_on_document_folder_id"
    t.index ["entity_id"], name: "index_aggregate_portfolio_investments_on_entity_id"
    t.index ["form_type_id"], name: "index_aggregate_portfolio_investments_on_form_type_id"
    t.index ["fund_id"], name: "index_aggregate_portfolio_investments_on_fund_id"
    t.index ["investment_instrument_id"], name: "idx_on_investment_instrument_id_9bc45b0212"
    t.index ["portfolio_company_id"], name: "index_aggregate_portfolio_investments_on_portfolio_company_id"
    t.index ["snapshot_date"], name: "index_aggregate_portfolio_investments_on_snapshot_date"
  end

  create_table "ai_checks", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "ai_rule_id"
    t.string "parent_type", null: false
    t.bigint "parent_id", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.string "status", limit: 5
    t.text "explanation"
    t.json "audit_log"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rule_type", limit: 15
    t.index ["ai_rule_id"], name: "index_ai_checks_on_ai_rule_id"
    t.index ["entity_id"], name: "index_ai_checks_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_compliance_checks_on_owner"
    t.index ["parent_type", "parent_id"], name: "index_compliance_checks_on_parent"
  end

  create_table "ai_kpi_shadow_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.bigint "document_id", null: false
    t.bigint "kpi_report_id", null: false
    t.datetime "run_at", null: false
    t.integer "det_count", default: 0, null: false
    t.integer "ai_count", default: 0, null: false
    t.integer "match_count", default: 0, null: false
    t.integer "det_only_count", default: 0, null: false
    t.integer "ai_only_count", default: 0, null: false
    t.integer "mismatch_count", default: 0, null: false
    t.float "match_rate", default: 0.0, null: false
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.json "details"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_ai_kpi_shadow_runs_on_document_id"
    t.index ["entity_id"], name: "index_ai_kpi_shadow_runs_on_entity_id"
    t.index ["mismatch_count"], name: "index_ai_kpi_shadow_runs_on_mismatch_count"
    t.index ["portfolio_company_id"], name: "index_ai_kpi_shadow_runs_on_portfolio_company_id"
    t.index ["run_at"], name: "index_ai_kpi_shadow_runs_on_run_at"
  end

  create_table "ai_portfolio_reports", force: :cascade do |t|
    t.integer "portfolio_company_id"
    t.integer "analyst_id"
    t.string "status"
    t.date "report_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "collated_report_html"
    t.boolean "web_search_enabled", default: false
    t.bigint "folder_id"
    t.bigint "investment_criteria_template_id"
    t.index ["folder_id"], name: "index_ai_portfolio_reports_on_folder_id"
    t.index ["investment_criteria_template_id"], name: "index_ai_portfolio_reports_on_investment_criteria_template_id"
  end

  create_table "ai_presentations", force: :cascade do |t|
    t.bigint "chat_id", null: false
    t.bigint "entity_id", null: false
    t.text "content_html"
    t.text "blueprint"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chat_id"], name: "index_ai_presentations_on_chat_id"
    t.index ["entity_id"], name: "index_ai_presentations_on_entity_id"
  end

  create_table "ai_report_sections", force: :cascade do |t|
    t.bigint "ai_portfolio_report_id", null: false
    t.string "section_type"
    t.integer "order_index"
    t.text "ai_generated_summary"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "reviewed", default: false
    t.text "content_html"
    t.boolean "web_search_enabled", default: false, null: false
    t.json "agent_chart_ids"
    t.text "content_html_with_web"
    t.datetime "created_at_document_only"
    t.datetime "updated_at_document_only"
    t.datetime "created_at_web_included"
    t.datetime "updated_at_web_included"
    t.json "metadata"
    t.json "refinement_history"
    t.index ["ai_portfolio_report_id"], name: "index_ai_report_sections_on_ai_portfolio_report_id"
  end

  create_table "ai_rules", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "for_class", limit: 20
    t.text "rule"
    t.string "tags"
    t.string "schedule", limit: 40
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "enabled", default: true
    t.string "rule_type", limit: 15
    t.string "name"
    t.index ["entity_id"], name: "index_ai_rules_on_entity_id"
  end

  create_table "allocation_group_run_items", force: :cascade do |t|
    t.bigint "allocation_group_run_id", null: false
    t.bigint "allocation_run_template_id"
    t.bigint "fund_id", null: false
    t.bigint "allocation_run_id"
    t.string "template_name", limit: 100, null: false
    t.integer "position", null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.text "message"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["allocation_group_run_id"], name: "idx_agr_items_on_run"
    t.index ["allocation_run_id"], name: "index_allocation_group_run_items_on_allocation_run_id"
    t.index ["allocation_run_template_id"], name: "idx_agr_items_on_template"
    t.index ["fund_id"], name: "index_allocation_group_run_items_on_fund_id"
  end

  create_table "allocation_group_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "allocation_run_template_group_id"
    t.string "group_name", limit: 100, null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.string "status", limit: 20, default: "queued", null: false
    t.text "message"
    t.bigint "resumed_from_id"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["allocation_run_template_group_id"], name: "idx_agr_on_group"
    t.index ["entity_id", "status"], name: "index_allocation_group_runs_on_entity_id_and_status"
    t.index ["entity_id"], name: "index_allocation_group_runs_on_entity_id"
    t.index ["resumed_from_id"], name: "index_allocation_group_runs_on_resumed_from_id"
    t.index ["user_id"], name: "index_allocation_group_runs_on_user_id"
  end

  create_table "allocation_run_formula_stats", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "allocation_run_id", null: false
    t.bigint "fund_formula_id", null: false
    t.string "formula_name", limit: 125
    t.string "rule_type", limit: 50
    t.integer "sequence"
    t.integer "entries_count", default: 0, null: false
    t.integer "zero_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.integer "duration_ms"
    t.string "fingerprint", limit: 64
    t.json "json_fields"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["allocation_run_id", "fund_formula_id"], name: "idx_allocation_run_formula_stats_unique", unique: true
    t.index ["entity_id"], name: "index_allocation_run_formula_stats_on_entity_id"
    t.index ["fund_id"], name: "index_allocation_run_formula_stats_on_fund_id"
  end

  create_table "allocation_run_replaced_entries", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "replaced_by_run_id", null: false
    t.bigint "allocation_run_id"
    t.bigint "fund_formula_id"
    t.bigint "capital_commitment_id"
    t.string "name", limit: 125
    t.string "entry_type", limit: 60
    t.date "reporting_date", null: false
    t.boolean "cumulative", default: false, null: false
    t.decimal "amount_cents", precision: 30, scale: 8, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.index ["entity_id"], name: "idx_allocation_run_replaced_entries_entity"
    t.index ["fund_id"], name: "idx_allocation_run_replaced_entries_fund"
    t.index ["replaced_by_run_id", "name"], name: "idx_allocation_run_replaced_entries_run_name"
  end

  create_table "allocation_run_reports", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "user_id", null: false
    t.bigint "allocation_run_id", null: false
    t.string "status", limit: 10, default: "Pending", null: false
    t.json "json_fields"
    t.text "message"
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["allocation_run_id"], name: "idx_allocation_run_reports_unique_run", unique: true
    t.index ["entity_id"], name: "index_allocation_run_reports_on_entity_id"
    t.index ["fund_id"], name: "index_allocation_run_reports_on_fund_id"
    t.index ["user_id"], name: "index_allocation_run_reports_on_user_id"
  end

  create_table "allocation_run_template_group_items", force: :cascade do |t|
    t.bigint "allocation_run_template_group_id", null: false
    t.bigint "allocation_run_template_id", null: false
    t.integer "position", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["allocation_run_template_group_id", "allocation_run_template_id"], name: "idx_atg_items_unique_template_per_group", unique: true
    t.index ["allocation_run_template_group_id"], name: "idx_atg_items_on_group"
    t.index ["allocation_run_template_id"], name: "idx_atg_items_on_template"
  end

  create_table "allocation_run_template_groups", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "name"], name: "index_allocation_run_template_groups_on_entity_id_and_name", unique: true
    t.index ["entity_id"], name: "index_allocation_run_template_groups_on_entity_id"
    t.index ["user_id"], name: "index_allocation_run_template_groups_on_user_id"
  end

  create_table "allocation_run_templates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.string "rule_for", limit: 10
    t.string "tag_list"
    t.boolean "run_allocations", default: true, null: false
    t.boolean "generate_soa", default: false, null: false
    t.string "statement_for", limit: 20
    t.bigint "statement_document_id"
    t.boolean "fund_ratios", default: false, null: false
    t.boolean "explain", default: false, null: false
    t.boolean "sample", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "name"], name: "index_allocation_run_templates_on_entity_id_and_name", unique: true
    t.index ["entity_id"], name: "index_allocation_run_templates_on_entity_id"
    t.index ["fund_id"], name: "index_allocation_run_templates_on_fund_id"
    t.index ["statement_document_id"], name: "index_allocation_run_templates_on_statement_document_id"
    t.index ["user_id"], name: "index_allocation_run_templates_on_user_id"
  end

  create_table "allocation_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "user_id", null: false
    t.date "start_date"
    t.date "end_date"
    t.boolean "fund_ratios"
    t.boolean "generate_soa"
    t.string "template_name", limit: 50
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rule_for", limit: 10, default: "Accounting"
    t.boolean "run_allocations", default: true
    t.text "status"
    t.string "tag_list"
    t.boolean "locked", default: false
    t.string "statement_for", limit: 20
    t.json "receipt"
    t.index ["entity_id"], name: "index_allocation_runs_on_entity_id"
    t.index ["fund_id"], name: "index_allocation_runs_on_fund_id"
    t.index ["user_id"], name: "index_allocation_runs_on_user_id"
  end

  create_table "allocations", force: :cascade do |t|
    t.bigint "offer_id", null: false
    t.bigint "interest_id", null: false
    t.bigint "secondary_sale_id", null: false
    t.bigint "entity_id", null: false
    t.decimal "quantity", precision: 10, scale: 2, default: "0.0"
    t.decimal "avail_offer_quantity", precision: 10, scale: 2, default: "0.0"
    t.decimal "avail_interest_quantity", precision: 10, scale: 2, default: "0.0"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.text "notes"
    t.boolean "verified", default: false
    t.bigint "document_folder_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "json_fields"
    t.decimal "price", precision: 20, scale: 2, default: "0.0"
    t.timestamp "deleted_at"
    t.bigint "import_upload_id"
    t.bigint "form_type_id"
    t.index ["deleted_at"], name: "index_allocations_on_deleted_at"
    t.index ["document_folder_id"], name: "index_allocations_on_document_folder_id"
    t.index ["entity_id"], name: "index_allocations_on_entity_id"
    t.index ["form_type_id"], name: "index_allocations_on_form_type_id"
    t.index ["interest_id"], name: "index_allocations_on_interest_id"
    t.index ["offer_id"], name: "index_allocations_on_offer_id"
    t.index ["secondary_sale_id"], name: "index_allocations_on_secondary_sale_id"
  end

  create_table "aml_reports", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.string "match_status"
    t.json "response_data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "request_data"
    t.bigint "document_folder_id"
    t.string "custom_name"
    t.string "request_id"
    t.datetime "birth_date"
    t.string "PAN"
    t.index ["document_folder_id"], name: "index_aml_reports_on_document_folder_id"
    t.index ["entity_id"], name: "index_aml_reports_on_entity_id"
    t.index ["investor_id"], name: "index_aml_reports_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_aml_reports_on_investor_kyc_id"
  end

  create_table "api_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "devise_api_token_id", null: false
    t.string "name", limit: 100, null: false
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["devise_api_token_id"], name: "index_api_tokens_on_devise_api_token_id", unique: true
    t.index ["user_id", "revoked_at"], name: "index_api_tokens_on_user_id_and_revoked_at"
  end

  create_table "approval_makers", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "approvable_type", limit: 40, null: false
    t.bigint "approvable_id", null: false
    t.bigint "user_id", null: false
    t.string "role", limit: 20, null: false
    t.datetime "created_at", null: false
    t.index ["approvable_type", "approvable_id", "user_id"], name: "index_approval_makers_on_approvable_and_user", unique: true
    t.index ["entity_id"], name: "index_approval_makers_on_entity_id"
    t.index ["user_id"], name: "index_approval_makers_on_user_id"
  end

  create_table "approval_responses", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "response_entity_id", null: false
    t.bigint "response_user_id"
    t.bigint "approval_id", null: false
    t.string "status", limit: 50
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "investor_id", null: false
    t.boolean "notification_sent", default: false
    t.timestamp "deleted_at"
    t.bigint "form_type_id"
    t.json "json_fields"
    t.string "owner_type"
    t.bigint "owner_id"
    t.bigint "document_folder_id"
    t.index ["approval_id"], name: "index_approval_responses_on_approval_id"
    t.index ["deleted_at"], name: "index_approval_responses_on_deleted_at"
    t.index ["document_folder_id"], name: "index_approval_responses_on_document_folder_id"
    t.index ["entity_id"], name: "index_approval_responses_on_entity_id"
    t.index ["form_type_id"], name: "index_approval_responses_on_form_type_id"
    t.index ["investor_id"], name: "index_approval_responses_on_investor_id"
    t.index ["owner_type", "owner_id"], name: "index_approval_responses_on_owner"
    t.index ["response_entity_id"], name: "index_approval_responses_on_response_entity_id"
    t.index ["response_user_id"], name: "index_approval_responses_on_response_user_id"
  end

  create_table "approvals", force: :cascade do |t|
    t.string "title"
    t.bigint "entity_id", null: false
    t.integer "approved_count", default: 0
    t.integer "rejected_count", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "pending_count", default: 0
    t.boolean "approved", default: false
    t.bigint "form_type_id"
    t.date "due_date"
    t.bigint "document_folder_id"
    t.string "response_status"
    t.boolean "locked"
    t.json "json_fields"
    t.string "owner_type"
    t.bigint "owner_id"
    t.boolean "enable_approval_show_kycs", default: false
    t.boolean "response_enabled_email", default: false, null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_approvals_on_deleted_at"
    t.index ["document_folder_id"], name: "index_approvals_on_document_folder_id"
    t.index ["entity_id"], name: "index_approvals_on_entity_id"
    t.index ["form_type_id"], name: "index_approvals_on_form_type_id"
    t.index ["owner_type", "owner_id"], name: "index_approvals_on_owner"
  end

  create_table "assistant_tasks", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.string "assistant_type", limit: 50
    t.string "assistant_metadata"
    t.string "period", limit: 10
    t.string "tag_list"
    t.text "instructions"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_assistant_tasks_on_entity_id"
    t.index ["user_id"], name: "index_assistant_tasks_on_user_id"
  end

  create_table "audits", force: :cascade do |t|
    t.integer "auditable_id"
    t.string "auditable_type"
    t.integer "associated_id"
    t.string "associated_type"
    t.integer "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.text "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at"
    t.bigint "entity_id"
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["entity_id", "id"], name: "index_audits_on_entity_id_and_id"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "bank_detail_changes", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.bigint "changed_by_id"
    t.string "changed_by_side", limit: 10, null: false
    t.string "source", limit: 20, default: "other", null: false
    t.string "changed_fields", limit: 100, null: false
    t.string "old_account_last4", limit: 4
    t.string "new_account_last4", limit: 4
    t.string "old_ifsc", limit: 20
    t.string "new_ifsc", limit: 20
    t.json "changed_custom_fields"
    t.string "status", limit: 12, default: "awaiting", null: false
    t.bigint "confirmed_by_id"
    t.datetime "confirmed_at"
    t.boolean "only_approver", default: false, null: false
    t.datetime "investor_notified_at"
    t.text "investor_recipient_ids"
    t.datetime "approvers_notified_at"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["changed_by_id"], name: "index_bank_detail_changes_on_changed_by_id"
    t.index ["confirmed_by_id"], name: "index_bank_detail_changes_on_confirmed_by_id"
    t.index ["deleted_at"], name: "index_bank_detail_changes_on_deleted_at"
    t.index ["entity_id", "status"], name: "index_bank_detail_changes_on_entity_id_and_status"
    t.index ["investor_kyc_id", "status"], name: "index_bank_detail_changes_on_investor_kyc_id_and_status"
  end

  create_table "bank_feed_deposits", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "transaction_id", limit: 100, null: false
    t.string "account_id", limit: 100
    t.string "account_mask", limit: 10
    t.date "date", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, null: false
    t.string "currency", limit: 5
    t.string "description", limit: 1000
    t.string "counterparty_name"
    t.datetime "withdrawn_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_bank_feed_deposits_on_entity_id"
    t.index ["fund_id", "date"], name: "index_bank_feed_deposits_on_fund_id_and_date"
    t.index ["integration_connection_id", "transaction_id"], name: "idx_bank_feed_deposits_conn_txn", unique: true
  end

  create_table "benchmark_rates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "benchmark", limit: 20, null: false
    t.date "rate_on", null: false
    t.decimal "rate_pct", precision: 9, scale: 6, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "benchmark", "rate_on"], name: "index_benchmark_rates_on_entity_id_and_benchmark_and_rate_on", unique: true
  end

  create_table "blazer_audits", force: :cascade do |t|
    t.bigint "user_id"
    t.bigint "query_id"
    t.text "statement"
    t.string "data_source"
    t.datetime "created_at"
    t.index ["query_id"], name: "index_blazer_audits_on_query_id"
    t.index ["user_id"], name: "index_blazer_audits_on_user_id"
  end

  create_table "blazer_checks", force: :cascade do |t|
    t.bigint "creator_id"
    t.bigint "query_id"
    t.string "state"
    t.string "schedule"
    t.text "emails"
    t.text "slack_channels"
    t.string "check_type"
    t.text "message"
    t.datetime "last_run_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["creator_id"], name: "index_blazer_checks_on_creator_id"
    t.index ["query_id"], name: "index_blazer_checks_on_query_id"
  end

  create_table "blazer_dashboard_queries", force: :cascade do |t|
    t.bigint "dashboard_id"
    t.bigint "query_id"
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dashboard_id"], name: "index_blazer_dashboard_queries_on_dashboard_id"
    t.index ["query_id"], name: "index_blazer_dashboard_queries_on_query_id"
  end

  create_table "blazer_dashboards", force: :cascade do |t|
    t.bigint "creator_id"
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["creator_id"], name: "index_blazer_dashboards_on_creator_id"
  end

  create_table "blazer_queries", force: :cascade do |t|
    t.bigint "creator_id"
    t.string "name"
    t.text "description"
    t.text "statement"
    t.string "data_source"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["creator_id"], name: "index_blazer_queries_on_creator_id"
  end

  create_table "blogs", force: :cascade do |t|
    t.string "title"
    t.string "tag_list", limit: 100
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "call_fees", force: :cascade do |t|
    t.string "name", limit: 50
    t.date "start_date"
    t.date "end_date"
    t.string "notes"
    t.string "fee_type", limit: 20
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_call_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "formula", default: false
    t.index ["capital_call_id"], name: "index_call_fees_on_capital_call_id"
    t.index ["entity_id"], name: "index_call_fees_on_entity_id"
    t.index ["fund_id"], name: "index_call_fees_on_fund_id"
  end

  create_table "capital_calls", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name"
    t.decimal "percentage_called", precision: 11, scale: 8, default: "0.0"
    t.decimal "collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.date "due_date"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "form_type_id"
    t.boolean "approved", default: false
    t.bigint "approved_by_user_id"
    t.boolean "manual_generation", default: false
    t.boolean "generate_remittances", default: true
    t.boolean "generate_remittances_verified", default: false
    t.datetime "deleted_at"
    t.date "call_date"
    t.bigint "document_folder_id"
    t.text "unit_prices"
    t.string "fund_closes"
    t.decimal "capital_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "other_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.string "call_basis", limit: 40
    t.decimal "amount_to_be_called_cents", precision: 20, scale: 2, default: "0.0"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.boolean "send_call_notice_flag", default: true
    t.boolean "send_payment_notification_flag", default: true
    t.string "fee_formula_ids"
    t.json "close_percentages"
    t.datetime "units_job_finished_at"
    t.json "excluded_commitment_ids"
    t.boolean "cover_shortfall"
    t.boolean "cap_at_undrawn", default: false, null: false
    t.json "allocation_summary"
    t.index ["approved_by_user_id"], name: "index_capital_calls_on_approved_by_user_id"
    t.index ["deleted_at"], name: "index_capital_calls_on_deleted_at"
    t.index ["document_folder_id"], name: "index_capital_calls_on_document_folder_id"
    t.index ["entity_id"], name: "index_capital_calls_on_entity_id"
    t.index ["form_type_id"], name: "index_capital_calls_on_form_type_id"
    t.index ["fund_id"], name: "index_capital_calls_on_fund_id"
  end

  create_table "capital_commitments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "fund_id", null: false
    t.decimal "committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "form_type_id"
    t.decimal "percentage", precision: 20, scale: 10, default: "0.0"
    t.bigint "ppm_number", default: 0
    t.string "folio_id", limit: 40
    t.bigint "investor_signatory_id"
    t.boolean "esign_required", default: false
    t.boolean "esign_completed", default: false
    t.string "esign_provider", limit: 10
    t.string "esign_link"
    t.decimal "call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "distribution_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "onboarding_completed", default: false
    t.datetime "deleted_at"
    t.bigint "investor_kyc_id"
    t.string "investor_name"
    t.bigint "document_folder_id"
    t.string "unit_type", limit: 40
    t.decimal "total_fund_units_quantity", precision: 26, scale: 8, default: "0.0"
    t.decimal "total_allocated_income_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "total_allocated_expense_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "total_units_premium_cents", precision: 20, scale: 2, default: "0.0"
    t.string "fund_close"
    t.string "virtual_bank_account", limit: 20
    t.string "folio_currency", limit: 5
    t.decimal "folio_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "adjustment_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "adjustment_folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "orig_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "orig_folio_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "exchange_rate_id"
    t.boolean "is_feeder_fund", default: false
    t.date "commitment_date"
    t.virtual "generated_deleted", type: :datetime, null: false, as: "ifnull(`deleted_at`,'1900-01-01 00:00:00')"
    t.json "json_fields"
    t.string "esign_emails"
    t.bigint "import_upload_id"
    t.decimal "other_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "arrear_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "arrear_folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.string "slug"
    t.boolean "compliant", default: false
    t.bigint "feeder_fund_id"
    t.decimal "tracking_collected_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_distribution_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_committed_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_orig_committed_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_adjustment_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "total_units_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.integer "lock_version", default: 0, null: false
    t.index ["commitment_date"], name: "index_capital_commitments_on_commitment_date"
    t.index ["deleted_at"], name: "index_capital_commitments_on_deleted_at"
    t.index ["document_folder_id"], name: "index_capital_commitments_on_document_folder_id"
    t.index ["entity_id"], name: "index_capital_commitments_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_capital_commitments_on_exchange_rate_id"
    t.index ["feeder_fund_id"], name: "index_capital_commitments_on_feeder_fund_id"
    t.index ["form_type_id"], name: "index_capital_commitments_on_form_type_id"
    t.index ["fund_id", "folio_id", "generated_deleted"], name: "unique_commitment", unique: true
    t.index ["fund_id"], name: "index_capital_commitments_on_fund_id"
    t.index ["investor_id"], name: "index_capital_commitments_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_capital_commitments_on_investor_kyc_id"
    t.index ["investor_signatory_id"], name: "index_capital_commitments_on_investor_signatory_id"
    t.index ["slug"], name: "index_capital_commitments_on_slug", unique: true
  end

  create_table "capital_distribution_payments", force: :cascade do |t|
    t.bigint "fund_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "capital_distribution_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "form_type_id"
    t.decimal "income_cents", precision: 20, scale: 2, default: "0.0"
    t.date "payment_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "completed", default: false
    t.decimal "percentage", precision: 12, scale: 8, default: "0.0"
    t.string "folio_id", limit: 40
    t.bigint "capital_commitment_id"
    t.datetime "deleted_at"
    t.string "investor_name"
    t.decimal "units_quantity", precision: 26, scale: 8, default: "0.0"
    t.bigint "document_folder_id"
    t.decimal "cost_of_investment_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "exchange_rate_id"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.decimal "net_of_account_entries_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "net_payable_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "income_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "cost_of_investment_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "reinvestment_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "reinvestment_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "gross_payable_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "gross_of_account_entries_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_net_payable_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_gross_payable_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_reinvestment_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "notification_sent", default: false, null: false
    t.decimal "tax_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "expense_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "display_only_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_income_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_expense_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_tax_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_display_only_with_fees_cents", precision: 20, scale: 2, default: "0.0"
    t.json "allocation_breakdown"
    t.index ["capital_commitment_id"], name: "index_capital_distribution_payments_on_capital_commitment_id"
    t.index ["capital_distribution_id"], name: "index_capital_distribution_payments_on_capital_distribution_id"
    t.index ["deleted_at"], name: "index_capital_distribution_payments_on_deleted_at"
    t.index ["document_folder_id"], name: "index_capital_distribution_payments_on_document_folder_id"
    t.index ["entity_id"], name: "index_capital_distribution_payments_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_capital_distribution_payments_on_exchange_rate_id"
    t.index ["form_type_id"], name: "index_capital_distribution_payments_on_form_type_id"
    t.index ["fund_id"], name: "index_capital_distribution_payments_on_fund_id"
    t.index ["investor_id"], name: "index_capital_distribution_payments_on_investor_id"
  end

  create_table "capital_distributions", force: :cascade do |t|
    t.bigint "fund_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "form_type_id"
    t.decimal "gross_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "carry_cents", precision: 20, scale: 2, default: "0.0"
    t.date "distribution_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "title"
    t.boolean "completed", default: false
    t.decimal "distribution_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "net_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "approved", default: false
    t.bigint "approved_by_user_id"
    t.boolean "manual_generation", default: false
    t.boolean "generate_payments", default: true
    t.boolean "generate_payments_paid", default: false
    t.datetime "deleted_at"
    t.decimal "fee_cents", precision: 20, scale: 2, default: "0.0"
    t.text "unit_prices"
    t.decimal "reinvestment_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "document_folder_id"
    t.decimal "cost_of_investment_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "capital_commitment_id"
    t.integer "distribution_on", default: 0
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.text "notes"
    t.boolean "compliant", default: false
    t.decimal "income_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.boolean "send_notification_on_complete", default: true
    t.decimal "completed_distribution_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.datetime "units_job_finished_at"
    t.index ["approved_by_user_id"], name: "index_capital_distributions_on_approved_by_user_id"
    t.index ["capital_commitment_id"], name: "index_capital_distributions_on_capital_commitment_id"
    t.index ["deleted_at"], name: "index_capital_distributions_on_deleted_at"
    t.index ["document_folder_id"], name: "index_capital_distributions_on_document_folder_id"
    t.index ["entity_id"], name: "index_capital_distributions_on_entity_id"
    t.index ["form_type_id"], name: "index_capital_distributions_on_form_type_id"
    t.index ["fund_id"], name: "index_capital_distributions_on_fund_id"
  end

  create_table "capital_remittance_payments", force: :cascade do |t|
    t.bigint "fund_id", null: false
    t.bigint "capital_remittance_id", null: false
    t.bigint "entity_id", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.date "payment_date"
    t.text "payment_proof_data"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "reference_no", limit: 40
    t.decimal "folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "exchange_rate_id"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.datetime "deleted_at"
    t.boolean "payment_notification_sent", default: false
    t.bigint "investor_id"
    t.decimal "tracking_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.bigint "form_type_id"
    t.boolean "convert_to_fund_currency", default: true, null: false
    t.index ["capital_remittance_id"], name: "index_capital_remittance_payments_on_capital_remittance_id"
    t.index ["deleted_at"], name: "index_capital_remittance_payments_on_deleted_at"
    t.index ["entity_id"], name: "index_capital_remittance_payments_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_capital_remittance_payments_on_exchange_rate_id"
    t.index ["form_type_id"], name: "index_capital_remittance_payments_on_form_type_id"
    t.index ["fund_id"], name: "index_capital_remittance_payments_on_fund_id"
    t.index ["payment_date"], name: "index_capital_remittance_payments_on_payment_date"
  end

  create_table "capital_remittances", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_call_id", null: false
    t.bigint "investor_id", null: false
    t.string "status", limit: 10
    t.decimal "call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "capital_commitment_id", null: false
    t.bigint "form_type_id"
    t.boolean "verified", default: false
    t.text "payment_proof_data"
    t.string "folio_id", limit: 40
    t.date "payment_date"
    t.datetime "deleted_at"
    t.string "investor_name"
    t.bigint "document_folder_id"
    t.decimal "units_quantity", precision: 26, scale: 8, default: "0.0"
    t.boolean "notification_sent", default: false
    t.decimal "committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "exchange_rate_id"
    t.string "created_by", limit: 10
    t.decimal "capital_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "other_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_capital_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_other_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "computed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "percentage", precision: 12, scale: 8, default: "0.0"
    t.date "remittance_date"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.decimal "arrear_folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "arrear_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "compliant", default: false
    t.decimal "tracking_collected_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_call_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "investment_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_investment_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.string "call_basis", limit: 40
    t.json "allocation_breakdown"
    t.index ["capital_call_id"], name: "index_capital_remittances_on_capital_call_id"
    t.index ["capital_commitment_id"], name: "index_capital_remittances_on_capital_commitment_id"
    t.index ["deleted_at"], name: "index_capital_remittances_on_deleted_at"
    t.index ["document_folder_id"], name: "index_capital_remittances_on_document_folder_id"
    t.index ["entity_id"], name: "index_capital_remittances_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_capital_remittances_on_exchange_rate_id"
    t.index ["form_type_id"], name: "index_capital_remittances_on_form_type_id"
    t.index ["fund_id"], name: "index_capital_remittances_on_fund_id"
    t.index ["investor_id"], name: "index_capital_remittances_on_investor_id"
    t.index ["remittance_date"], name: "index_capital_remittances_on_remittance_date"
  end

  create_table "chats", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "ruby_llm_model_id"
    t.bigint "entity_id"
    t.bigint "user_id"
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "name"
    t.boolean "enable_broadcast", default: true, null: false
    t.string "assistant_type", limit: 50
    t.boolean "cancelled", default: false, null: false
    t.string "claim_token"
    t.datetime "claimed_until"
    t.index ["claimed_until"], name: "index_chats_on_claimed_until"
    t.index ["entity_id"], name: "index_chats_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_chats_on_owner"
    t.index ["ruby_llm_model_id"], name: "index_chats_on_ruby_llm_model_id"
    t.index ["user_id"], name: "index_chats_on_user_id"
  end

  create_table "ci_profiles", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id"
    t.string "title"
    t.string "geography", limit: 50
    t.string "stage", limit: 50
    t.string "sector", limit: 50
    t.decimal "fund_size_cents", precision: 20, scale: 2
    t.decimal "min_investment_cents", precision: 20, scale: 2
    t.string "status"
    t.string "currency", limit: 3
    t.text "details"
    t.bigint "form_type_id"
    t.text "properties"
    t.text "track_record"
    t.bigint "document_folder_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "index_ci_profiles_on_deleted_at"
    t.index ["entity_id"], name: "index_ci_profiles_on_entity_id"
    t.index ["fund_id"], name: "index_ci_profiles_on_fund_id"
  end

  create_table "ci_track_records", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "name", limit: 50
    t.decimal "value", precision: 20, scale: 4
    t.string "prefix", limit: 5
    t.string "suffix", limit: 5
    t.string "details"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "investment_opportunity_id"
    t.string "owner_type"
    t.bigint "owner_id"
    t.index ["entity_id"], name: "index_ci_track_records_on_entity_id"
    t.index ["investment_opportunity_id"], name: "index_ci_track_records_on_investment_opportunity_id"
    t.index ["owner_type", "owner_id"], name: "index_ci_track_records_on_owner"
  end

  create_table "ci_widgets", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "title"
    t.text "details"
    t.string "url"
    t.string "image_placement", limit: 6, default: "Left"
    t.text "image_data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "investment_opportunity_id"
    t.string "owner_type"
    t.bigint "owner_id"
    t.text "details_top"
    t.text "embed_script"
    t.index ["entity_id"], name: "index_ci_widgets_on_entity_id"
    t.index ["investment_opportunity_id"], name: "index_ci_widgets_on_investment_opportunity_id"
    t.index ["owner_type", "owner_id"], name: "index_ci_widgets_on_owner"
  end

  create_table "ckyc_connections", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "environment", limit: 10, default: "uat", null: false
    t.string "re_id", limit: 30
    t.string "branch_code", limit: 30
    t.string "region_code", limit: 30
    t.string "service_url"
    t.string "api_client_id", limit: 100
    t.text "api_client_secret"
    t.string "status", limit: 20, default: "not_tested", null: false
    t.datetime "last_tested_at"
    t.string "last_test_message"
    t.date "encryption_cert_expires_on"
    t.date "signing_cert_expires_on"
    t.date "mtls_cert_expires_on"
    t.json "expiry_alerts"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "encryption_cert_pem"
    t.text "signing_cert_pem"
    t.text "mtls_cert_pem"
    t.text "signing_private_key"
    t.integer "request_number", default: 0, null: false
    t.date "setup_alerted_on"
    t.string "server_ip", limit: 45
    t.index ["entity_id"], name: "index_ckyc_connections_on_entity_id", unique: true
  end

  create_table "ckyc_districts", force: :cascade do |t|
    t.string "state_code", limit: 4, null: false
    t.string "state_name", limit: 60, null: false
    t.integer "district_code", null: false
    t.string "district_name", limit: 80, null: false
    t.string "pincode", limit: 6
    t.index ["pincode"], name: "index_ckyc_districts_on_pincode"
    t.index ["state_code", "district_code"], name: "index_ckyc_districts_on_state_code_and_district_code"
  end

  create_table "ckyc_identities", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "pan", limit: 10, null: false
    t.string "customer_type", limit: 15, default: "individual", null: false
    t.string "customer_ref", limit: 40
    t.string "ckyc_number", limit: 20
    t.string "ckyc_reference_id", limit: 40
    t.datetime "last_searched_at"
    t.datetime "consent_on_file_at"
    t.string "ckyc_status", limit: 20, default: "not_registered", null: false
    t.bigint "current_submission_id"
    t.integer "otp_send_count", default: 0, null: false
    t.datetime "otp_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["customer_ref"], name: "index_ckyc_identities_on_customer_ref", unique: true
    t.index ["entity_id", "ckyc_status"], name: "index_ckyc_identities_on_entity_id_and_ckyc_status"
    t.index ["entity_id", "pan"], name: "index_ckyc_identities_on_entity_id_and_pan", unique: true
  end

  create_table "ckyc_submissions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "ckyc_identity_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "status", limit: 20, default: "waiting_to_send", null: false
    t.string "digio_reference_id", limit: 60
    t.string "digio_status", limit: 40
    t.text "remarks"
    t.string "result_ckyc_number", limit: 20
    t.json "request_snapshot"
    t.json "response_log"
    t.json "matches"
    t.date "decision_deadline_on"
    t.string "decision", limit: 4
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.integer "attempts", default: 0, null: false
    t.datetime "next_poll_at"
    t.bigint "submitted_by_id"
    t.datetime "submitted_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ckyc_identity_id", "created_at"], name: "index_ckyc_submissions_on_ckyc_identity_id_and_created_at"
    t.index ["entity_id"], name: "index_ckyc_submissions_on_entity_id"
    t.index ["investor_kyc_id"], name: "index_ckyc_submissions_on_investor_kyc_id"
    t.index ["status", "next_poll_at"], name: "index_ckyc_submissions_on_status_and_next_poll_at"
  end

  create_table "commitment_adjustments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id", null: false
    t.decimal "pre_adjustment_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "folio_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "post_adjustment_cents", precision: 20, scale: 2, default: "0.0"
    t.text "reason"
    t.date "as_of"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "exchange_rate_id"
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "adjustment_type", limit: 20, default: "Top Up", null: false
    t.datetime "deleted_at"
    t.decimal "tracking_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.date "transfer_date"
    t.index ["capital_commitment_id"], name: "index_commitment_adjustments_on_capital_commitment_id"
    t.index ["deleted_at"], name: "index_commitment_adjustments_on_deleted_at"
    t.index ["entity_id"], name: "index_commitment_adjustments_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_commitment_adjustments_on_exchange_rate_id"
    t.index ["fund_id"], name: "index_commitment_adjustments_on_fund_id"
    t.index ["owner_type", "owner_id"], name: "index_commitment_adjustments_on_owner"
  end

  create_table "compliance_check_drafts", force: :cascade do |t|
    t.bigint "entity_id"
    t.bigint "compliance_pack_version_id", null: false
    t.bigint "user_id", null: false
    t.text "sentence", null: false
    t.json "sent_context"
    t.json "draft"
    t.json "test_result"
    t.bigint "test_fund_id"
    t.string "status", limit: 10, default: "drafting", null: false
    t.string "failure_reason", limit: 120
    t.string "saved_check_key", limit: 80
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["compliance_pack_version_id"], name: "index_compliance_check_drafts_on_compliance_pack_version_id"
    t.index ["entity_id"], name: "index_compliance_check_drafts_on_entity_id"
    t.index ["user_id"], name: "index_compliance_check_drafts_on_user_id"
  end

  create_table "compliance_duties", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_compliance_pack_id", null: false
    t.string "duty_key", limit: 80, null: false
    t.string "period_key", limit: 20, default: "", null: false
    t.string "subject_type", limit: 40, default: "", null: false
    t.bigint "subject_id", default: 0, null: false
    t.date "period_end"
    t.date "due_on"
    t.bigint "owner_id"
    t.bigint "done_by_id"
    t.date "done_on"
    t.text "note"
    t.text "ai_notes"
    t.bigint "document_folder_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_compliance_duties_on_deleted_at"
    t.index ["entity_id"], name: "index_compliance_duties_on_entity_id"
    t.index ["fund_compliance_pack_id", "duty_key", "period_key", "subject_type", "subject_id"], name: "idx_cduty_unique", unique: true
    t.index ["fund_compliance_pack_id"], name: "index_compliance_duties_on_fund_compliance_pack_id"
  end

  create_table "compliance_entity_setups", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.json "input_mappings"
    t.json "reference_lists"
    t.bigint "owner_id"
    t.json "ai_settings"
    t.boolean "monitoring_enabled", default: false, null: false
    t.date "monitoring_since"
    t.string "time_zone", limit: 50, default: "Asia/Kolkata", null: false
    t.date "last_digest_on"
    t.json "digest_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "onboarding"
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_compliance_entity_setups_on_deleted_at"
    t.index ["entity_id"], name: "index_compliance_entity_setups_on_entity_id", unique: true
  end

  create_table "compliance_pack_versions", force: :cascade do |t|
    t.bigint "compliance_pack_id", null: false
    t.integer "version_no", null: false
    t.date "effective_from"
    t.string "status", limit: 10, default: "draft", null: false
    t.bigint "corrects_version_id"
    t.string "applicability", limit: 12, default: "all", null: false
    t.date "applicability_date"
    t.date "transition_ends_on"
    t.boolean "allows_early_adoption", default: false, null: false
    t.json "definition"
    t.datetime "tested_at"
    t.bigint "tested_by_id"
    t.string "counsel_reviewer", limit: 120
    t.date "counsel_reviewed_on"
    t.bigint "published_by_id"
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["compliance_pack_id", "version_no"], name: "idx_cpv_pack_version", unique: true
    t.index ["compliance_pack_id"], name: "index_compliance_pack_versions_on_compliance_pack_id"
  end

  create_table "compliance_packs", force: :cascade do |t|
    t.bigint "entity_id"
    t.string "name", limit: 120, null: false
    t.string "regime", limit: 30, default: "SEBI", null: false
    t.boolean "locked", default: false, null: false
    t.string "time_zone", limit: 50, default: "Asia/Kolkata", null: false
    t.date "retired_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_compliance_packs_on_entity_id"
  end

  create_table "compliance_register_items", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "fund_compliance_pack_id", null: false
    t.string "check_key", limit: 80, null: false
    t.string "status", limit: 16, default: "open", null: false
    t.bigint "first_result_id"
    t.bigint "last_result_id"
    t.date "opened_on"
    t.date "fix_by"
    t.bigint "assignee_id"
    t.decimal "approved_figure", precision: 20, scale: 4
    t.string "closed_reason", limit: 16
    t.date "closed_on"
    t.string "open_key", limit: 1
    t.boolean "reopened_worse", default: false, null: false
    t.date "escalated_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.bigint "approved_result_id"
    t.date "review_on"
    t.string "reopened_reason", limit: 12
    t.index ["deleted_at"], name: "index_compliance_register_items_on_deleted_at"
    t.index ["entity_id", "status"], name: "idx_creg_entity_status"
    t.index ["entity_id"], name: "index_compliance_register_items_on_entity_id"
    t.index ["fund_compliance_pack_id", "check_key", "open_key"], name: "idx_creg_open_item", unique: true
    t.index ["fund_compliance_pack_id"], name: "index_compliance_register_items_on_fund_compliance_pack_id"
    t.index ["fund_id"], name: "index_compliance_register_items_on_fund_id"
    t.index ["status", "review_on"], name: "idx_creg_review"
  end

  create_table "compliance_requests", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "target_type", limit: 40, null: false
    t.bigint "target_id", null: false
    t.string "check_key", limit: 80
    t.json "payload"
    t.text "reason"
    t.string "status", limit: 12, default: "pending", null: false
    t.boolean "self_approved", default: false, null: false
    t.bigint "requested_by_id", null: false
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.text "decision_note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_compliance_requests_on_deleted_at"
    t.index ["entity_id"], name: "index_compliance_requests_on_entity_id"
    t.index ["target_type", "target_id", "status"], name: "idx_creq_target_status"
  end

  create_table "compliance_results", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "compliance_run_id", null: false
    t.bigint "fund_compliance_pack_id", null: false
    t.bigint "compliance_pack_version_id", null: false
    t.string "check_key", limit: 80, null: false
    t.string "subject_type", limit: 40
    t.bigint "subject_id"
    t.string "outcome", limit: 16, null: false
    t.decimal "figure", precision: 20, scale: 4
    t.decimal "limit_value", precision: 20, scale: 4
    t.json "working"
    t.string "superseded_reason", limit: 20
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["check_key", "subject_type", "subject_id"], name: "idx_cres_subject"
    t.index ["compliance_run_id"], name: "index_compliance_results_on_compliance_run_id"
    t.index ["entity_id"], name: "index_compliance_results_on_entity_id"
    t.index ["fund_compliance_pack_id", "check_key", "id"], name: "idx_cres_pack_check_id"
    t.index ["fund_compliance_pack_id"], name: "index_compliance_results_on_fund_compliance_pack_id"
  end

  create_table "compliance_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.date "run_date", null: false
    t.string "trigger", limit: 10, default: "nightly", null: false
    t.string "status", limit: 10, default: "running", null: false
    t.datetime "finished_at"
    t.text "error_summary"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_compliance_runs_on_entity_id"
    t.index ["fund_id", "run_date", "trigger"], name: "idx_crun_fund_date_trigger"
    t.index ["fund_id"], name: "index_compliance_runs_on_fund_id"
  end

  create_table "corporate_action_suggestions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investment_instrument_id", null: false
    t.string "kind", limit: 10, null: false
    t.date "ex_date", null: false
    t.decimal "ratio", precision: 12, scale: 8
    t.decimal "amount_per_share_cents", precision: 20, scale: 2
    t.string "currency", limit: 5
    t.string "provider", limit: 20, null: false
    t.string "provider_ref", limit: 100, null: false
    t.string "subject"
    t.string "status", limit: 10, default: "pending", null: false
    t.bigint "resolved_by_id"
    t.datetime "resolved_at"
    t.bigint "stock_adjustment_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "provider_ref"], name: "idx_corporate_action_suggestions_ref", unique: true
    t.index ["entity_id", "status"], name: "index_corporate_action_suggestions_on_entity_id_and_status"
    t.index ["entity_id"], name: "index_corporate_action_suggestions_on_entity_id"
    t.index ["investment_instrument_id"], name: "index_corporate_action_suggestions_on_investment_instrument_id"
    t.index ["resolved_by_id"], name: "index_corporate_action_suggestions_on_resolved_by_id"
    t.index ["stock_adjustment_id"], name: "index_corporate_action_suggestions_on_stock_adjustment_id"
  end

  create_table "custom_grid_views", force: :cascade do |t|
    t.bigint "owner_id", null: false
    t.string "owner_type", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id", "owner_type"], name: "index_custom_grid_views_on_owner_id_and_owner_type"
  end

  create_table "custom_notifications", force: :cascade do |t|
    t.string "subject"
    t.text "body"
    t.string "whatsapp"
    t.bigint "entity_id", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "for_type", limit: 100
    t.boolean "show_details", default: false
    t.boolean "password_protect_attachment", default: false
    t.string "attachment_password"
    t.boolean "show_details_link", default: true
    t.string "email_method", limit: 100
    t.datetime "deleted_at"
    t.boolean "enabled", default: true
    t.bigint "document_folder_id"
    t.boolean "is_erb", default: false
    t.string "to", limit: 40
    t.string "attachment_names"
    t.boolean "latest", default: true
    t.string "tag", limit: 30
    t.boolean "latest_doc_only", default: true, null: false
    t.boolean "attachment_mandatory", default: false, null: false
    t.boolean "save_replies", default: false, null: false
    t.index ["deleted_at"], name: "index_custom_notifications_on_deleted_at"
    t.index ["document_folder_id"], name: "index_custom_notifications_on_document_folder_id"
    t.index ["entity_id"], name: "index_custom_notifications_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_custom_notifications_on_owner"
  end

  create_table "customer_support_escalations", force: :cascade do |t|
    t.bigint "agent_chat_session_id", null: false
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.string "reason", limit: 30, null: false
    t.text "summary"
    t.string "status", limit: 20, default: "open", null: false
    t.bigint "resolved_by_id"
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_chat_session_id"], name: "index_customer_support_escalations_on_agent_chat_session_id"
    t.index ["entity_id", "status"], name: "idx_escalations_entity_status"
    t.index ["entity_id"], name: "index_customer_support_escalations_on_entity_id"
    t.index ["resolved_by_id"], name: "index_customer_support_escalations_on_resolved_by_id"
    t.index ["status"], name: "index_customer_support_escalations_on_status"
    t.index ["user_id"], name: "index_customer_support_escalations_on_user_id"
  end

  create_table "dashboard_widgets", force: :cascade do |t|
    t.string "dashboard_name", limit: 30
    t.bigint "entity_id", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "widget_name", limit: 30
    t.string "tags", limit: 100
    t.integer "position"
    t.text "metadata"
    t.string "size", limit: 10
    t.boolean "enabled", default: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "display_name", default: false
    t.boolean "display_tag", default: false
    t.string "name", limit: 100, default: "Default"
    t.boolean "show_menu", default: true, null: false
    t.integer "import_upload_id"
    t.string "tag_list", limit: 20
    t.index ["entity_id"], name: "index_dashboard_widgets_on_entity_id"
    t.index ["import_upload_id"], name: "index_dashboard_widgets_on_import_upload_id"
    t.index ["owner_type", "owner_id"], name: "index_dashboard_widgets_on_owner"
  end

  create_table "deal_activities", force: :cascade do |t|
    t.bigint "deal_id", null: false
    t.bigint "deal_investor_id"
    t.date "by_date"
    t.string "status_temp", limit: 20
    t.string "completed", limit: 5, default: "No"
    t.integer "entity_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "title"
    t.text "details"
    t.integer "sequence"
    t.integer "days"
    t.datetime "deleted_at"
    t.integer "template_id"
    t.boolean "docs_required_for_completion", default: false
    t.boolean "details_required_for_na", default: false
    t.bigint "document_folder_id"
    t.string "status", default: "incomplete"
    t.text "tasks_csv"
    t.boolean "notify_employees", default: false
    t.boolean "notify_investor", default: false
    t.bigint "import_upload_id"
    t.index ["deal_id"], name: "index_deal_activities_on_deal_id"
    t.index ["deal_investor_id"], name: "index_deal_activities_on_deal_investor_id"
    t.index ["deleted_at"], name: "index_deal_activities_on_deleted_at"
    t.index ["document_folder_id"], name: "index_deal_activities_on_document_folder_id"
    t.index ["entity_id"], name: "index_deal_activities_on_entity_id"
    t.index ["import_upload_id"], name: "index_deal_activities_on_import_upload_id"
  end

  create_table "deal_docs", force: :cascade do |t|
    t.string "name"
    t.bigint "deal_id", null: false
    t.bigint "deal_investor_id"
    t.bigint "deal_activity_id"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "file_file_name"
    t.string "file_content_type"
    t.bigint "file_file_size"
    t.datetime "file_updated_at"
    t.datetime "deleted_at"
    t.integer "impressions_count", default: 0
    t.index ["deal_activity_id"], name: "index_deal_docs_on_deal_activity_id"
    t.index ["deal_id"], name: "index_deal_docs_on_deal_id"
    t.index ["deal_investor_id"], name: "index_deal_docs_on_deal_investor_id"
    t.index ["deleted_at"], name: "index_deal_docs_on_deleted_at"
    t.index ["user_id"], name: "index_deal_docs_on_user_id"
  end

  create_table "deal_ingest_addresses", force: :cascade do |t|
    t.bigint "deal_id", null: false
    t.string "address", limit: 100, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["address"], name: "index_deal_ingest_addresses_on_address", unique: true
    t.index ["deal_id"], name: "index_deal_ingest_addresses_on_deal_id", unique: true
  end

  create_table "deal_investors", force: :cascade do |t|
    t.bigint "deal_id", null: false
    t.bigint "investor_id", null: false
    t.string "status", limit: 20
    t.decimal "primary_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "secondary_investment_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "investor_entity_id"
    t.datetime "deleted_at"
    t.integer "impressions_count"
    t.integer "unread_messages_investor", default: 0
    t.integer "unread_messages_investee", default: 0
    t.integer "todays_messages_investor", default: 0
    t.integer "todays_messages_investee", default: 0
    t.decimal "pre_money_valuation_cents", precision: 20, scale: 2, default: "0.0"
    t.string "company_advisor", limit: 100
    t.string "investor_advisor", limit: 100
    t.string "investor_name"
    t.string "tier", limit: 20
    t.decimal "fee_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "document_folder_id"
    t.bigint "deal_activity_id"
    t.decimal "total_amount_cents", precision: 20, scale: 2
    t.string "tags"
    t.string "deal_lead"
    t.string "source"
    t.text "notes"
    t.json "json_fields"
    t.bigint "form_type_id"
    t.string "slug"
    t.virtual "generated_deleted", type: :datetime, null: false, as: "ifnull(`deleted_at`,'1900-01-01 00:00:00')"
    t.bigint "import_upload_id"
    t.datetime "status_changed_at"
    t.date "last_interaction_date"
    t.integer "ai_score"
    t.string "ai_grade", limit: 10
    t.string "decline_reason", limit: 100
    t.string "decline_comment", limit: 500
    t.bigint "investor_kyc_id"
    t.index ["deal_activity_id"], name: "index_deal_investors_on_deal_activity_id"
    t.index ["deal_id", "last_interaction_date"], name: "index_deal_investors_on_deal_id_and_last_interaction_date"
    t.index ["deal_id"], name: "index_deal_investors_on_deal_id"
    t.index ["deleted_at"], name: "index_deal_investors_on_deleted_at"
    t.index ["document_folder_id"], name: "index_deal_investors_on_document_folder_id"
    t.index ["entity_id"], name: "index_deal_investors_on_entity_id"
    t.index ["form_type_id"], name: "index_deal_investors_on_form_type_id"
    t.index ["import_upload_id"], name: "index_deal_investors_on_import_upload_id"
    t.index ["investor_entity_id"], name: "index_deal_investors_on_investor_entity_id"
    t.index ["investor_id", "deal_id", "generated_deleted"], name: "unique_deal_investor", unique: true
    t.index ["investor_id"], name: "index_deal_investors_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_deal_investors_on_investor_kyc_id"
    t.index ["slug"], name: "index_deal_investors_on_slug", unique: true
  end

  create_table "dealing_dates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.date "date", null: false
    t.datetime "cutoff_at", null: false
    t.boolean "has_subscriptions", default: false, null: false
    t.boolean "has_redemptions", default: false, null: false
    t.string "payment_timing", limit: 10, null: false
    t.string "status", limit: 10, default: "open", null: false
    t.bigint "subscription_call_id"
    t.bigint "redemption_distribution_id"
    t.json "settings_snapshot"
    t.json "gate_snapshot"
    t.bigint "confirmed_by_id"
    t.datetime "confirmed_at"
    t.bigint "closed_by_id"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["closed_by_id"], name: "index_dealing_dates_on_closed_by_id"
    t.index ["confirmed_by_id"], name: "index_dealing_dates_on_confirmed_by_id"
    t.index ["entity_id"], name: "index_dealing_dates_on_entity_id"
    t.index ["fund_id", "date"], name: "index_dealing_dates_on_fund_id_and_date", unique: true
    t.index ["fund_id", "status"], name: "index_dealing_dates_on_fund_id_and_status"
    t.index ["redemption_distribution_id"], name: "index_dealing_dates_on_redemption_distribution_id"
    t.index ["subscription_call_id"], name: "index_dealing_dates_on_subscription_call_id"
  end

  create_table "dealing_fills", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "dealing_date_id", null: false
    t.bigint "dealing_order_id", null: false
    t.bigint "fund_nav_id"
    t.string "kind", limit: 12, null: false
    t.string "unit_type", limit: 40, null: false
    t.decimal "requested_units", precision: 26, scale: 8, default: "0.0", null: false
    t.decimal "units", precision: 26, scale: 8, default: "0.0", null: false
    t.decimal "carried_units", precision: 26, scale: 8, default: "0.0", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "early_fee_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "nav_per_unit_cents", precision: 24, scale: 4, null: false
    t.bigint "capital_remittance_id"
    t.bigint "capital_distribution_payment_id"
    t.bigint "fund_unit_id"
    t.bigint "document_id"
    t.datetime "instructions_sent_at"
    t.datetime "document_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "gate_working"
    t.index ["capital_distribution_payment_id"], name: "index_dealing_fills_on_capital_distribution_payment_id"
    t.index ["capital_remittance_id"], name: "index_dealing_fills_on_capital_remittance_id"
    t.index ["dealing_date_id", "dealing_order_id"], name: "index_dealing_fills_on_dealing_date_id_and_dealing_order_id", unique: true
    t.index ["dealing_order_id"], name: "index_dealing_fills_on_dealing_order_id"
    t.index ["document_id"], name: "index_dealing_fills_on_document_id"
    t.index ["entity_id"], name: "index_dealing_fills_on_entity_id"
    t.index ["fund_id"], name: "index_dealing_fills_on_fund_id"
    t.index ["fund_nav_id"], name: "index_dealing_fills_on_fund_nav_id"
    t.index ["fund_unit_id"], name: "index_dealing_fills_on_fund_unit_id"
  end

  create_table "dealing_orders", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "capital_commitment_id"
    t.bigint "dealing_date_id", null: false
    t.bigint "capital_remittance_id"
    t.string "unit_type", limit: 40, null: false
    t.string "kind", limit: 12, null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.decimal "amount_cents", precision: 20, scale: 2
    t.decimal "units", precision: 26, scale: 8
    t.boolean "all_units", default: false, null: false
    t.datetime "received_at", null: false
    t.integer "rolled_count", default: 0, null: false
    t.string "source", limit: 10, default: "portal", null: false
    t.bigint "entered_by_id"
    t.bigint "import_upload_id"
    t.decimal "early_fee_pct", precision: 7, scale: 4, default: "0.0", null: false
    t.decimal "locked_units", precision: 26, scale: 8, default: "0.0", null: false
    t.bigint "accepted_by_id"
    t.datetime "accepted_at"
    t.string "rejected_reason"
    t.bigint "signatory_verified_by_id"
    t.datetime "signatory_verified_at"
    t.bigint "cancelled_by_id"
    t.datetime "cancelled_at"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "original_amount_cents", precision: 20, scale: 2
    t.bigint "amount_reduced_by_id"
    t.datetime "amount_reduced_at"
    t.bigint "investor_kyc_id"
    t.index ["accepted_by_id"], name: "index_dealing_orders_on_accepted_by_id"
    t.index ["amount_reduced_by_id"], name: "index_dealing_orders_on_amount_reduced_by_id"
    t.index ["cancelled_by_id"], name: "index_dealing_orders_on_cancelled_by_id"
    t.index ["capital_commitment_id"], name: "index_dealing_orders_on_capital_commitment_id"
    t.index ["capital_remittance_id"], name: "index_dealing_orders_on_capital_remittance_id"
    t.index ["dealing_date_id"], name: "index_dealing_orders_on_dealing_date_id"
    t.index ["entered_by_id"], name: "index_dealing_orders_on_entered_by_id"
    t.index ["entity_id"], name: "index_dealing_orders_on_entity_id"
    t.index ["fund_id", "kind", "status", "received_at"], name: "idx_on_fund_id_kind_status_received_at_91694c0c2a"
    t.index ["import_upload_id"], name: "index_dealing_orders_on_import_upload_id"
    t.index ["investor_id"], name: "index_dealing_orders_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_dealing_orders_on_investor_kyc_id"
    t.index ["signatory_verified_by_id"], name: "index_dealing_orders_on_signatory_verified_by_id"
  end

  create_table "deals", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "name"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.string "status", limit: 20
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "activity_list"
    t.date "start_date"
    t.date "end_date"
    t.datetime "deleted_at"
    t.integer "impressions_count", default: 0
    t.boolean "archived", default: false
    t.string "currency", limit: 10
    t.string "units", limit: 15
    t.bigint "form_type_id"
    t.bigint "clone_from_id"
    t.bigint "data_room_folder_id"
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.json "card_view_attrs"
    t.string "tags", limit: 100
    t.string "slug"
    t.json "grid_columns"
    t.integer "stagnant_days", default: 7, null: false
    t.json "deal_investor_status"
    t.boolean "enable_notifications", default: true, null: false
    t.json "decline_reasons"
    t.boolean "ask_for_kyc", default: false, null: false
    t.bigint "individual_kyc_form_type_id"
    t.bigint "non_individual_kyc_form_type_id"
    t.index ["clone_from_id"], name: "index_deals_on_clone_from_id"
    t.index ["data_room_folder_id"], name: "index_deals_on_data_room_folder_id"
    t.index ["deleted_at"], name: "index_deals_on_deleted_at"
    t.index ["document_folder_id"], name: "index_deals_on_document_folder_id"
    t.index ["entity_id"], name: "index_deals_on_entity_id"
    t.index ["form_type_id"], name: "index_deals_on_form_type_id"
    t.index ["individual_kyc_form_type_id"], name: "index_deals_on_individual_kyc_form_type_id"
    t.index ["non_individual_kyc_form_type_id"], name: "index_deals_on_non_individual_kyc_form_type_id"
    t.index ["slug"], name: "index_deals_on_slug", unique: true
  end

  create_table "derivative_contracts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 100, null: false
    t.string "contract_type", limit: 20, null: false
    t.boolean "listed", default: false, null: false
    t.string "exchange", limit: 10
    t.string "feed_symbol", limit: 60
    t.string "counterparty_name", limit: 100
    t.bigint "agreement_document_id"
    t.string "underlying_type", limit: 15, null: false
    t.bigint "underlying_instrument_id"
    t.string "underlying_name", limit: 30
    t.string "side", limit: 5, null: false
    t.string "option_type", limit: 4
    t.decimal "strike", precision: 20, scale: 8
    t.decimal "forward_rate", precision: 20, scale: 8
    t.decimal "lots", precision: 24, scale: 8
    t.decimal "open_lots", precision: 24, scale: 8
    t.decimal "lot_size", precision: 24, scale: 8
    t.decimal "notional_cents", precision: 20, scale: 2
    t.decimal "premium_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "currency", limit: 5, null: false
    t.date "trade_date", null: false
    t.date "expiry_date", null: false
    t.string "settlement", limit: 10, default: "cash", null: false
    t.string "status", limit: 10, default: "open", null: false
    t.string "hedge_of_type", limit: 40
    t.bigint "hedge_of_id"
    t.string "hedge_unit_type", limit: 40
    t.datetime "expiry_reminded_at"
    t.json "json_fields"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agreement_document_id"], name: "index_derivative_contracts_on_agreement_document_id"
    t.index ["deleted_at"], name: "index_derivative_contracts_on_deleted_at"
    t.index ["entity_id"], name: "index_derivative_contracts_on_entity_id"
    t.index ["expiry_date", "status"], name: "index_derivative_contracts_on_expiry_date_and_status"
    t.index ["fund_id", "status"], name: "index_derivative_contracts_on_fund_id_and_status"
    t.index ["fund_id"], name: "index_derivative_contracts_on_fund_id"
    t.index ["hedge_of_type", "hedge_of_id"], name: "index_derivative_contracts_on_hedge_of_type_and_hedge_of_id"
    t.index ["underlying_instrument_id"], name: "index_derivative_contracts_on_underlying_instrument_id"
  end

  create_table "derivative_events", force: :cascade do |t|
    t.bigint "derivative_contract_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "event_type", limit: 15, null: false
    t.date "event_date", null: false
    t.decimal "lots", precision: 24, scale: 8
    t.decimal "amount_cents", precision: 20, scale: 2
    t.decimal "value_cents", precision: 20, scale: 2
    t.decimal "delta", precision: 10, scale: 6
    t.string "source", limit: 10, default: "manual", null: false
    t.string "provider", limit: 40
    t.string "idempotency_key", limit: 64, null: false
    t.bigint "portfolio_investment_id"
    t.bigint "import_upload_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["derivative_contract_id", "event_date"], name: "idx_on_derivative_contract_id_event_date_99971fe2a2"
    t.index ["derivative_contract_id"], name: "index_derivative_events_on_derivative_contract_id"
    t.index ["entity_id"], name: "index_derivative_events_on_entity_id"
    t.index ["fund_id"], name: "index_derivative_events_on_fund_id"
    t.index ["idempotency_key"], name: "index_derivative_events_on_idempotency_key", unique: true
    t.index ["import_upload_id"], name: "index_derivative_events_on_import_upload_id"
    t.index ["portfolio_investment_id"], name: "index_derivative_events_on_portfolio_investment_id"
  end

  create_table "devise_api_tokens", force: :cascade do |t|
    t.string "resource_owner_type", null: false
    t.bigint "resource_owner_id", null: false
    t.string "access_token", null: false
    t.string "refresh_token"
    t.integer "expires_in", null: false
    t.datetime "revoked_at"
    t.string "previous_refresh_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["access_token"], name: "index_devise_api_tokens_on_access_token"
    t.index ["previous_refresh_token"], name: "index_devise_api_tokens_on_previous_refresh_token"
    t.index ["refresh_token"], name: "index_devise_api_tokens_on_refresh_token"
    t.index ["resource_owner_type", "resource_owner_id"], name: "index_devise_api_tokens_on_resource_owner"
  end

  create_table "distribution_action_proposals", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_distribution_id"
    t.string "action_key", limit: 30, null: false
    t.string "status", limit: 12, default: "proposed", null: false
    t.bigint "jarvis_session_id"
    t.integer "turn_seq"
    t.json "params"
    t.string "fingerprint", limit: 64, null: false
    t.string "digest", limit: 64, null: false
    t.binary "nonce", limit: 32, null: false
    t.string "challenge", limit: 64, null: false
    t.datetime "challenge_expires_at", null: false
    t.string "confirmation_method", limit: 12
    t.bigint "webauthn_credential_id"
    t.json "result"
    t.string "ip", limit: 45
    t.string "user_agent"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_distribution_id"], name: "index_distribution_action_proposals_on_distribution"
    t.index ["entity_id", "confirmed_at"], name: "index_distribution_action_proposals_on_entity_and_confirmed"
    t.index ["entity_id"], name: "index_distribution_action_proposals_on_entity_id"
    t.index ["user_id", "status"], name: "index_distribution_action_proposals_on_user_id_and_status"
    t.index ["user_id"], name: "index_distribution_action_proposals_on_user_id"
    t.index ["webauthn_credential_id"], name: "index_distribution_action_proposals_on_webauthn_credential_id"
  end

  create_table "distribution_fees", force: :cascade do |t|
    t.string "name", limit: 65
    t.date "start_date"
    t.date "end_date"
    t.string "notes"
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_distribution_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "formula", default: false
    t.string "fee_type", limit: 20
    t.boolean "cumulative", default: false, null: false
    t.string "entry_type"
    t.string "parent_type"
    t.string "parent_ids"
    t.string "audit_name", limit: 65
    t.index ["capital_distribution_id"], name: "index_distribution_fees_on_capital_distribution_id"
    t.index ["entity_id"], name: "index_distribution_fees_on_entity_id"
    t.index ["fund_id"], name: "index_distribution_fees_on_fund_id"
  end

  create_table "doc_check_results", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "doc_check_run_id", null: false
    t.bigint "doc_check_id"
    t.string "document_name", limit: 100, null: false
    t.string "look_for", limit: 100, null: false
    t.string "action", limit: 12, null: false
    t.string "field_name", limit: 100
    t.bigint "document_id"
    t.string "document_file_id"
    t.string "outcome", limit: 20, null: false, comment: "ok, or the reason it needs attention"
    t.string "note"
    t.text "doc_value"
    t.text "record_value"
    t.text "explanation"
    t.string "resolution", limit: 20, comment: "marked_ok | used_document_value"
    t.bigint "resolved_by_id"
    t.datetime "resolved_at"
    t.string "resolve_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["doc_check_id"], name: "index_doc_check_results_on_doc_check_id"
    t.index ["doc_check_run_id"], name: "index_doc_check_results_on_doc_check_run_id"
    t.index ["entity_id", "outcome"], name: "index_doc_check_results_on_entity_id_and_outcome"
    t.index ["resolved_by_id"], name: "index_doc_check_results_on_resolved_by_id"
  end

  create_table "doc_check_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "record_type", limit: 40, null: false
    t.bigint "record_id", null: false
    t.bigint "user_id"
    t.string "trigger", limit: 10, default: "manual", null: false, comment: "manual | bulk | again | trial"
    t.boolean "trial", default: false, null: false
    t.boolean "current", default: false, null: false
    t.string "status", limit: 15, default: "queued", null: false, comment: "queued | running | done | could_not_run"
    t.integer "documents_total", default: 0, null: false
    t.integer "documents_done", default: 0, null: false
    t.string "current_document", limit: 100
    t.datetime "started_at"
    t.datetime "finished_at"
    t.string "error_message"
    t.json "counts"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "current", "finished_at"], name: "index_doc_check_runs_on_entity_current"
    t.index ["record_type", "record_id", "current"], name: "index_doc_check_runs_on_record_current"
    t.index ["record_type", "record_id", "status"], name: "index_doc_check_runs_on_record_status"
    t.index ["user_id"], name: "index_doc_check_runs_on_user_id"
  end

  create_table "doc_checks", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "record_type", limit: 40, default: "InvestorKyc", null: false
    t.string "document_name", limit: 100, null: false
    t.string "action", limit: 12, default: "fill_in", null: false, comment: "fill_in | compare | question"
    t.string "field_name", limit: 100
    t.string "look_for", limit: 100, null: false, comment: "What the AI looks for, or the question"
    t.string "tip", comment: "Optional guidance for the AI"
    t.boolean "replace_existing", default: false, null: false, comment: "Fill in: overwrite a value already on the record"
    t.string "expected_answer", limit: 3, default: "yes", null: false
    t.integer "position", default: 0, null: false
    t.bigint "legacy_doc_question_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "import_upload_id", comment: "The ImportUpload that created this check, if any"
    t.index ["entity_id", "record_type", "document_name", "field_name"], name: "index_doc_checks_on_card_field", unique: true
    t.index ["entity_id", "record_type", "document_name", "look_for"], name: "index_doc_checks_on_card_look_for", unique: true
    t.index ["import_upload_id"], name: "index_doc_checks_on_import_upload_id"
    t.index ["legacy_doc_question_id"], name: "index_doc_checks_on_legacy_doc_question_id", unique: true
  end

  create_table "doc_shares", force: :cascade do |t|
    t.string "email", null: false
    t.boolean "email_sent", default: false
    t.datetime "viewed_at"
    t.integer "view_count", default: 0
    t.bigint "document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_doc_shares_on_document_id"
  end

  create_table "document_comments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.bigint "user_id", null: false
    t.string "annotation_id", limit: 64, null: false
    t.string "in_reply_to", limit: 64
    t.integer "page_number", null: false
    t.text "xfdf", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id", "annotation_id"], name: "index_document_comments_on_document_id_and_annotation_id", unique: true
    t.index ["document_id", "in_reply_to"], name: "index_document_comments_on_document_id_and_in_reply_to"
    t.index ["entity_id"], name: "index_document_comments_on_entity_id"
    t.index ["user_id"], name: "index_document_comments_on_user_id"
  end

  create_table "document_facts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_reading_id", null: false
    t.string "fact_key", limit: 80, null: false
    t.string "value_type", limit: 10, null: false
    t.json "value"
    t.text "quote"
    t.integer "page"
    t.string "source", limit: 10, default: "ai", null: false
    t.string "status", limit: 10, default: "ai_read", null: false
    t.bigint "confirmed_by_id"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["confirmed_by_id"], name: "index_document_facts_on_confirmed_by_id"
    t.index ["deleted_at"], name: "index_document_facts_on_deleted_at"
    t.index ["document_reading_id", "fact_key"], name: "idx_doc_facts_unique", unique: true
    t.index ["entity_id"], name: "index_document_facts_on_entity_id"
  end

  create_table "document_page_reads", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.string "reader_key", limit: 24, null: false
    t.bigint "user_id"
    t.bigint "doc_share_id"
    t.integer "page_number", null: false
    t.integer "seconds", default: 0, null: false
    t.integer "page_count", null: false
    t.datetime "last_read_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["doc_share_id"], name: "index_document_page_reads_on_doc_share_id"
    t.index ["document_id", "last_read_at"], name: "index_document_page_reads_on_document_id_and_last_read_at"
    t.index ["document_id", "reader_key", "page_number"], name: "index_document_page_reads_on_doc_reader_page", unique: true
    t.index ["entity_id"], name: "index_document_page_reads_on_entity_id"
    t.index ["user_id"], name: "index_document_page_reads_on_user_id"
  end

  create_table "document_readings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.string "input_key", limit: 80, null: false
    t.string "file_checksum", limit: 64, null: false
    t.string "facts_signature", limit: 64, null: false
    t.string "status", limit: 10, default: "queued", null: false
    t.string "llm_model", limit: 80
    t.bigint "byte_size"
    t.datetime "sent_at"
    t.string "failure_reason", limit: 120
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id", "input_key", "file_checksum", "facts_signature"], name: "idx_doc_readings_unique", unique: true
    t.index ["entity_id", "sent_at"], name: "idx_doc_readings_cap"
    t.index ["entity_id"], name: "index_document_readings_on_entity_id"
  end

  create_table "document_signoffs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.date "signed_on", null: false
    t.bigint "marked_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_document_signoffs_on_deleted_at"
    t.index ["document_id"], name: "index_document_signoffs_on_document_id", unique: true
    t.index ["entity_id"], name: "index_document_signoffs_on_entity_id"
  end

  create_table "documents", force: :cascade do |t|
    t.string "name"
    t.string "visible_to", default: "--- []\n"
    t.string "text", default: "--- []\n"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.datetime "deleted_at"
    t.bigint "folder_id", null: false
    t.integer "impressions_count", default: 0
    t.bigint "form_type_id"
    t.boolean "download"
    t.boolean "printing"
    t.text "file_data"
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "owner_tag", limit: 40
    t.boolean "orignal"
    t.bigint "user_id", null: false
    t.boolean "signature_enabled", default: false, null: false
    t.bigint "from_template_id"
    t.boolean "locked", default: false, null: false
    t.boolean "public_visibility", default: false
    t.string "tag_list", limit: 120
    t.boolean "template", default: false, null: false
    t.boolean "send_email", null: false
    t.boolean "sent_for_esign", default: false, null: false
    t.string "provider_doc_id"
    t.string "esign_status", default: "", null: false
    t.string "display_on_page", limit: 6
    t.bigint "approved_by_id"
    t.boolean "approved", default: false, null: false
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.datetime "sent_for_esign_date"
    t.datetime "last_status_updated_at"
    t.boolean "force_esign_order", default: false
    t.boolean "embed", default: false
    t.string "template_docs_to_append", limit: 2000
    t.date "as_of"
    t.string "pdf_conversion_engine", default: "libreoffice", null: false
    t.integer "esign_expiration_days"
    t.integer "esign_reminder_period"
    t.datetime "esign_expires_at"
    t.boolean "esign_email_reminders", default: true, null: false
    t.boolean "require_kyc_verified", default: true, null: false
    t.integer "position"
    t.string "template_commitment_docs_to_append", limit: 2000
    t.index ["approved_by_id"], name: "index_documents_on_approved_by_id"
    t.index ["deleted_at"], name: "index_documents_on_deleted_at"
    t.index ["entity_id", "created_at"], name: "index_documents_on_entity_id_and_created_at"
    t.index ["entity_id"], name: "index_documents_on_entity_id"
    t.index ["folder_id"], name: "index_documents_on_folder_id"
    t.index ["form_type_id"], name: "index_documents_on_form_type_id"
    t.index ["from_template_id"], name: "index_documents_on_from_template_id"
    t.index ["owner_tag", "created_at"], name: "index_documents_on_owner_tag_and_created_at"
    t.index ["owner_type", "owner_id"], name: "index_documents_on_owner"
    t.index ["provider_doc_id"], name: "index_documents_on_provider_doc_id"
    t.index ["user_id"], name: "index_documents_on_user_id"
  end

  create_table "e_signatures", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id"
    t.string "label", limit: 50
    t.string "signature_type", limit: 10
    t.integer "position"
    t.text "notes"
    t.string "status", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "api_updates"
    t.string "email", limit: 60
    t.bigint "document_id"
    t.datetime "signing_notified_at"
    t.string "provider_signer_id", limit: 40
    t.index ["document_id"], name: "index_e_signatures_on_document_id"
    t.index ["entity_id"], name: "index_e_signatures_on_entity_id"
    t.index ["user_id"], name: "index_e_signatures_on_user_id"
  end

  create_table "email_bounce_events", force: :cascade do |t|
    t.bigint "noticed_notification_id"
    t.string "tracking_id"
    t.bigint "entity_id"
    t.string "event_type", null: false
    t.string "bounce_type"
    t.string "bounce_subtype"
    t.string "complaint_feedback_type"
    t.text "diagnostic_code"
    t.string "recipient_email", null: false
    t.json "raw_sns_message"
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_email_bounce_events_on_entity_id"
    t.index ["event_type"], name: "index_email_bounce_events_on_event_type"
    t.index ["noticed_notification_id"], name: "index_email_bounce_events_on_noticed_notification_id"
    t.index ["recipient_email"], name: "index_email_bounce_events_on_recipient_email"
    t.index ["tracking_id"], name: "index_email_bounce_events_on_tracking_id"
  end

  create_table "entities", force: :cascade do |t|
    t.string "name"
    t.string "url"
    t.string "category"
    t.date "founded"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "logo_url"
    t.boolean "active", default: true
    t.string "entity_type", limit: 25
    t.integer "created_by"
    t.string "investor_categories"
    t.string "instrument_types"
    t.string "s3_bucket"
    t.datetime "deleted_at"
    t.integer "investors_count", default: 0, null: false
    t.integer "investments_count", default: 0, null: false
    t.integer "deals_count", default: 0, null: false
    t.integer "deal_investors_count", default: 0, null: false
    t.integer "documents_count", default: 0, null: false
    t.decimal "total_investments", precision: 20, default: "0"
    t.boolean "is_holdings_entity", default: false
    t.integer "parent_entity_id"
    t.string "currency", limit: 10
    t.integer "tasks_count"
    t.integer "pending_accesses_count"
    t.integer "active_deal_id"
    t.integer "equity", default: 0
    t.integer "preferred", default: 0
    t.integer "options", default: 0
    t.boolean "percentage_in_progress", default: false
    t.integer "units", default: 0
    t.string "sub_domain"
    t.text "logo_data"
    t.boolean "activity_docs_required_for_completion", default: false
    t.boolean "activity_details_required_for_na", default: false
    t.string "pan", limit: 40
    t.bigint "permissions"
    t.string "primary_email"
    t.integer "customization_flags", default: 0
    t.bigint "root_folder_id"
    t.integer "primary_region_id"
    t.string "tracking_currency", limit: 4
    t.integer "support_agents", default: 0, null: false
    t.string "domain"
    t.boolean "white_label", default: false
    t.string "custom_css", limit: 20
    t.bigint "enabled_integrations", default: 0, null: false
    t.index ["deleted_at"], name: "index_entities_on_deleted_at"
    t.index ["domain"], name: "index_entities_on_domain"
    t.index ["name"], name: "index_entities_on_name"
    t.index ["pan"], name: "index_entities_on_pan"
    t.index ["parent_entity_id"], name: "index_entities_on_parent_entity_id"
    t.index ["root_folder_id"], name: "index_entities_on_root_folder_id"
    t.index ["sub_domain"], name: "index_entities_on_sub_domain", unique: true
  end

  create_table "entity_settings", force: :cascade do |t|
    t.boolean "pan_verification"
    t.boolean "bank_verification"
    t.boolean "trial"
    t.date "trial_end_date"
    t.string "valuation_math"
    t.integer "snapshot_frequency_months"
    t.date "last_snapshot_on"
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "sandbox"
    t.string "sandbox_emails"
    t.string "from_email", limit: 100
    t.string "entity_bcc"
    t.string "reply_to"
    t.string "cc"
    t.string "individual_kyc_doc_list"
    t.string "non_individual_kyc_doc_list"
    t.boolean "aml_enabled", default: false
    t.string "fi_code"
    t.string "sandbox_numbers"
    t.string "kpi_doc_list"
    t.text "kyc_docs_note"
    t.string "stamp_paper_tags"
    t.string "call_basis"
    t.integer "custom_flags", default: 0
    t.integer "email_delay_seconds", default: 0
    t.boolean "ckyc_kra_enabled"
    t.string "kpi_reminder_frequency", limit: 10
    t.integer "kpi_reminder_before"
    t.text "custom_dashboards"
    t.text "whatsapp_token"
    t.string "whatsapp_endpoint"
    t.json "whatsapp_templates"
    t.datetime "deleted_at"
    t.string "digio_client_id"
    t.text "digio_client_secret"
    t.datetime "digio_cutover_date"
    t.string "append_to_commitment_agreement"
    t.string "regulatory_env", limit: 20, default: "SEBI"
    t.json "kanban_steps"
    t.string "esign_provider", limit: 15, default: "Digio"
    t.boolean "test_account", default: false
    t.string "formula_tag_list"
    t.string "investor_presentations_email", limit: 50
    t.string "domain"
    t.string "mailbox", limit: 30
    t.integer "notification_retention_months", default: 2
    t.string "value_bridge_cols"
    t.string "portflio_expense_account_entry_filter"
    t.string "kyc_bank_account_types"
    t.integer "month_offset_for_fy"
    t.text "openai_api_key"
    t.text "gemini_api_key"
    t.string "default_llm_model"
    t.text "anthropic_api_key"
    t.text "openrouter_api_key"
    t.boolean "db_dumps_enable", default: false
    t.integer "db_dumps_retention_period", default: 7
    t.boolean "db_dumps_email_enabled", default: false
    t.string "db_dumps_frequency", default: "daily"
    t.integer "db_dumps_interval", default: 1
    t.string "db_dumps_custom_days"
    t.json "document_colors"
    t.boolean "use_ai_kpi_reader", default: false, null: false
    t.boolean "ai_kpi_reader_shadow", default: false, null: false
    t.boolean "mcp_enabled", default: false, null: false
    t.string "mcp_allowed_roles", default: "[\"employee\"]"
    t.string "mcp_allowed_clients", default: "[]"
    t.boolean "kyc_doc_first_wizard", default: false, null: false
    t.boolean "weekly_task_digest_enabled", default: false, null: false
    t.json "evergreen_labels"
    t.boolean "approval_maker_checker", default: false, null: false
    t.json "integration_enable_requests"
    t.string "kra_service_provider", limit: 10
    t.integer "jarvis_sessions_per_day"
    t.integer "jarvis_lookups_per_session"
    t.integer "jarvis_lookups_per_minute"
    t.integer "jarvis_retention_days"
    t.integer "outbox_drafts_per_day"
    t.integer "outbox_sends_per_day"
    t.string "jarvis_front_door", limit: 20, default: "support_assistant", null: false
    t.boolean "jarvis_voice_enabled", default: true, null: false
    t.integer "jarvis_deep_runs_per_day"
    t.integer "jarvis_deep_lookups_per_run"
    t.integer "support_questions_per_day"
    t.string "jarvis_slow_brain_model", limit: 80
    t.boolean "jarvis_stage_allowed", default: false, null: false
    t.boolean "jarvis_changes_allowed", default: false, null: false
    t.integer "kpi_days_to_report"
    t.index ["deleted_at"], name: "index_entity_settings_on_deleted_at"
    t.index ["entity_id"], name: "index_entity_settings_on_entity_id"
  end

  create_table "esign_logs", force: :cascade do |t|
    t.bigint "document_id"
    t.bigint "entity_id", null: false
    t.json "request_data"
    t.json "response_data"
    t.json "webhook_data"
    t.json "manual_update_data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "sdk_events"
    t.index ["document_id"], name: "index_esign_logs_on_document_id"
    t.index ["entity_id"], name: "index_esign_logs_on_entity_id"
  end

  create_table "event_attendees", force: :cascade do |t|
    t.bigint "event_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "user_id"], name: "index_event_attendees_on_event_id_and_user_id", unique: true
    t.index ["event_id"], name: "index_event_attendees_on_event_id"
    t.index ["user_id"], name: "index_event_attendees_on_user_id"
  end

  create_table "events", force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.datetime "start_time", null: false
    t.datetime "end_time", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.boolean "all_day", default: false, null: false
    t.integer "reminder_minutes"
    t.datetime "reminder_sent_at"
    t.string "source", limit: 30
    t.index ["entity_id", "start_time"], name: "index_events_on_entity_id_and_start_time"
    t.index ["entity_id"], name: "index_events_on_entity_id"
    t.index ["owner_type", "owner_id", "start_time"], name: "index_events_on_owner_and_start_time"
    t.index ["owner_type", "owner_id"], name: "index_events_on_owner"
    t.index ["user_id"], name: "index_events_on_user_id"
  end

  create_table "evergreen_class_terms", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "evergreen_fund_setting_id", null: false
    t.string "unit_type", limit: 40, null: false
    t.decimal "initial_price_cents", precision: 24, scale: 4
    t.string "perf_fee_model", limit: 15, default: "none", null: false
    t.decimal "perf_fee_pct", precision: 7, scale: 4, default: "0.0", null: false
    t.decimal "hurdle_pct", precision: 7, scale: 4, default: "0.0", null: false
    t.string "hurdle_type", limit: 5, default: "hard", null: false
    t.string "crystallisation", limit: 15, default: "annual", null: false
    t.integer "notice_days"
    t.integer "lock_up_months"
    t.string "lock_up_type", limit: 5
    t.json "early_redemption_fee"
    t.decimal "min_initial_subscription_cents", precision: 20, scale: 2
    t.decimal "min_additional_subscription_cents", precision: 20, scale: 2
    t.decimal "min_holding_cents", precision: 20, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "class_expense_entry_name", limit: 125
    t.string "class_expense_paid_entry_name", limit: 125
    t.index ["entity_id"], name: "index_evergreen_class_terms_on_entity_id"
    t.index ["evergreen_fund_setting_id"], name: "index_evergreen_class_terms_on_evergreen_fund_setting_id"
    t.index ["fund_id", "unit_type"], name: "index_evergreen_class_terms_on_fund_id_and_unit_type", unique: true
  end

  create_table "evergreen_fund_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "subscription_calendar", limit: 15, default: "monthly", null: false
    t.json "subscription_dates"
    t.string "redemption_calendar", limit: 15, default: "quarterly", null: false
    t.json "redemption_dates"
    t.string "dealing_day", limit: 10, default: "first", null: false
    t.integer "dealing_day_n"
    t.string "payment_timing", limit: 10, default: "before", null: false
    t.integer "pay_after_days", default: 7, null: false
    t.integer "subscription_cutoff_days", default: 5, null: false
    t.string "unready_handling", limit: 10, default: "roll", null: false
    t.string "order_journeys", limit: 15, default: "off", null: false
    t.bigint "subscription_journey_template_id"
    t.bigint "redemption_journey_template_id"
    t.json "redemption_forms"
    t.integer "redemption_settlement_days", default: 10, null: false
    t.integer "notice_days", default: 30, null: false
    t.integer "lock_up_months", default: 0, null: false
    t.string "lock_up_type", limit: 5, default: "hard", null: false
    t.json "early_redemption_fee"
    t.decimal "min_initial_subscription_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "min_additional_subscription_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "min_holding_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "gate_pct", precision: 7, scale: 4, default: "0.0", null: false
    t.string "gate_level", limit: 5, default: "fund", null: false
    t.string "gate_period", limit: 15, default: "dealing_date", null: false
    t.string "gate_method", limit: 10, default: "pro_rata", null: false
    t.decimal "investor_gate_pct", precision: 7, scale: 4, default: "0.0", null: false
    t.string "cash_entry_name", limit: 125, default: "Cash In Hand", null: false
    t.string "other_assets_entry_name", limit: 125, default: "Net Current Assets", null: false
    t.string "other_liabilities_entry_name", limit: 125, default: "Other Liabilities", null: false
    t.string "mgmt_fee_paid_entry_name", limit: 125, default: "Management Fee Paid", null: false
    t.string "perf_fee_paid_entry_name", limit: 125, default: "Performance Fee Paid", null: false
    t.string "fund_close_name", default: "Evergreen", null: false
    t.text "payment_instructions"
    t.bigint "contract_note_template_id"
    t.bigint "redemption_advice_template_id"
    t.string "preset", limit: 40
    t.bigint "enabled_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "notifications"
    t.string "unit_term", limit: 10
    t.index ["contract_note_template_id"], name: "index_evergreen_fund_settings_on_contract_note_template_id"
    t.index ["enabled_by_id"], name: "index_evergreen_fund_settings_on_enabled_by_id"
    t.index ["entity_id"], name: "index_evergreen_fund_settings_on_entity_id"
    t.index ["fund_id"], name: "index_evergreen_fund_settings_on_fund_id", unique: true
    t.index ["redemption_advice_template_id"], name: "index_evergreen_fund_settings_on_redemption_advice_template_id"
    t.index ["redemption_journey_template_id"], name: "idx_on_redemption_journey_template_id_3abff09045"
    t.index ["subscription_journey_template_id"], name: "idx_on_subscription_journey_template_id_ff4215bce4"
  end

  create_table "evergreen_notification_logs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "key", limit: 50, null: false
    t.string "record_type", limit: 50, null: false
    t.bigint "record_id", null: false
    t.date "sent_on", null: false
    t.datetime "created_at", null: false
    t.index ["entity_id"], name: "index_evergreen_notification_logs_on_entity_id"
    t.index ["fund_id"], name: "index_evergreen_notification_logs_on_fund_id"
    t.index ["key", "record_type", "record_id", "sent_on"], name: "idx_evergreen_notification_logs_once", unique: true
  end

  create_table "exception_tracks", force: :cascade do |t|
    t.string "title"
    t.text "body"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "exchange_rates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "from", limit: 5
    t.string "to", limit: 5
    t.decimal "rate", precision: 20, scale: 8, default: "0.0"
    t.decimal "decimal", precision: 20, scale: 8, default: "0.0"
    t.boolean "latest", default: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "as_of"
    t.text "notes"
    t.bigint "document_folder_id"
    t.bigint "import_upload_id"
    t.string "source", limit: 10, default: "manual", null: false
    t.string "provider", limit: 40
    t.string "rate_type", limit: 10, default: "reference", null: false
    t.string "owner_type", limit: 20
    t.bigint "owner_id"
    t.bigint "leg1_id"
    t.bigint "leg2_id"
    t.index ["document_folder_id"], name: "index_exchange_rates_on_document_folder_id"
    t.index ["entity_id", "from", "to", "as_of"], name: "idx_exchange_rates_entity_from_to_as_of", order: { as_of: :desc }
    t.index ["entity_id", "owner_type", "owner_id", "from", "to", "as_of", "source"], name: "idx_exchange_rates_source"
    t.index ["entity_id"], name: "index_exchange_rates_on_entity_id"
    t.index ["import_upload_id"], name: "index_exchange_rates_on_import_upload_id"
    t.index ["leg1_id"], name: "index_exchange_rates_on_leg1_id"
    t.index ["leg2_id"], name: "index_exchange_rates_on_leg2_id"
    t.index ["owner_type", "owner_id", "from", "to", "as_of"], name: "idx_exchange_rates_owner"
  end

  create_table "excused_investors", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id", null: false
    t.bigint "portfolio_company_id"
    t.bigint "aggregate_portfolio_investment_id"
    t.bigint "portfolio_investment_id"
    t.string "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["aggregate_portfolio_investment_id"], name: "index_excused_investors_on_aggregate_portfolio_investment_id"
    t.index ["capital_commitment_id"], name: "index_excused_investors_on_capital_commitment_id"
    t.index ["entity_id"], name: "index_excused_investors_on_entity_id"
    t.index ["fund_id"], name: "index_excused_investors_on_fund_id"
    t.index ["portfolio_company_id"], name: "index_excused_investors_on_portfolio_company_id"
    t.index ["portfolio_investment_id"], name: "index_excused_investors_on_portfolio_investment_id"
  end

  create_table "expression_of_interests", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "eoi_entity_id", null: false
    t.bigint "investment_opportunity_id", null: false
    t.decimal "amount_cents", precision: 15, scale: 2, default: "0.0"
    t.boolean "approved", default: false
    t.boolean "verified", default: false
    t.decimal "allocation_percentage", precision: 5, scale: 2, default: "0.0"
    t.decimal "allocation_amount_cents", precision: 15, scale: 2, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "comment"
    t.bigint "investor_id", null: false
    t.boolean "esign_required", default: false
    t.boolean "esign_completed", default: false
    t.bigint "investor_signatory_id"
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.bigint "investor_kyc_id"
    t.string "investor_name", limit: 100
    t.string "investor_email"
    t.boolean "show_data_room", default: false, null: false
    t.bigint "form_type_id"
    t.boolean "allocation_manual", default: false, null: false
    t.index ["document_folder_id"], name: "index_expression_of_interests_on_document_folder_id"
    t.index ["entity_id"], name: "index_expression_of_interests_on_entity_id"
    t.index ["eoi_entity_id"], name: "index_expression_of_interests_on_eoi_entity_id"
    t.index ["form_type_id"], name: "index_expression_of_interests_on_form_type_id"
    t.index ["investment_opportunity_id"], name: "index_expression_of_interests_on_investment_opportunity_id"
    t.index ["investor_id"], name: "index_expression_of_interests_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_expression_of_interests_on_investor_kyc_id"
    t.index ["investor_signatory_id"], name: "index_expression_of_interests_on_investor_signatory_id"
    t.index ["user_id"], name: "index_expression_of_interests_on_user_id"
  end

  create_table "faq_entries", force: :cascade do |t|
    t.string "guide_key", limit: 150, null: false
    t.string "faq_group", limit: 20, null: false
    t.integer "position"
    t.string "question", limit: 300, null: false
    t.text "answer", null: false
    t.string "keywords", limit: 500
    t.string "audience", limit: 20, default: "signed_in", null: false
    t.string "status", limit: 20, default: "draft", null: false
    t.datetime "published_at"
    t.datetime "last_verified_at"
    t.boolean "needs_verification", default: false, null: false
    t.json "verification_errors"
    t.bigint "source_message_id"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["guide_key", "faq_group", "position"], name: "index_faq_entries_on_guide_key_and_faq_group_and_position"
    t.index ["guide_key", "question"], name: "index_faq_entries_on_guide_key_and_question", unique: true
    t.index ["needs_verification"], name: "index_faq_entries_on_needs_verification"
    t.index ["status"], name: "index_faq_entries_on_status"
  end

  create_table "faq_threads", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "openai_thread_id"
    t.string "title", default: "New Support Chat"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "messages"
    t.index ["user_id"], name: "index_faq_threads_on_user_id"
  end

  create_table "favorites", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.text "url", null: false
    t.bigint "entity_id", null: false
    t.string "level", limit: 10, default: "user", null: false
    t.bigint "report_id"
    t.string "target_digest", limit: 64, null: false
    t.index ["entity_id", "level"], name: "index_favorites_on_entity_id_and_level"
    t.index ["entity_id"], name: "index_favorites_on_entity_id"
    t.index ["report_id"], name: "index_favorites_on_report_id"
    t.index ["user_id", "entity_id", "level", "target_digest"], name: "index_favorites_on_owner_level_target", unique: true
    t.index ["user_id"], name: "index_favorites_on_user_id"
  end

  create_table "fees", force: :cascade do |t|
    t.string "advisor_name", limit: 30
    t.decimal "amount_cents", precision: 10, scale: 2, default: "0.0"
    t.string "amount_label", limit: 10
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "bank_account_number", limit: 40
    t.string "ifsc_code", limit: 20
    t.index ["entity_id"], name: "index_fees_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_fees_on_owner"
  end

  create_table "financial_statement_accounts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 100, null: false
    t.string "account_type", limit: 12, null: false
    t.string "behaviour", limit: 10, null: false
    t.boolean "flip_sign", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_accounts_on_entity_id"
    t.index ["fund_id", "name"], name: "index_financial_statement_accounts_on_fund_id_and_name", unique: true
    t.index ["fund_id"], name: "index_financial_statement_accounts_on_fund_id"
  end

  create_table "financial_statement_definitions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 100, null: false
    t.string "kind", limit: 20, default: "schedule", null: false
    t.string "column_style", limit: 12, default: "for_period", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_definitions_on_entity_id"
    t.index ["fund_id", "name"], name: "index_financial_statement_definitions_on_fund_id_and_name", unique: true
    t.index ["fund_id"], name: "index_financial_statement_definitions_on_fund_id"
  end

  create_table "financial_statement_layout_rows", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "financial_statement_definition_id", null: false
    t.integer "position", default: 0, null: false
    t.string "row_type", limit: 10, null: false
    t.string "label", limit: 150
    t.bigint "financial_statement_account_id"
    t.json "subtotal_of"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_layout_rows_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_on_financial_statement_account_id_fs_layout_rows"
    t.index ["financial_statement_definition_id", "position"], name: "idx_fs_layout_rows_on_definition_position"
    t.index ["fund_id"], name: "index_financial_statement_layout_rows_on_fund_id"
  end

  create_table "financial_statement_mapping_rules", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "entry_type", limit: 60, null: false
    t.string "name", limit: 125, default: "", null: false
    t.bigint "financial_statement_account_id"
    t.boolean "excluded", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_mapping_rules_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_on_financial_statement_account_id_fs_mapping_rules"
    t.index ["fund_id", "entry_type", "name"], name: "idx_fs_mapping_rules_on_fund_type_name", unique: true
    t.index ["fund_id"], name: "index_financial_statement_mapping_rules_on_fund_id"
  end

  create_table "financial_statement_mapping_suggestions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "user_id", null: false
    t.date "as_at_date", null: false
    t.date "period_start"
    t.text "file_data"
    t.string "status", limit: 12, default: "processing", null: false
    t.json "proposal"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_mapping_suggestions_on_entity_id"
    t.index ["fund_id"], name: "index_financial_statement_mapping_suggestions_on_fund_id"
    t.index ["user_id"], name: "index_financial_statement_mapping_suggestions_on_user_id"
  end

  create_table "financial_statement_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.integer "fiscal_year_start_month", default: 1, null: false
    t.string "nav_entry_type", limit: 60
    t.string "nav_entry_name", limit: 125
    t.string "capital_entry_type", limit: 60
    t.string "capital_entry_name", limit: 125
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_financial_statement_settings_on_entity_id"
    t.index ["fund_id"], name: "index_financial_statement_settings_on_fund_id", unique: true
  end

  create_table "financial_statements", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.string "status", limit: 10, default: "draft", null: false
    t.bigint "accounting_allocation_run_id"
    t.bigint "statements_allocation_run_id"
    t.json "checks"
    t.integer "unmapped_count", default: 0, null: false
    t.datetime "refreshed_at"
    t.json "frozen_data"
    t.datetime "locked_at"
    t.bigint "locked_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "lock_reason"
    t.json "drift_lines"
    t.datetime "drift_checked_at"
    t.index ["accounting_allocation_run_id"], name: "index_financial_statements_on_accounting_allocation_run_id"
    t.index ["entity_id"], name: "index_financial_statements_on_entity_id"
    t.index ["fund_id", "start_date", "end_date"], name: "idx_financial_statements_on_fund_period", unique: true
    t.index ["fund_id"], name: "index_financial_statements_on_fund_id"
    t.index ["locked_by_id"], name: "index_financial_statements_on_locked_by_id"
    t.index ["statements_allocation_run_id"], name: "index_financial_statements_on_statements_allocation_run_id"
  end

  create_table "folders", force: :cascade do |t|
    t.string "name"
    t.string "full_path"
    t.integer "level"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.integer "documents_count", default: 0, null: false
    t.integer "folder_type", default: 0
    t.string "owner_type"
    t.bigint "owner_id"
    t.datetime "deleted_at"
    t.string "ancestry"
    t.boolean "download", default: false
    t.boolean "printing", default: false
    t.boolean "orignal", default: false
    t.boolean "knowledge_base", default: false
    t.boolean "private", default: false
    t.string "nda_inheritance_mode", limit: 10, default: "inherit", null: false
    t.index ["ancestry"], name: "index_folders_on_ancestry"
    t.index ["deleted_at"], name: "index_folders_on_deleted_at"
    t.index ["entity_id"], name: "index_folders_on_entity_id"
    t.index ["full_path", "owner_id", "owner_type", "entity_id", "deleted_at"], name: "index_folders_on_full_path_and_owner_entity_with_deleted_at", unique: true
    t.index ["nda_inheritance_mode"], name: "idx_folders_nda_inheritance_mode"
    t.index ["owner_type", "owner_id"], name: "index_folders_on_owner"
  end

  create_table "form_custom_fields", force: :cascade do |t|
    t.string "name", limit: 100
    t.string "field_type", limit: 20
    t.boolean "required"
    t.bigint "form_type_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "meta_data"
    t.boolean "has_attachment", default: false
    t.integer "position"
    t.text "help_text"
    t.boolean "read_only", default: false
    t.string "show_user_ids", limit: 50
    t.integer "step", default: 100
    t.string "label"
    t.string "condition_on"
    t.string "condition_criteria", limit: 10, default: "eq"
    t.string "condition_params"
    t.string "condition_state", limit: 5, default: "show"
    t.boolean "internal", default: false
    t.string "js_events"
    t.string "reg_env", limit: 15
    t.integer "import_upload_id", comment: "ID of the import upload that created or updated this form custom field"
    t.json "validation_rules"
    t.boolean "filter_in_search", default: false, null: false
    t.text "info", comment: "Additional information shown as a tooltip beside the field's label (plain text; was ActionText)"
    t.boolean "hidden", default: false, null: false
    t.index ["form_type_id"], name: "index_form_custom_fields_on_form_type_id"
    t.index ["import_upload_id"], name: "index_form_custom_fields_on_import_upload_id"
    t.index ["name", "form_type_id"], name: "index_form_custom_fields_on_name_and_form_type_id", unique: true
  end

  create_table "form_types", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.string "tag", limit: 50, default: "Default", null: false
    t.json "step_labels"
    t.index ["entity_id"], name: "index_form_types_on_entity_id"
  end

  create_table "friendly_id_slugs", force: :cascade do |t|
    t.string "slug", null: false
    t.integer "sluggable_id", null: false
    t.string "sluggable_type", limit: 50
    t.string "scope"
    t.datetime "created_at"
    t.index ["slug", "sluggable_type", "scope"], name: "index_friendly_id_slugs_on_slug_and_sluggable_type_and_scope", unique: true, length: { slug: 70, scope: 70 }
    t.index ["slug", "sluggable_type"], name: "index_friendly_id_slugs_on_slug_and_sluggable_type", length: { slug: 140 }
    t.index ["sluggable_type", "sluggable_id"], name: "index_friendly_id_slugs_on_sluggable_type_and_sluggable_id"
  end

  create_table "fund_borrowing_repayments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_borrowing_id", null: false
    t.date "paid_on", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "interest_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "client_token", limit: 36, null: false
    t.bigint "user_id", null: false
    t.datetime "reversed_at"
    t.string "reversal_reason", limit: 500
    t.bigint "reversed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_borrowing_repayments_on_entity_id"
    t.index ["fund_borrowing_id", "client_token"], name: "idx_fund_borrowing_repayments_token", unique: true
    t.index ["reversed_by_id"], name: "index_fund_borrowing_repayments_on_reversed_by_id"
    t.index ["user_id"], name: "index_fund_borrowing_repayments_on_user_id"
  end

  create_table "fund_borrowings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "fund_facility_id", null: false
    t.date "drawn_on", null: false
    t.date "due_on"
    t.date "repaid_on"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "repaid_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "interest_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "client_token", limit: 36, null: false
    t.bigint "user_id", null: false
    t.datetime "reversed_at"
    t.string "reversal_reason", limit: 500
    t.bigint "reversed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_borrowings_on_entity_id"
    t.index ["fund_facility_id", "client_token"], name: "index_fund_borrowings_on_fund_facility_id_and_client_token", unique: true
    t.index ["fund_id", "repaid_on"], name: "index_fund_borrowings_on_fund_id_and_repaid_on"
    t.index ["reversed_by_id"], name: "index_fund_borrowings_on_reversed_by_id"
    t.index ["user_id"], name: "index_fund_borrowings_on_user_id"
  end

  create_table "fund_compliance_packs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "compliance_pack_id", null: false
    t.string "classification", limit: 40
    t.bigint "compliance_pack_version_id"
    t.string "status", limit: 10, default: "active", null: false
    t.date "attached_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["compliance_pack_id"], name: "index_fund_compliance_packs_on_compliance_pack_id"
    t.index ["compliance_pack_version_id"], name: "index_fund_compliance_packs_on_compliance_pack_version_id"
    t.index ["entity_id"], name: "index_fund_compliance_packs_on_entity_id"
    t.index ["fund_id", "compliance_pack_id"], name: "idx_fcp_fund_pack", unique: true
    t.index ["fund_id"], name: "index_fund_compliance_packs_on_fund_id"
  end

  create_table "fund_facilities", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "lender_name", limit: 100, null: false
    t.string "currency", limit: 5, null: false
    t.decimal "limit_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "rate_pct", precision: 9, scale: 6
    t.date "ends_on"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_facilities_on_entity_id"
    t.index ["fund_id"], name: "index_fund_facilities_on_fund_id"
    t.index ["user_id"], name: "index_fund_facilities_on_user_id"
  end

  create_table "fund_formula_operations", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "operation", limit: 30, null: false
    t.string "status", limit: 20, default: "previewing", null: false
    t.bigint "requested_by_id", null: false
    t.bigint "applied_by_id"
    t.json "params"
    t.json "plan"
    t.json "result"
    t.text "error"
    t.datetime "previewed_at"
    t.datetime "applied_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_formula_operations_on_entity_id"
    t.index ["fund_id", "created_at"], name: "index_fund_formula_operations_on_fund_id_and_created_at"
    t.index ["status"], name: "index_fund_formula_operations_on_status"
  end

  create_table "fund_formulas", force: :cascade do |t|
    t.bigint "fund_id"
    t.bigint "entity_id"
    t.string "name", limit: 125
    t.text "description"
    t.text "formula"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sequence", default: 0
    t.string "rule_type", limit: 50
    t.boolean "enabled", default: false
    t.string "entry_type", limit: 60
    t.boolean "roll_up", default: false
    t.string "rule_for", limit: 10, default: "Accounting"
    t.datetime "deleted_at"
    t.integer "import_upload_id"
    t.integer "execution_time"
    t.boolean "explain", default: true
    t.string "tag_list"
    t.boolean "is_template", default: false
    t.boolean "generate_ytd_qtly", default: false
    t.text "meta_data"
    t.text "ai_description"
    t.json "timing"
    t.boolean "add_to_commitment_cache", default: false, null: false
    t.index ["deleted_at"], name: "index_fund_formulas_on_deleted_at"
    t.index ["entity_id"], name: "index_fund_formulas_on_entity_id"
    t.index ["fund_id"], name: "index_fund_formulas_on_fund_id"
  end

  create_table "fund_ledger_account_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "financial_statement_account_id", null: false
    t.bigint "settles_against_account_id"
    t.string "tax_type", limit: 20
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_ledger_account_settings_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_fl_account_settings_on_account", unique: true
    t.index ["fund_id"], name: "index_fund_ledger_account_settings_on_fund_id"
    t.index ["settles_against_account_id"], name: "idx_fl_account_settings_on_settles_against"
  end

  create_table "fund_ledger_journal_lines", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "fund_ledger_journal_id", null: false
    t.bigint "financial_statement_account_id", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_ledger_journal_lines_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_fl_journal_lines_on_account"
    t.index ["fund_id"], name: "index_fund_ledger_journal_lines_on_fund_id"
    t.index ["fund_ledger_journal_id"], name: "index_fund_ledger_journal_lines_on_fund_ledger_journal_id"
  end

  create_table "fund_ledger_journals", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 12, default: "payment", null: false
    t.date "journal_date", null: false
    t.string "description", limit: 250, null: false
    t.string "status", limit: 10, default: "draft", null: false
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.text "rejection_reason"
    t.bigint "reversal_of_id"
    t.bigint "document_folder_id"
    t.string "opening_key", limit: 30
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "import_ref", limit: 40
    t.bigint "import_upload_id"
    t.index ["approved_by_id"], name: "index_fund_ledger_journals_on_approved_by_id"
    t.index ["document_folder_id"], name: "index_fund_ledger_journals_on_document_folder_id"
    t.index ["entity_id"], name: "index_fund_ledger_journals_on_entity_id"
    t.index ["fund_id", "import_ref"], name: "index_fund_ledger_journals_on_fund_id_and_import_ref", unique: true
    t.index ["fund_id", "status", "journal_date"], name: "idx_fl_journals_on_fund_status_date"
    t.index ["fund_id"], name: "index_fund_ledger_journals_on_fund_id"
    t.index ["import_upload_id"], name: "index_fund_ledger_journals_on_import_upload_id"
    t.index ["opening_key"], name: "index_fund_ledger_journals_on_opening_key", unique: true
    t.index ["reversal_of_id"], name: "index_fund_ledger_journals_on_reversal_of_id"
  end

  create_table "fund_ledger_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.boolean "enabled", default: false, null: false
    t.date "go_live_date"
    t.string "drawdown_fee_treatment", limit: 10, default: "capital", null: false
    t.string "bank_statement_entry_type", limit: 60
    t.string "bank_statement_entry_name", limit: 125
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_ledger_settings_on_entity_id"
    t.index ["fund_id"], name: "index_fund_ledger_settings_on_fund_id", unique: true
  end

  create_table "fund_ledger_splits", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "part", limit: 30, null: false
    t.string "basis", limit: 20, null: false
    t.string "name", limit: 100, null: false
    t.string "value", limit: 100
    t.bigint "financial_statement_account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_ledger_splits_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_fl_splits_on_account"
    t.index ["fund_id", "part", "basis", "name", "value"], name: "idx_fl_splits_unique", unique: true
  end

  create_table "fund_ledger_system_accounts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 30, null: false
    t.bigint "financial_statement_account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_ledger_system_accounts_on_entity_id"
    t.index ["financial_statement_account_id"], name: "idx_fl_system_accounts_on_account"
    t.index ["fund_id", "kind"], name: "index_fund_ledger_system_accounts_on_fund_id_and_kind", unique: true
  end

  create_table "fund_navs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "unit_type", limit: 40, null: false
    t.date "nav_date", null: false
    t.string "status", limit: 10, default: "draft", null: false
    t.string "source", limit: 10, default: "computed", null: false
    t.decimal "investments_fmv_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "cash_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "other_assets_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "mgmt_fee_payable_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "perf_fee_payable_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "perf_fee_accrued_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "other_liabilities_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "nav_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "units_outstanding", precision: 26, scale: 8, default: "0.0", null: false
    t.decimal "nav_per_unit_before_perf_cents", precision: 24, scale: 4
    t.decimal "nav_per_unit_cents", precision: 24, scale: 4
    t.decimal "class_share", precision: 12, scale: 10, default: "1.0", null: false
    t.decimal "hwm_cents", precision: 24, scale: 4
    t.decimal "hwm_after_cents", precision: 24, scale: 4
    t.boolean "crystallised", default: false, null: false
    t.date "mgmt_fee_accrued_to"
    t.json "overrides"
    t.json "breakdown"
    t.string "inputs_fingerprint", limit: 64
    t.bigint "prepared_by_id"
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.bigint "import_upload_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "dealing_in_progress_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "class_expenses_payable_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "mgmt_fee_accounted_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "mgmt_fee_paid_accounted_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.json "late_fee_decisions"
    t.index ["approved_by_id"], name: "index_fund_navs_on_approved_by_id"
    t.index ["entity_id"], name: "index_fund_navs_on_entity_id"
    t.index ["fund_id", "unit_type", "nav_date"], name: "index_fund_navs_on_fund_id_and_unit_type_and_nav_date", unique: true
    t.index ["fund_id", "unit_type", "status", "nav_date"], name: "idx_on_fund_id_unit_type_status_nav_date_6eeda9f78e"
    t.index ["import_upload_id"], name: "index_fund_navs_on_import_upload_id"
    t.index ["prepared_by_id"], name: "index_fund_navs_on_prepared_by_id"
  end

  create_table "fund_ratio_run_templates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "anchor_fund_id"
    t.string "name", null: false
    t.string "run_type", null: false
    t.json "fund_ids", null: false
    t.json "portfolio_company_ids", null: false
    t.string "portfolio_companies_tags"
    t.json "sectors", null: false
    t.string "currency"
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "tags", null: false
    t.index ["anchor_fund_id"], name: "index_fund_ratio_run_templates_on_anchor_fund_id"
    t.index ["entity_id", "name"], name: "index_fund_ratio_run_templates_on_entity_id_and_name", unique: true
    t.index ["entity_id"], name: "index_fund_ratio_run_templates_on_entity_id"
    t.index ["user_id"], name: "index_fund_ratio_run_templates_on_user_id"
  end

  create_table "fund_ratio_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "anchor_fund_id"
    t.bigint "user_id", null: false
    t.string "run_type", null: false
    t.string "name", null: false
    t.date "end_date", null: false
    t.string "currency"
    t.json "fund_ids", null: false
    t.json "portfolio_company_ids", null: false
    t.json "sectors", null: false
    t.string "portfolio_companies_tags"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "fund_ratio_run_template_id"
    t.index "(cast(`fund_ids` as unsigned array))", name: "idx_frr_fund_ids"
    t.index "(cast(`portfolio_company_ids` as unsigned array))", name: "idx_frr_portfolio_company_ids"
    t.index ["anchor_fund_id"], name: "index_fund_ratio_runs_on_anchor_fund_id"
    t.index ["entity_id", "end_date", "name"], name: "idx_frr_unique_fingerprint", unique: true
    t.index ["entity_id"], name: "index_fund_ratio_runs_on_entity_id"
    t.index ["fund_ratio_run_template_id"], name: "index_fund_ratio_runs_on_fund_ratio_run_template_id"
    t.index ["user_id"], name: "index_fund_ratio_runs_on_user_id"
  end

  create_table "fund_ratio_workings", force: :cascade do |t|
    t.bigint "fund_ratio_id", null: false
    t.json "working", null: false
    t.string "inputs_fingerprint", limit: 64
    t.integer "version", limit: 2, default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fund_ratio_id"], name: "index_fund_ratio_workings_on_fund_ratio_id", unique: true
  end

  create_table "fund_ratios", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id"
    t.bigint "valuation_id"
    t.string "name"
    t.decimal "value", precision: 20, scale: 8, default: "0.0"
    t.string "display_value", limit: 50
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.bigint "capital_commitment_id"
    t.date "end_date"
    t.string "owner_type"
    t.bigint "owner_id"
    t.json "cash_flows"
    t.boolean "latest", default: false
    t.bigint "import_upload_id"
    t.string "scenario", limit: 40, default: "Default"
    t.bigint "form_type_id"
    t.string "label", limit: 50
    t.string "computation_context_type"
    t.bigint "computation_context_id"
    t.index ["capital_commitment_id"], name: "index_fund_ratios_on_capital_commitment_id"
    t.index ["computation_context_type", "computation_context_id"], name: "index_fund_ratios_on_computation_context"
    t.index ["deleted_at"], name: "index_fund_ratios_on_deleted_at"
    t.index ["entity_id"], name: "index_fund_ratios_on_entity_id"
    t.index ["form_type_id"], name: "index_fund_ratios_on_form_type_id"
    t.index ["fund_id"], name: "index_fund_ratios_on_fund_id"
    t.index ["owner_type", "owner_id"], name: "index_fund_ratios_on_owner"
    t.index ["valuation_id"], name: "index_fund_ratios_on_valuation_id"
  end

  create_table "fund_reports", force: :cascade do |t|
    t.bigint "fund_id", null: false
    t.bigint "entity_id", null: false
    t.string "name", limit: 50
    t.string "name_of_scheme"
    t.json "data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "start_date"
    t.date "end_date"
    t.bigint "form_type_id"
    t.index ["entity_id"], name: "index_fund_reports_on_entity_id"
    t.index ["form_type_id"], name: "index_fund_reports_on_form_type_id"
    t.index ["fund_id"], name: "index_fund_reports_on_fund_id"
  end

  create_table "fund_scenario_assumptions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "fund_scenario_id", null: false
    t.string "kind", limit: 20, null: false
    t.integer "position", default: 0, null: false
    t.boolean "enabled", default: true, null: false
    t.bigint "portfolio_company_id"
    t.bigint "investment_instrument_id"
    t.date "effective_date", null: false
    t.json "params"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_scenario_assumptions_on_entity_id"
    t.index ["fund_id"], name: "index_fund_scenario_assumptions_on_fund_id"
    t.index ["fund_scenario_id"], name: "index_fund_scenario_assumptions_on_fund_scenario_id"
    t.index ["portfolio_company_id"], name: "index_fund_scenario_assumptions_on_portfolio_company_id"
  end

  create_table "fund_scenario_results", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "fund_scenario_id", null: false
    t.string "inputs_digest", limit: 64, null: false
    t.integer "engine_version", default: 1, null: false
    t.string "status", limit: 20, default: "queued", null: false
    t.text "error_message"
    t.date "horizon_date"
    t.json "base_metrics"
    t.json "scenario_metrics"
    t.json "steps"
    t.json "warnings"
    t.datetime "computed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "flows"
    t.index ["entity_id"], name: "index_fund_scenario_results_on_entity_id"
    t.index ["fund_id"], name: "index_fund_scenario_results_on_fund_id"
    t.index ["fund_scenario_id", "inputs_digest"], name: "idx_on_fund_scenario_id_inputs_digest_f1639d9ca9"
    t.index ["fund_scenario_id"], name: "index_fund_scenario_results_on_fund_scenario_id"
  end

  create_table "fund_scenarios", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "user_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.date "as_of_date", null: false
    t.string "status", limit: 20, default: "draft", null: false
    t.datetime "published_at"
    t.string "published_digest", limit: 64
    t.json "sensitivity"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_scenarios_on_entity_id"
    t.index ["fund_id"], name: "index_fund_scenarios_on_fund_id"
    t.index ["user_id"], name: "index_fund_scenarios_on_user_id"
  end

  create_table "fund_unit_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 40
    t.decimal "management_fee", precision: 24, scale: 8, default: "0.0"
    t.decimal "setup_fee", precision: 24, scale: 8, default: "0.0"
    t.bigint "form_type_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "carry", precision: 24, scale: 8, default: "0.0"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.string "isin", limit: 15
    t.boolean "gp_units", default: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_fund_unit_settings_on_deleted_at"
    t.index ["entity_id"], name: "index_fund_unit_settings_on_entity_id"
    t.index ["form_type_id"], name: "index_fund_unit_settings_on_form_type_id"
    t.index ["fund_id"], name: "index_fund_unit_settings_on_fund_id"
  end

  create_table "fund_unit_transfers", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "from_commitment_id", null: false
    t.bigint "to_commitment_id", null: false
    t.integer "transfer_ratio"
    t.date "transfer_date"
    t.decimal "price", precision: 20, scale: 2
    t.decimal "premium", precision: 20, scale: 2
    t.boolean "transfer_account_entries"
    t.string "account_entries_excluded"
    t.string "transfer_token"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_fund_unit_transfers_on_entity_id"
    t.index ["from_commitment_id"], name: "index_fund_unit_transfers_on_from_commitment_id"
    t.index ["fund_id"], name: "index_fund_unit_transfers_on_fund_id"
    t.index ["to_commitment_id"], name: "index_fund_unit_transfers_on_to_commitment_id"
  end

  create_table "fund_units", force: :cascade do |t|
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id", null: false
    t.bigint "investor_id", null: false
    t.string "unit_type", limit: 40
    t.decimal "quantity", precision: 26, scale: 8, default: "0.0", null: false
    t.text "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.decimal "price_old", precision: 20, scale: 2, default: "0.0"
    t.string "owner_type"
    t.bigint "owner_id"
    t.decimal "premium_old", precision: 20, scale: 2, default: "0.0"
    t.decimal "total_premium_cents", precision: 20, scale: 2, default: "0.0"
    t.date "issue_date"
    t.bigint "import_upload_id"
    t.string "transfer", limit: 8
    t.decimal "price_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "premium_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "deleted_at"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.index ["capital_commitment_id"], name: "index_fund_units_on_capital_commitment_id"
    t.index ["deleted_at"], name: "index_fund_units_on_deleted_at"
    t.index ["entity_id"], name: "index_fund_units_on_entity_id"
    t.index ["fund_id"], name: "index_fund_units_on_fund_id"
    t.index ["investor_id"], name: "index_fund_units_on_investor_id"
    t.index ["owner_type", "owner_id"], name: "index_fund_units_on_owner"
  end

  create_table "funding_rounds", force: :cascade do |t|
    t.string "name"
    t.decimal "total_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.string "currency", limit: 5
    t.decimal "pre_money_valuation_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "post_money_valuation_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "amount_raised_cents", precision: 20, scale: 2, default: "0.0"
    t.string "status", default: "Open"
    t.date "closed_on"
    t.datetime "deleted_at"
    t.integer "equity", default: 0
    t.integer "preferred", default: 0
    t.integer "options", default: 0
    t.string "liq_pref_type", limit: 25
    t.string "anti_dilution", limit: 50
    t.decimal "price_cents", precision: 20, scale: 2, default: "0.0"
    t.integer "units", default: 0
    t.index ["deleted_at"], name: "index_funding_rounds_on_deleted_at"
    t.index ["entity_id"], name: "index_funding_rounds_on_entity_id"
  end

  create_table "funds", force: :cascade do |t|
    t.string "name"
    t.decimal "committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.text "details"
    t.decimal "collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "entity_id", null: false
    t.string "tag_list"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "form_type_id"
    t.decimal "distribution_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "funding_round_id"
    t.boolean "show_valuations", default: false
    t.boolean "show_fund_ratios", default: false
    t.bigint "fund_signatory_id"
    t.bigint "trustee_signatory_id"
    t.string "currency", limit: 5, null: false
    t.string "commitment_doc_list", limit: 100
    t.datetime "deleted_at"
    t.bigint "data_room_folder_id"
    t.bigint "document_folder_id"
    t.string "unit_types"
    t.string "units_allocation_engine", limit: 50
    t.decimal "total_units_premium_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "editable_formulas", default: false
    t.string "category", limit: 15
    t.date "start_date"
    t.decimal "target_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "capital_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "other_fee_cents", precision: 20, scale: 2, default: "0.0"
    t.json "json_fields"
    t.string "esign_emails"
    t.boolean "show_portfolios", default: false
    t.integer "capital_commitments_count", default: 0, null: false
    t.bigint "import_upload_id"
    t.date "first_close_date"
    t.date "last_close_date"
    t.bigint "master_fund_id"
    t.string "tracking_currency", limit: 3
    t.decimal "tracking_collected_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_call_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_co_invest_call_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_distribution_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.decimal "tracking_committed_amount_cents", precision: 20, scale: 4, default: "0.0"
    t.date "snapshot_date"
    t.boolean "snapshot", default: false
    t.bigint "orignal_id"
    t.string "portfolio_cost_type", limit: 10, default: "FIFO", null: false
    t.boolean "show_fund_units", default: true
    t.text "lp_commentary"
    t.boolean "enable_ai_commentary", default: true, null: false
    t.string "tracking_currency_change_state", limit: 20
    t.string "tracking_currency_changing_to", limit: 3
    t.datetime "tracking_currency_change_started_at"
    t.bigint "features", default: 0, null: false
    t.bigint "lp_allocation_fund_formula_id"
    t.bigint "lp_fmv_fund_formula_id"
    t.string "folio_id_prefix", limit: 10
    t.string "vehicle_type", limit: 10
    t.string "market", limit: 2
    t.date "first_sale_date"
    t.bigint "individual_kyc_form_type_id"
    t.bigint "non_individual_kyc_form_type_id"
    t.index ["data_room_folder_id"], name: "index_funds_on_data_room_folder_id"
    t.index ["deleted_at"], name: "index_funds_on_deleted_at"
    t.index ["document_folder_id"], name: "index_funds_on_document_folder_id"
    t.index ["entity_id", "vehicle_type"], name: "index_funds_on_entity_id_and_vehicle_type"
    t.index ["entity_id"], name: "index_funds_on_entity_id"
    t.index ["form_type_id"], name: "index_funds_on_form_type_id"
    t.index ["fund_signatory_id"], name: "index_funds_on_fund_signatory_id"
    t.index ["funding_round_id"], name: "index_funds_on_funding_round_id"
    t.index ["import_upload_id"], name: "index_funds_on_import_upload_id"
    t.index ["individual_kyc_form_type_id"], name: "index_funds_on_individual_kyc_form_type_id"
    t.index ["lp_allocation_fund_formula_id"], name: "index_funds_on_lp_allocation_fund_formula_id"
    t.index ["lp_fmv_fund_formula_id"], name: "index_funds_on_lp_fmv_fund_formula_id"
    t.index ["master_fund_id"], name: "index_funds_on_master_fund_id"
    t.index ["non_individual_kyc_form_type_id"], name: "index_funds_on_non_individual_kyc_form_type_id"
    t.index ["snapshot_date"], name: "index_funds_on_snapshot_date"
    t.index ["trustee_signatory_id"], name: "index_funds_on_trustee_signatory_id"
  end

  create_table "grid_view_preferences", force: :cascade do |t|
    t.bigint "custom_grid_view_id"
    t.string "name"
    t.string "key"
    t.boolean "selected"
    t.integer "sequence"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "entity_id", null: false
    t.string "data_type"
    t.string "label"
    t.boolean "derived_field"
    t.string "alignment", limit: 12
    t.index ["custom_grid_view_id", "sequence"], name: "idx_on_custom_grid_view_id_sequence_ef881fc72b"
    t.index ["custom_grid_view_id"], name: "index_grid_view_preferences_on_custom_grid_view_id"
    t.index ["entity_id"], name: "index_grid_view_preferences_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_grid_view_preferences_on_owner"
  end

  create_table "guide_search_synonyms", force: :cascade do |t|
    t.string "terms", limit: 500, null: false
    t.boolean "enabled", default: true, null: false
    t.string "note"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "import_uploads", force: :cascade do |t|
    t.string "name"
    t.bigint "entity_id", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "user_id", null: false
    t.string "import_type", limit: 50
    t.text "status"
    t.text "error_text"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "total_rows_count", default: 0
    t.integer "processed_row_count", default: 0
    t.integer "failed_row_count", default: 0
    t.text "import_file_data"
    t.text "import_results_data"
    t.text "custom_fields_created"
    t.json "row_errors"
    t.bigint "support_user_id"
    t.index ["entity_id"], name: "index_import_uploads_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_import_uploads_on_owner"
    t.index ["user_id"], name: "index_import_uploads_on_user_id"
  end

  create_table "incoming_emails", force: :cascade do |t|
    t.string "from"
    t.text "to"
    t.string "subject"
    t.text "body"
    t.string "owner_type"
    t.bigint "owner_id"
    t.bigint "entity_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "document_folder_id"
    t.text "cc_emails"
    t.text "message_id"
    t.string "internet_message_id"
    t.datetime "received_at"
    t.bigint "filed_by_user_id"
    t.bigint "sender_user_id"
    t.string "filing_reason", limit: 40
    t.json "filing_suggestions"
    t.string "forwarded_from"
    t.datetime "confirmation_sent_at"
    t.index ["document_folder_id"], name: "index_incoming_emails_on_document_folder_id"
    t.index ["entity_id", "internet_message_id", "owner_type", "owner_id"], name: "idx_incoming_emails_dedup", unique: true, length: { owner_type: 40 }
    t.index ["entity_id", "owner_id"], name: "index_incoming_emails_on_entity_id_and_owner_id"
    t.index ["entity_id"], name: "index_incoming_emails_on_entity_id"
    t.index ["filed_by_user_id"], name: "index_incoming_emails_on_filed_by_user_id"
    t.index ["owner_type", "owner_id"], name: "index_incoming_emails_on_owner"
    t.index ["sender_user_id"], name: "index_incoming_emails_on_sender_user_id"
  end

  create_table "integration_account_mappings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "external_id", limit: 64, null: false
    t.string "code", limit: 20
    t.string "name", limit: 150
    t.string "account_type", limit: 30
    t.string "account_class", limit: 20
    t.string "target_type", limit: 40
    t.bigint "target_id"
    t.string "status", limit: 10, default: "unmapped", null: false
    t.decimal "latest_amount", precision: 20, scale: 2
    t.date "latest_period"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "direction", limit: 3
    t.index ["entity_id"], name: "index_integration_account_mappings_on_entity_id"
    t.index ["integration_connection_id", "external_id"], name: "idx_integration_account_mappings_external", unique: true
    t.index ["integration_connection_id", "status"], name: "idx_integration_account_mappings_status"
    t.index ["target_type", "target_id"], name: "idx_integration_account_mappings_target"
  end

  create_table "integration_connect_links", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.string "provider", limit: 30, null: false
    t.string "email", null: false
    t.string "token_digest", limit: 64, null: false
    t.datetime "expires_at", null: false
    t.datetime "used_at"
    t.datetime "replaced_at"
    t.boolean "simulated", default: false, null: false
    t.bigint "sent_by_id"
    t.bigint "integration_connection_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "opened_at"
    t.index ["entity_id"], name: "index_integration_connect_links_on_entity_id"
    t.index ["integration_connection_id"], name: "index_integration_connect_links_on_integration_connection_id"
    t.index ["investor_id", "provider"], name: "index_integration_connect_links_on_investor_id_and_provider"
    t.index ["investor_id"], name: "index_integration_connect_links_on_investor_id"
    t.index ["sent_by_id"], name: "index_integration_connect_links_on_sent_by_id"
    t.index ["token_digest"], name: "index_integration_connect_links_on_token_digest", unique: true
  end

  create_table "integration_connections", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "owner_type", limit: 30, default: "Entity", null: false
    t.bigint "owner_id", null: false
    t.string "provider", limit: 30, null: false
    t.string "name", limit: 100, null: false
    t.string "external_account_id", limit: 100
    t.string "external_account_name"
    t.string "status", limit: 20, default: "connected", null: false
    t.text "credentials"
    t.datetime "token_expires_at"
    t.json "settings"
    t.json "subscribed_events"
    t.bigint "connected_by_id"
    t.datetime "connected_at", null: false
    t.bigint "paused_by_id"
    t.datetime "paused_at"
    t.bigint "disconnected_by_id"
    t.datetime "disconnected_at"
    t.datetime "last_success_at"
    t.datetime "first_failed_at"
    t.string "last_error"
    t.datetime "sync_started_at"
    t.datetime "last_pass_started_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "inbound_account_key", limit: 100
    t.index ["connected_by_id"], name: "index_integration_connections_on_connected_by_id"
    t.index ["disconnected_by_id"], name: "index_integration_connections_on_disconnected_by_id"
    t.index ["entity_id", "status"], name: "index_integration_connections_on_entity_id_and_status"
    t.index ["owner_type", "owner_id"], name: "index_integration_connections_on_owner_type_and_owner_id"
    t.index ["paused_by_id"], name: "index_integration_connections_on_paused_by_id"
    t.index ["provider", "inbound_account_key"], name: "idx_integration_connections_on_inbound_key"
    t.index ["status", "provider"], name: "index_integration_connections_on_status_and_provider"
  end

  create_table "integration_field_mappings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "direction", limit: 8, null: false
    t.string "caphive_field", limit: 40, null: false
    t.string "external_field", limit: 80
    t.string "transform", limit: 10
    t.string "fixed_value"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_integration_field_mappings_on_entity_id"
    t.index ["integration_connection_id", "direction", "caphive_field"], name: "idx_integration_field_mappings_field", unique: true
  end

  create_table "integration_record_links", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "local_type", limit: 40, null: false
    t.bigint "local_id", null: false
    t.string "external_type", limit: 60, null: false
    t.string "external_id", null: false
    t.string "origin", limit: 10, null: false
    t.string "fingerprint", limit: 64
    t.datetime "last_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_integration_record_links_on_entity_id"
    t.index ["integration_connection_id", "external_type", "external_id"], name: "idx_integration_links_on_external", unique: true
    t.index ["integration_connection_id", "local_type", "local_id", "external_type"], name: "idx_integration_links_on_local", unique: true
  end

  create_table "integration_review_items", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "external_type", limit: 40, null: false
    t.string "external_id", limit: 64, null: false
    t.string "status", limit: 10, default: "pending", null: false
    t.json "fields", null: false
    t.string "fingerprint", limit: 64
    t.boolean "changed_since_accept", default: false, null: false
    t.string "record_type", limit: 40
    t.bigint "record_id"
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_integration_review_items_on_entity_id"
    t.index ["integration_connection_id", "external_type", "external_id"], name: "idx_integration_review_items_on_external", unique: true
    t.index ["integration_connection_id", "status", "id"], name: "idx_integration_review_items_on_status"
    t.index ["record_type", "record_id"], name: "index_integration_review_items_on_record_type_and_record_id"
    t.index ["reviewed_by_id"], name: "index_integration_review_items_on_reviewed_by_id"
  end

  create_table "integration_showcase_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "scenario_key", limit: 60, null: false
    t.string "status", limit: 10, default: "ready", null: false
    t.integer "current_step", default: 0, null: false
    t.json "context", null: false
    t.json "step_results", null: false
    t.bigint "started_by_id"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "scenario_key", "id"], name: "idx_showcase_runs_on_scenario"
    t.index ["started_by_id"], name: "index_integration_showcase_runs_on_started_by_id"
  end

  create_table "integration_showcases", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "status", limit: 10, default: "preparing", null: false
    t.json "data", null: false
    t.string "error_message"
    t.bigint "prepared_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_integration_showcases_on_entity_id", unique: true
    t.index ["prepared_by_id"], name: "index_integration_showcases_on_prepared_by_id"
  end

  create_table "integration_simulated_api_calls", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id"
    t.string "direction", limit: 10, default: "outbound", null: false
    t.string "http_method", limit: 10, null: false
    t.string "url", limit: 2048, null: false
    t.json "request_headers"
    t.text "request_body"
    t.integer "status", null: false
    t.json "response_headers"
    t.text "response_body"
    t.integer "duration_ms", default: 0, null: false
    t.string "fault_applied", limit: 20
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_integration_simulated_api_calls_on_entity_id"
    t.index ["integration_connection_id", "id"], name: "idx_sim_api_calls_on_connection"
  end

  create_table "integration_simulated_records", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "record_type", limit: 60, null: false
    t.string "external_id", limit: 64, null: false
    t.json "fields", null: false
    t.string "origin", limit: 10, null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_integration_simulated_records_on_created_by_id"
    t.index ["entity_id"], name: "index_integration_simulated_records_on_entity_id"
    t.index ["integration_connection_id", "record_type", "external_id"], name: "idx_sim_records_on_external", unique: true
    t.index ["integration_connection_id", "record_type", "updated_at"], name: "idx_sim_records_on_changed"
    t.index ["updated_by_id"], name: "index_integration_simulated_records_on_updated_by_id"
  end

  create_table "integration_sync_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "integration_connection_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "trigger", limit: 20, null: false
    t.string "event_name", limit: 60
    t.string "subject_type", limit: 40
    t.bigint "subject_id"
    t.string "status", limit: 20, default: "queued", null: false
    t.json "payload"
    t.integer "attempts", default: 0, null: false
    t.integer "read_count", default: 0, null: false
    t.integer "written_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.string "error_message"
    t.text "error_detail"
    t.string "job_id", limit: 64
    t.bigint "created_by_id"
    t.datetime "queued_at", null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_integration_sync_runs_on_created_by_id"
    t.index ["entity_id"], name: "index_integration_sync_runs_on_entity_id"
    t.index ["integration_connection_id", "id"], name: "idx_integration_sync_runs_on_connection_and_id"
    t.index ["status", "queued_at"], name: "index_integration_sync_runs_on_status_and_queued_at"
    t.index ["subject_type", "subject_id"], name: "index_integration_sync_runs_on_subject_type_and_subject_id"
  end

  create_table "interests", force: :cascade do |t|
    t.integer "entity_id"
    t.integer "quantity"
    t.decimal "price", precision: 10
    t.bigint "user_id"
    t.integer "interest_entity_id"
    t.bigint "secondary_sale_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "escrow_deposited", default: false
    t.decimal "final_price", precision: 10, scale: 2, default: "0.0"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "allocation_quantity", default: 0
    t.decimal "allocation_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "allocation_percentage", precision: 5, scale: 2, default: "0.0"
    t.boolean "finalized", default: false
    t.string "buyer_entity_name", limit: 100
    t.text "address"
    t.string "contact_name", limit: 50
    t.string "email"
    t.string "PAN", limit: 15
    t.boolean "final_agreement", default: false
    t.bigint "form_type_id"
    t.integer "offer_quantity", default: 0
    t.boolean "verified", default: false
    t.text "comments"
    t.text "spa_data"
    t.bigint "funding_round_id"
    t.text "signature_data"
    t.string "demat", limit: 20
    t.string "city", limit: 20
    t.string "bank_account_number", limit: 40
    t.string "ifsc_code", limit: 20
    t.bigint "final_agreement_user_id"
    t.string "custom_matching_vals"
    t.datetime "deleted_at"
    t.bigint "document_folder_id"
    t.bigint "investor_id"
    t.json "json_fields"
    t.string "buyer_signatory_emails"
    t.bigint "import_upload_id"
    t.text "pan_verification_response"
    t.string "pan_verification_status"
    t.boolean "pan_verified"
    t.text "bank_verification_response"
    t.string "bank_verification_status"
    t.boolean "bank_verified"
    t.string "short_listed_status", default: "pending", null: false
    t.boolean "completed", default: false
    t.bigint "status_updated_by_id"
    t.datetime "status_updated_at"
    t.bigint "investor_kyc_id"
    t.index ["custom_matching_vals"], name: "index_interests_on_custom_matching_vals"
    t.index ["deleted_at"], name: "index_interests_on_deleted_at"
    t.index ["document_folder_id"], name: "index_interests_on_document_folder_id"
    t.index ["entity_id"], name: "index_interests_on_entity_id"
    t.index ["final_agreement_user_id"], name: "index_interests_on_final_agreement_user_id"
    t.index ["form_type_id"], name: "index_interests_on_form_type_id"
    t.index ["funding_round_id"], name: "index_interests_on_funding_round_id"
    t.index ["import_upload_id"], name: "index_interests_on_import_upload_id"
    t.index ["interest_entity_id"], name: "index_interests_on_interest_entity_id"
    t.index ["investor_id"], name: "index_interests_on_investor_id"
    t.index ["investor_kyc_id"], name: "index_interests_on_investor_kyc_id"
    t.index ["secondary_sale_id"], name: "index_interests_on_secondary_sale_id"
    t.index ["status_updated_by_id"], name: "index_interests_on_status_updated_by_id"
    t.index ["user_id"], name: "index_interests_on_user_id"
  end

  create_table "investment_criteria_templates", force: :cascade do |t|
    t.string "name", null: false
    t.json "criteria", null: false
    t.bigint "created_by_user_id", null: false
    t.integer "usage_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.index ["created_by_user_id"], name: "index_investment_criteria_templates_on_created_by_user_id"
    t.index ["entity_id", "usage_count"], name: "index_investment_criteria_templates_on_entity_and_usage"
    t.index ["entity_id"], name: "index_investment_criteria_templates_on_entity_id"
  end

  create_table "investment_instruments", force: :cascade do |t|
    t.string "name"
    t.string "category", limit: 15
    t.string "sub_category", limit: 100
    t.string "sector", limit: 100
    t.bigint "entity_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "investment_domicile", limit: 15
    t.boolean "startup", default: false
    t.json "json_fields"
    t.bigint "form_type_id"
    t.string "currency", limit: 5
    t.bigint "import_upload_id"
    t.string "isin", limit: 12
    t.string "ticker", limit: 30
    t.string "exchange", limit: 10
    t.string "pricing_method", limit: 10, default: "manual", null: false
    t.index ["deleted_at"], name: "index_investment_instruments_on_deleted_at"
    t.index ["entity_id", "exchange", "ticker"], name: "idx_instruments_entity_exchange_ticker", unique: true
    t.index ["entity_id", "isin"], name: "idx_instruments_entity_isin"
    t.index ["entity_id"], name: "index_investment_instruments_on_entity_id"
    t.index ["form_type_id"], name: "index_investment_instruments_on_form_type_id"
    t.index ["portfolio_company_id"], name: "index_investment_instruments_on_portfolio_company_id"
  end

  create_table "investment_opportunities", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "company_name", limit: 100
    t.decimal "fund_raise_amount_cents", precision: 15, scale: 2, default: "0.0"
    t.decimal "valuation_cents", precision: 15, scale: 2, default: "0.0"
    t.decimal "min_ticket_size_cents", precision: 15, scale: 2, default: "0.0"
    t.date "last_date"
    t.string "currency", limit: 10
    t.text "logo_data"
    t.text "video_data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "form_type_id"
    t.decimal "eoi_amount_cents", precision: 15, scale: 2, default: "0.0"
    t.boolean "lock_allocations", default: false
    t.boolean "lock_eoi", default: false
    t.text "buyer_docs_list"
    t.bigint "funding_round_id"
    t.string "tag_list", limit: 120
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.boolean "shareable", default: false
    t.bigint "data_room_folder_id"
    t.boolean "show_key_metrics", default: true, null: false
    t.boolean "show_express_interest", default: true, null: false
    t.boolean "ask_for_kyc", default: false, null: false
    t.bigint "individual_kyc_form_type_id"
    t.bigint "non_individual_kyc_form_type_id"
    t.index ["data_room_folder_id"], name: "index_investment_opportunities_on_data_room_folder_id"
    t.index ["document_folder_id"], name: "index_investment_opportunities_on_document_folder_id"
    t.index ["entity_id"], name: "index_investment_opportunities_on_entity_id"
    t.index ["form_type_id"], name: "index_investment_opportunities_on_form_type_id"
    t.index ["funding_round_id"], name: "index_investment_opportunities_on_funding_round_id"
    t.index ["individual_kyc_form_type_id"], name: "index_investment_opportunities_on_individual_kyc_form_type_id"
    t.index ["non_individual_kyc_form_type_id"], name: "index_io_on_non_individual_kyc_form_type_id"
  end

  create_table "investments", force: :cascade do |t|
    t.bigint "portfolio_company_id", null: false
    t.bigint "entity_id", null: false
    t.string "category", limit: 10
    t.string "currency", limit: 3
    t.string "investor_name"
    t.string "investment_type", limit: 15
    t.string "funding_round", limit: 40
    t.decimal "quantity", precision: 10
    t.decimal "price_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.date "investment_date"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "import_upload_id"
    t.json "json_fields"
    t.bigint "form_type_id"
    t.string "instrument_name", limit: 50
    t.decimal "instrument_quantity", precision: 10, scale: 2
    t.string "subgroup", limit: 100
    t.index ["entity_id"], name: "index_investments_on_entity_id"
    t.index ["form_type_id"], name: "index_investments_on_form_type_id"
    t.index ["portfolio_company_id"], name: "index_investments_on_portfolio_company_id"
    t.index ["subgroup"], name: "index_investments_on_subgroup"
  end

  create_table "investor_accesses", force: :cascade do |t|
    t.integer "investor_id"
    t.integer "user_id"
    t.string "email"
    t.boolean "approved"
    t.integer "granted_by"
    t.integer "entity_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.string "first_name"
    t.string "last_name"
    t.boolean "send_confirmation", default: false
    t.bigint "investor_entity_id"
    t.boolean "is_investor_advisor", default: false
    t.string "phone", limit: 15
    t.boolean "whatsapp_enabled", default: false
    t.text "cc"
    t.bigint "import_upload_id"
    t.boolean "email_enabled", default: true
    t.string "tag_list", limit: 120
    t.json "json_fields"
    t.bigint "form_type_id"
    t.boolean "exempt_from_nda", default: false, null: false
    t.index ["deleted_at"], name: "index_investor_accesses_on_deleted_at"
    t.index ["email"], name: "index_investor_accesses_on_email"
    t.index ["entity_id"], name: "index_investor_accesses_on_entity_id"
    t.index ["form_type_id"], name: "index_investor_accesses_on_form_type_id"
    t.index ["investor_entity_id"], name: "index_investor_accesses_on_investor_entity_id"
    t.index ["investor_id"], name: "index_investor_accesses_on_investor_id"
    t.index ["user_id"], name: "index_investor_accesses_on_user_id"
  end

  create_table "investor_advisors", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.string "email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "permissions", default: 0, null: false
    t.string "allowed_roles", limit: 100
    t.integer "extended_permissions"
    t.bigint "import_upload_id"
    t.datetime "deleted_at"
    t.bigint "created_by_id"
    t.index ["created_by_id"], name: "index_investor_advisors_on_created_by_id"
    t.index ["deleted_at"], name: "index_investor_advisors_on_deleted_at"
    t.index ["entity_id"], name: "index_investor_advisors_on_entity_id"
    t.index ["user_id"], name: "index_investor_advisors_on_user_id"
  end

  create_table "investor_eligibility_declarations", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.string "accredited_basis", limit: 40, null: false
    t.string "qp_basis", limit: 40
    t.boolean "benefit_plan", default: false, null: false
    t.boolean "borrowed_to_invest", default: false, null: false
    t.boolean "disqualifying_event", default: false, null: false
    t.integer "look_through_count", default: 1, null: false
    t.boolean "excluded_from_headcount", default: false, null: false
    t.boolean "gp_affiliate", default: false, null: false
    t.string "status", limit: 20, default: "pending_review", null: false
    t.string "review_note", limit: 500
    t.bigint "declared_by_id", null: false
    t.datetime "declared_at", null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.date "valid_until"
    t.datetime "expiry_alerted_at"
    t.bigint "document_folder_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "fund_id"
    t.json "wording"
    t.string "wording_digest", limit: 64
    t.string "accredited_choice", limit: 50
    t.string "qp_choice", limit: 50
    t.integer "valid_months"
    t.index ["document_folder_id"], name: "index_investor_eligibility_declarations_on_document_folder_id"
    t.index ["entity_id", "status"], name: "idx_eligibility_declarations_on_entity_and_status"
    t.index ["fund_id"], name: "index_investor_eligibility_declarations_on_fund_id"
    t.index ["investor_id"], name: "index_investor_eligibility_declarations_on_investor_id"
    t.index ["investor_kyc_id", "id"], name: "idx_eligibility_declarations_on_kyc_and_id"
    t.index ["valid_until"], name: "index_investor_eligibility_declarations_on_valid_until"
  end

  create_table "investor_kpi_mappings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.string "reported_kpi_name", limit: 100
    t.string "standard_kpi_name", limit: 100
    t.decimal "lower_threshold", precision: 20, scale: 2, default: "0.0"
    t.decimal "upper_threshold", precision: 20, scale: 2, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "show_in_report", default: false
    t.string "category", limit: 40
    t.bigint "form_type_id"
    t.json "json_fields"
    t.string "data_type", limit: 10, default: "numeric"
    t.integer "position", default: 0
    t.string "ancestry"
    t.integer "child_count", default: 0
    t.bigint "import_upload_id"
    t.boolean "base_for_common_size", default: false, null: false
    t.string "autofill"
    t.string "compute_formula"
    t.string "denomination", limit: 20
    t.string "rag_comparator_tag", limit: 50, default: "Budget"
    t.string "rag_direction", limit: 20
    t.decimal "rag_red_threshold", precision: 20, scale: 4
    t.decimal "rag_green_threshold", precision: 20, scale: 4
    t.string "fx_conversion_method", limit: 20, default: "not_applicable", null: false
    t.string "source_sheet", limit: 100
    t.index ["ancestry"], name: "index_investor_kpi_mappings_on_ancestry"
    t.index ["entity_id"], name: "index_investor_kpi_mappings_on_entity_id"
    t.index ["form_type_id"], name: "index_investor_kpi_mappings_on_form_type_id"
    t.index ["investor_id"], name: "index_investor_kpi_mappings_on_investor_id"
    t.index ["reported_kpi_name"], name: "index_investor_kpi_mappings_on_reported_kpi_name"
    t.index ["standard_kpi_name"], name: "index_investor_kpi_mappings_on_standard_kpi_name"
  end

  create_table "investor_kycs", force: :cascade do |t|
    t.bigint "investor_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "form_type_id"
    t.string "PAN", limit: 15
    t.text "address"
    t.string "bank_account_number", limit: 40
    t.string "ifsc_code", limit: 20
    t.boolean "bank_verified", default: false
    t.text "bank_verification_response"
    t.string "bank_verification_status"
    t.text "signature_data"
    t.boolean "pan_verified", default: false
    t.text "pan_verification_response"
    t.string "pan_verification_status"
    t.text "comments"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "verified", default: false
    t.string "full_name"
    t.bigint "verified_by_id"
    t.datetime "deleted_at"
    t.string "investor_name"
    t.bigint "document_folder_id"
    t.date "expiry_date"
    t.string "kyc_type", limit: 15, default: "Individual"
    t.string "residency", limit: 10
    t.datetime "birth_date"
    t.text "corr_address"
    t.decimal "committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "call_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "collected_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "distribution_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "docs_completed", default: false
    t.boolean "send_kyc_form_to_user", default: false
    t.text "notification_msg"
    t.string "bank_name", limit: 100
    t.string "bank_branch"
    t.string "bank_account_type", limit: 40
    t.string "type", limit: 20
    t.json "json_fields"
    t.string "esign_emails"
    t.decimal "due_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "uncalled_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "agreement_committed_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "import_upload_id"
    t.bigint "investor_user_id"
    t.datetime "investor_user_updated_at"
    t.decimal "other_fee_cents", precision: 12, scale: 2, default: "0.0"
    t.string "agreement_unit_type", limit: 20
    t.string "slug"
    t.json "doc_question_answers"
    t.boolean "all_docs_valid", default: false
    t.boolean "compliant", default: false
    t.string "aml_status"
    t.boolean "completed_by_investor", default: false
    t.boolean "reminder_sent", default: false
    t.datetime "reminder_sent_date"
    t.string "submission_status", default: "not_sent", null: false
    t.datetime "link_sent_at"
    t.datetime "submitted_at"
    t.boolean "aml_manual_override", default: false, null: false
    t.text "aml_override_reason"
    t.bigint "ckyc_identity_id"
    t.json "ckyc_details"
    t.string "aba_routing_number", limit: 9
    t.string "import_ref_id", limit: 100
    t.string "country_code", limit: 2
    t.string "us_state_code", limit: 2
    t.index ["ckyc_identity_id"], name: "index_investor_kycs_on_ckyc_identity_id"
    t.index ["deleted_at"], name: "index_investor_kycs_on_deleted_at"
    t.index ["document_folder_id"], name: "index_investor_kycs_on_document_folder_id"
    t.index ["entity_id", "import_ref_id"], name: "index_investor_kycs_on_entity_id_and_import_ref_id"
    t.index ["entity_id"], name: "index_investor_kycs_on_entity_id"
    t.index ["form_type_id"], name: "index_investor_kycs_on_form_type_id"
    t.index ["investor_id"], name: "index_investor_kycs_on_investor_id"
    t.index ["investor_user_id"], name: "index_investor_kycs_on_investor_user_id"
    t.index ["slug"], name: "index_investor_kycs_on_slug", unique: true
    t.index ["submission_status"], name: "index_investor_kycs_on_submission_status"
    t.index ["verified_by_id"], name: "index_investor_kycs_on_verified_by_id"
  end

  create_table "investor_notice_entries", force: :cascade do |t|
    t.bigint "investor_notice_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "investor_entity_id", null: false
    t.boolean "active", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_investor_notice_entries_on_entity_id"
    t.index ["investor_entity_id"], name: "index_investor_notice_entries_on_investor_entity_id"
    t.index ["investor_id"], name: "index_investor_notice_entries_on_investor_id"
    t.index ["investor_notice_id"], name: "index_investor_notice_entries_on_investor_notice_id"
  end

  create_table "investor_notice_items", force: :cascade do |t|
    t.bigint "investor_notice_id", null: false
    t.bigint "entity_id", null: false
    t.string "title"
    t.text "details"
    t.string "link"
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "criteria"
    t.index ["entity_id"], name: "index_investor_notice_items_on_entity_id"
    t.index ["investor_notice_id"], name: "index_investor_notice_items_on_investor_notice_id"
  end

  create_table "investor_notices", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.date "start_date"
    t.text "title"
    t.string "link"
    t.string "access_rights_metadata"
    t.date "end_date"
    t.boolean "active", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "btn_label", limit: 40
    t.boolean "generate", default: false
    t.string "category", limit: 30
    t.text "criteria"
    t.index ["entity_id"], name: "index_investor_notices_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_investor_notices_on_owner"
  end

  create_table "investor_tax_forms", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.string "form_kind", limit: 10, null: false
    t.string "tin_type", limit: 10, null: false
    t.date "signed_on", null: false
    t.date "expires_on"
    t.string "treaty_country", limit: 2
    t.string "fatca_status", limit: 60
    t.bigint "created_by_id", null: false
    t.datetime "expiry_alerted_at"
    t.bigint "document_folder_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_folder_id"], name: "index_investor_tax_forms_on_document_folder_id"
    t.index ["entity_id"], name: "index_investor_tax_forms_on_entity_id"
    t.index ["expires_on"], name: "index_investor_tax_forms_on_expires_on"
    t.index ["investor_id"], name: "index_investor_tax_forms_on_investor_id"
    t.index ["investor_kyc_id", "id"], name: "index_investor_tax_forms_on_investor_kyc_id_and_id"
  end

  create_table "investors", force: :cascade do |t|
    t.integer "investor_entity_id", null: false
    t.integer "entity_id", null: false
    t.string "category", limit: 100
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "investor_name"
    t.datetime "deleted_at"
    t.date "last_interaction_date"
    t.integer "investor_access_count", default: 0
    t.integer "unapproved_investor_access_count", default: 0
    t.boolean "is_holdings_entity", default: false
    t.boolean "is_trust", default: false
    t.string "city", limit: 50
    t.bigint "form_type_id"
    t.string "tag_list", limit: 120
    t.boolean "imported", default: false
    t.bigint "document_folder_id"
    t.string "pan", limit: 40
    t.json "json_fields"
    t.string "primary_email"
    t.bigint "import_upload_id"
    t.string "slug"
    t.integer "will_receive_email", default: 0, null: false
    t.string "sector"
    t.string "primary_email_domain", limit: 191
    t.bigint "managed_by_user_id"
    t.boolean "show_to_lps", default: false, null: false
    t.index ["deleted_at"], name: "index_investors_on_deleted_at"
    t.index ["document_folder_id"], name: "index_investors_on_document_folder_id"
    t.index ["entity_id"], name: "index_investors_on_entity_id"
    t.index ["form_type_id"], name: "index_investors_on_form_type_id"
    t.index ["investor_entity_id", "entity_id", "deleted_at"], name: "idx_on_investor_entity_id_entity_id_deleted_at_983d7c8e7a", unique: true
    t.index ["investor_entity_id"], name: "index_investors_on_investor_entity_id"
    t.index ["investor_name", "entity_id"], name: "index_investors_on_investor_name_and_entity_id", unique: true
    t.index ["managed_by_user_id"], name: "index_investors_on_managed_by_user_id"
    t.index ["pan"], name: "index_investors_on_pan"
    t.index ["primary_email_domain", "entity_id"], name: "idx_investors_on_email_domain_entity"
    t.index ["slug"], name: "index_investors_on_slug", unique: true
    t.index ["tag_list"], name: "index_investors_on_tag_list"
  end

  create_table "jarvis_briefing_events", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "subject_type", limit: 40, null: false
    t.bigint "subject_id", null: false
    t.bigint "fund_id"
    t.datetime "occurred_at", null: false
    t.string "dedupe_key", limit: 80, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "dedupe_key"], name: "index_jarvis_briefing_events_on_entity_id_and_dedupe_key", unique: true
    t.index ["entity_id", "occurred_at"], name: "index_jarvis_briefing_events_on_entity_id_and_occurred_at"
  end

  create_table "jarvis_decks", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "jarvis_session_id", null: false
    t.string "title", limit: 120, null: false
    t.string "status", limit: 10, default: "draft", null: false
    t.json "slides", null: false
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_jarvis_decks_on_created_at"
    t.index ["entity_id"], name: "fk_rails_6ac05cb47a"
    t.index ["jarvis_session_id"], name: "fk_rails_c394fda897"
    t.index ["reviewed_by_id"], name: "fk_rails_a211a90f5d"
    t.index ["user_id", "created_at"], name: "index_jarvis_decks_on_user_id_and_created_at"
  end

  create_table "jarvis_deep_offers", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "jarvis_session_id", null: false
    t.integer "turn_seq", null: false
    t.text "question", null: false
    t.string "question_type", limit: 1, default: "C", null: false
    t.string "route_source", limit: 12, null: false
    t.string "playbook", limit: 40
    t.json "page_ref"
    t.string "status", limit: 10, default: "offered", null: false
    t.datetime "expires_at", null: false
    t.bigint "jarvis_deep_run_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "created_at"], name: "index_jarvis_deep_offers_on_entity_id_and_created_at"
    t.index ["jarvis_session_id", "turn_seq"], name: "index_jarvis_deep_offers_on_jarvis_session_id_and_turn_seq"
    t.index ["user_id", "status"], name: "index_jarvis_deep_offers_on_user_id_and_status"
  end

  create_table "jarvis_deep_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "jarvis_session_id", null: false
    t.integer "turn_seq", null: false
    t.text "question", null: false
    t.string "question_type", limit: 1, default: "C", null: false
    t.string "route_source", limit: 12, null: false
    t.string "playbook", limit: 40
    t.string "profile", limit: 8, default: "full", null: false
    t.string "status", limit: 10, default: "queued", null: false
    t.boolean "quick", default: false, null: false
    t.boolean "needs_review", default: false, null: false
    t.boolean "long_announced", default: false, null: false
    t.boolean "cancel_requested", default: false, null: false
    t.string "failure", limit: 40
    t.string "model", limit: 80, null: false
    t.string "request_id", limit: 36, null: false
    t.bigint "agent_chat_message_id"
    t.bigint "jarvis_deep_offer_id"
    t.json "page_ref"
    t.json "steps"
    t.text "spoken_text"
    t.json "key_points"
    t.json "key_figures"
    t.string "verdict", limit: 80
    t.datetime "started_at"
    t.datetime "model_started_at"
    t.datetime "finished_at"
    t.datetime "delivered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "created_at"], name: "index_jarvis_deep_runs_on_entity_id_and_created_at"
    t.index ["jarvis_session_id", "turn_seq"], name: "index_jarvis_deep_runs_on_jarvis_session_id_and_turn_seq"
    t.index ["request_id"], name: "index_jarvis_deep_runs_on_request_id", unique: true
    t.index ["user_id", "created_at"], name: "index_jarvis_deep_runs_on_user_id_and_created_at"
    t.index ["user_id", "status"], name: "index_jarvis_deep_runs_on_user_id_and_status"
  end

  create_table "jarvis_house_rules", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "amount_style", limit: 15, default: "by_currency", null: false
    t.integer "spoken_decimals", default: 1, null: false
    t.boolean "answer_in_english", default: false, null: false
    t.json "preferences"
    t.bigint "updated_by_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "briefing_kinds"
    t.decimal "briefing_large_amount", precision: 20, scale: 2, default: "10000000.0", null: false
    t.datetime "briefing_swept_at"
    t.json "review_templates"
    t.index ["deleted_at"], name: "index_jarvis_house_rules_on_deleted_at"
    t.index ["entity_id"], name: "index_jarvis_house_rules_on_entity_id", unique: true
    t.index ["updated_by_id"], name: "index_jarvis_house_rules_on_updated_by_id"
  end

  create_table "jarvis_lookups", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "jarvis_session_id", null: false
    t.integer "turn_seq", null: false
    t.string "call_ref", limit: 64, null: false
    t.string "tool_name", limit: 80, null: false
    t.string "args_summary", default: "", null: false
    t.string "outcome", limit: 10, null: false
    t.string "reason", limit: 60
    t.integer "row_count"
    t.json "figures"
    t.integer "duration_ms"
    t.datetime "created_at", null: false
    t.integer "server_ms"
    t.integer "for_model_bytes"
    t.index ["created_at"], name: "index_jarvis_lookups_on_created_at"
    t.index ["entity_id"], name: "index_jarvis_lookups_on_entity_id"
    t.index ["jarvis_session_id", "call_ref"], name: "index_jarvis_lookups_on_jarvis_session_id_and_call_ref", unique: true
    t.index ["jarvis_session_id", "turn_seq"], name: "index_jarvis_lookups_on_jarvis_session_id_and_turn_seq"
    t.index ["user_id"], name: "index_jarvis_lookups_on_user_id"
  end

  create_table "jarvis_plan_steps", force: :cascade do |t|
    t.string "action_key", limit: 40, null: false
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.string "fingerprint", limit: 64, null: false
    t.json "inputs"
    t.bigint "jarvis_plan_id", null: false
    t.string "message", limit: 500
    t.integer "position", null: false
    t.json "preview"
    t.bigint "record_id"
    t.string "record_type", limit: 60
    t.string "status", limit: 10, default: "pending", null: false
    t.datetime "updated_at", null: false
    t.index ["jarvis_plan_id", "position"], name: "index_jarvis_plan_steps_on_jarvis_plan_id_and_position", unique: true
    t.index ["jarvis_plan_id"], name: "index_jarvis_plan_steps_on_jarvis_plan_id"
  end

  create_table "jarvis_plans", force: :cascade do |t|
    t.string "approval_method", limit: 10
    t.datetime "approved_at"
    t.string "challenge", limit: 64
    t.datetime "challenge_expires_at"
    t.bigint "continues_plan_id"
    t.datetime "created_at", null: false
    t.string "digest", limit: 64, null: false
    t.bigint "entity_id", null: false
    t.datetime "expires_at", null: false
    t.datetime "finished_at"
    t.string "ip", limit: 45
    t.bigint "jarvis_session_id"
    t.binary "nonce", limit: 32
    t.string "outcome", limit: 500
    t.string "status", limit: 12, default: "draft", null: false
    t.datetime "stop_requested_at"
    t.string "title", limit: 120, null: false
    t.integer "turn_seq"
    t.datetime "updated_at", null: false
    t.string "user_agent", limit: 255
    t.bigint "user_id", null: false
    t.integer "version", default: 1, null: false
    t.bigint "webauthn_credential_id"
    t.index ["entity_id", "approved_at"], name: "index_jarvis_plans_on_entity_id_and_approved_at"
    t.index ["entity_id"], name: "index_jarvis_plans_on_entity_id"
    t.index ["user_id", "status"], name: "index_jarvis_plans_on_user_id_and_status"
    t.index ["user_id"], name: "index_jarvis_plans_on_user_id"
    t.index ["webauthn_credential_id"], name: "index_jarvis_plans_on_webauthn_credential_id"
  end

  create_table "jarvis_sessions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.string "status", limit: 10, default: "open", null: false
    t.datetime "expires_at", null: false
    t.datetime "ended_at"
    t.string "live_model", limit: 80, null: false
    t.integer "lookups_count", default: 0, null: false
    t.integer "lookup_limit", null: false
    t.integer "minute_limit", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "house_rules_version"
    t.json "page_scope"
    t.datetime "briefed_through"
    t.string "surface", limit: 10, default: "inline", null: false
    t.index ["entity_id", "status"], name: "index_jarvis_sessions_on_entity_id_and_status"
    t.index ["user_id", "created_at"], name: "index_jarvis_sessions_on_user_id_and_created_at"
  end

  create_table "jarvis_turns", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "user_id", null: false
    t.bigint "jarvis_session_id", null: false
    t.integer "turn_seq", null: false
    t.text "heard_text"
    t.text "spoken_text"
    t.integer "first_word_ms"
    t.integer "total_ms"
    t.string "figure_check", limit: 10, default: "none", null: false
    t.datetime "created_at", null: false
    t.string "input_mode", limit: 5, default: "voice", null: false
    t.integer "first_tool_ms"
    t.integer "tools_ms"
    t.integer "after_tools_ms"
    t.json "figure_notes"
    t.string "question_type", limit: 1
    t.string "route_source", limit: 12
    t.bigint "jarvis_deep_run_id"
    t.json "screen_snapshot"
    t.string "outcome", limit: 12
    t.index ["created_at"], name: "index_jarvis_turns_on_created_at"
    t.index ["entity_id", "created_at"], name: "index_jarvis_turns_on_entity_id_and_created_at"
    t.index ["entity_id"], name: "index_jarvis_turns_on_entity_id"
    t.index ["jarvis_session_id", "turn_seq"], name: "index_jarvis_turns_on_jarvis_session_id_and_turn_seq", unique: true
    t.index ["user_id"], name: "index_jarvis_turns_on_user_id"
  end

  create_table "kanban_boards", force: :cascade do |t|
    t.string "name"
    t.integer "owner_id"
    t.string "owner_type"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.index ["entity_id"], name: "index_kanban_boards_on_entity_id"
    t.index ["owner_id", "owner_type"], name: "index_kanban_boards_on_owner_id_and_owner_type"
  end

  create_table "kanban_cards", force: :cascade do |t|
    t.integer "data_source_id"
    t.string "data_source_type"
    t.datetime "deleted_at"
    t.bigint "entity_id", null: false
    t.bigint "kanban_board_id", null: false
    t.bigint "kanban_column_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "title"
    t.string "info_field"
    t.text "notes"
    t.string "tags"
    t.integer "sequence"
    t.index ["entity_id"], name: "index_kanban_cards_on_entity_id"
    t.index ["kanban_board_id"], name: "index_kanban_cards_on_kanban_board_id"
    t.index ["kanban_column_id"], name: "index_kanban_cards_on_kanban_column_id"
    t.index ["sequence"], name: "index_kanban_cards_on_sequence"
  end

  create_table "kanban_columns", force: :cascade do |t|
    t.string "name"
    t.integer "sequence"
    t.datetime "deleted_at"
    t.bigint "entity_id", null: false
    t.bigint "kanban_board_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_kanban_columns_on_entity_id"
    t.index ["kanban_board_id"], name: "index_kanban_columns_on_kanban_board_id"
  end

  create_table "key_biz_metrics", force: :cascade do |t|
    t.string "name"
    t.string "metric_type"
    t.decimal "value", precision: 20, scale: 2, default: "0.0"
    t.string "display_value"
    t.string "notes"
    t.text "query"
    t.datetime "run_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "kpi_chart_settings", force: :cascade do |t|
    t.string "name", null: false
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "portfolio_company_id"
    t.json "config", null: false
    t.boolean "is_default", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_kpi_chart_settings_on_entity_id"
    t.index ["portfolio_company_id"], name: "index_kpi_chart_settings_on_portfolio_company_id"
    t.index ["user_id"], name: "index_kpi_chart_settings_on_user_id"
  end

  create_table "kpi_document_reads", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.string "file_key", limit: 500, null: false
    t.integer "notes_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_kpi_document_reads_on_document_id", unique: true
    t.index ["entity_id"], name: "index_kpi_document_reads_on_entity_id"
  end

  create_table "kpi_reports", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "form_type_id"
    t.date "as_of"
    t.text "notes"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.bigint "portfolio_company_id"
    t.string "tag_list", default: "Actual"
    t.bigint "owner_id"
    t.string "period", limit: 12, default: "Quarter"
    t.text "analysis"
    t.boolean "autofill_completed", default: false, null: false
    t.boolean "enable_portco_upload", default: false, null: false
    t.string "status", default: "shell_created", null: false
    t.datetime "submitted_at"
    t.datetime "link_sent_at"
    t.json "validation_result"
    t.datetime "validated_at"
    t.string "import_status", limit: 20
    t.datetime "fund_notified_at"
    t.datetime "completion_notified_at"
    t.date "due_on"
    t.datetime "reopened_at"
    t.index ["as_of"], name: "index_kpi_reports_on_as_of"
    t.index ["document_folder_id"], name: "index_kpi_reports_on_document_folder_id"
    t.index ["entity_id", "as_of"], name: "index_kpi_reports_on_entity_id_and_as_of"
    t.index ["entity_id"], name: "index_kpi_reports_on_entity_id"
    t.index ["form_type_id"], name: "index_kpi_reports_on_form_type_id"
    t.index ["owner_id"], name: "index_kpi_reports_on_owner_id"
    t.index ["portfolio_company_id", "as_of"], name: "index_kpi_reports_on_portfolio_company_id_and_as_of"
    t.index ["portfolio_company_id", "entity_id", "as_of", "period", "tag_list"], name: "index_kpi_reports_on_natural_key"
    t.index ["portfolio_company_id"], name: "index_kpi_reports_on_portfolio_company_id"
    t.index ["status"], name: "index_kpi_reports_on_status"
    t.index ["user_id"], name: "index_kpi_reports_on_user_id"
  end

  create_table "kpis", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "form_type_id"
    t.string "name", limit: 100
    t.decimal "value", precision: 20, scale: 6
    t.string "display_value", limit: 30
    t.string "notes"
    t.bigint "kpi_report_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.decimal "percentage_change", precision: 6, scale: 2, default: "0.0"
    t.bigint "portfolio_company_id"
    t.bigint "owner_id"
    t.string "source", limit: 100
    t.json "rag_status"
    t.decimal "common_size_value", precision: 6, scale: 2, default: "0.0"
    t.bigint "investor_kpi_mapping_id"
    t.string "status", default: "approved"
    t.bigint "approved_by_user_id"
    t.datetime "approved_at"
    t.decimal "original_value", precision: 20, scale: 6
    t.decimal "fx_rate_used", precision: 20, scale: 8
    t.index ["entity_id", "portfolio_company_id", "status", "name"], name: "index_kpis_on_entity_pc_status_name"
    t.index ["entity_id"], name: "index_kpis_on_entity_id"
    t.index ["form_type_id"], name: "index_kpis_on_form_type_id"
    t.index ["investor_kpi_mapping_id"], name: "index_kpis_on_investor_kpi_mapping_id"
    t.index ["kpi_report_id"], name: "index_kpis_on_kpi_report_id"
    t.index ["owner_id"], name: "index_kpis_on_owner_id"
    t.index ["portfolio_company_id", "name", "status"], name: "index_kpis_on_pc_name_status"
    t.index ["portfolio_company_id"], name: "index_kpis_on_portfolio_company_id"
    t.index ["status"], name: "index_kpis_on_status"
  end

  create_table "kra_connections", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "environment", limit: 10, default: "live", null: false
    t.string "status", limit: 20, default: "untested", null: false
    t.string "username", limit: 100, null: false
    t.string "pos_code", limit: 50, null: false
    t.text "password", null: false
    t.text "api_key", null: false
    t.text "aes_key", null: false
    t.text "token"
    t.datetime "token_expires_at"
    t.datetime "last_tested_at"
    t.string "last_test_message"
    t.date "setup_alerted_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "server_ip", limit: 45
    t.index ["entity_id"], name: "index_kra_connections_on_entity_id", unique: true
  end

  create_table "kyc_data", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_kyc_id"
    t.string "source"
    t.json "response"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "request_data"
    t.json "response_data"
    t.string "PAN", limit: 10
    t.string "name"
    t.string "external_identifier"
    t.datetime "birth_date"
    t.string "status", limit: 20
    t.string "phone", limit: 10
    t.integer "otp_resend_count", default: 0, null: false
    t.datetime "otp_sent_at"
    t.integer "api_version", default: 1, null: false
    t.date "registry_updated_on"
    t.date "registry_created_on"
    t.index ["entity_id"], name: "index_kyc_data_on_entity_id"
    t.index ["investor_kyc_id"], name: "index_kyc_data_on_investor_kyc_id"
  end

  create_table "loan_covenant_tests", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_covenant_id", null: false
    t.date "test_on", null: false
    t.boolean "current", default: true
    t.decimal "value", precision: 20, scale: 4
    t.decimal "limit_used", precision: 20, scale: 4
    t.decimal "warning_used", precision: 20, scale: 4
    t.string "result", limit: 10, null: false
    t.date "fix_by"
    t.date "waived_until"
    t.string "note", limit: 500
    t.bigint "document_id"
    t.bigint "kpi_report_id"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_loan_covenant_tests_on_document_id"
    t.index ["entity_id"], name: "index_loan_covenant_tests_on_entity_id"
    t.index ["kpi_report_id"], name: "index_loan_covenant_tests_on_kpi_report_id"
    t.index ["loan_covenant_id", "test_on", "current"], name: "idx_loan_covenant_tests_counting", unique: true
    t.index ["user_id"], name: "index_loan_covenant_tests_on_user_id"
  end

  create_table "loan_covenants", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.string "name", limit: 100, null: false
    t.string "plain_words", limit: 250
    t.string "kind", limit: 12, default: "figure", null: false
    t.string "compare", limit: 10
    t.decimal "limit_value", precision: 20, scale: 4
    t.decimal "warning_value", precision: 20, scale: 4
    t.string "unit", limit: 10
    t.json "limit_steps"
    t.string "frequency", limit: 12, null: false
    t.date "next_test_on"
    t.string "kpi_name", limit: 100
    t.string "kpi_period", limit: 12
    t.integer "cure_days"
    t.date "ended_on"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "next_test_on"], name: "index_loan_covenants_on_entity_id_and_next_test_on"
    t.index ["loan_id"], name: "index_loan_covenants_on_loan_id"
    t.index ["user_id"], name: "index_loan_covenants_on_user_id"
  end

  create_table "loan_credit_decisions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.string "open_key", limit: 45
    t.string "kind", limit: 15, null: false
    t.string "status", limit: 10, default: "suggested", null: false
    t.date "effective_on", null: false
    t.date "until_on"
    t.decimal "amount_cents", precision: 20, scale: 2
    t.decimal "before_cents", precision: 20, scale: 2
    t.decimal "principal_cents", precision: 20, scale: 2
    t.decimal "recovery_pct", precision: 5, scale: 2
    t.string "reason", limit: 1000
    t.string "cause", limit: 60
    t.string "decision_note", limit: 500
    t.bigint "loan_covenant_test_id"
    t.bigint "valuation_id"
    t.bigint "portfolio_investment_id"
    t.bigint "requested_by_id"
    t.bigint "decided_by_id"
    t.datetime "requested_at"
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "choice", limit: 10
    t.json "details"
    t.datetime "out_of_date_at"
    t.bigint "share_instrument_id"
    t.index ["decided_by_id"], name: "index_loan_credit_decisions_on_decided_by_id"
    t.index ["entity_id", "status"], name: "index_loan_credit_decisions_on_entity_id_and_status"
    t.index ["loan_covenant_test_id"], name: "index_loan_credit_decisions_on_loan_covenant_test_id"
    t.index ["loan_id", "kind", "status"], name: "index_loan_credit_decisions_on_loan_id_and_kind_and_status"
    t.index ["open_key"], name: "index_loan_credit_decisions_on_open_key", unique: true
    t.index ["portfolio_investment_id"], name: "index_loan_credit_decisions_on_portfolio_investment_id"
    t.index ["requested_by_id"], name: "index_loan_credit_decisions_on_requested_by_id"
    t.index ["share_instrument_id"], name: "index_loan_credit_decisions_on_share_instrument_id"
    t.index ["valuation_id"], name: "index_loan_credit_decisions_on_valuation_id"
  end

  create_table "loan_daily_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.date "run_on", null: false
    t.datetime "finished_at"
    t.datetime "summary_sent_at"
    t.json "failed_loan_ids"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "run_on"], name: "index_loan_daily_runs_on_entity_id_and_run_on", unique: true
  end

  create_table "loan_draws", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.date "drawn_on", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "client_token", limit: 36, null: false
    t.bigint "portfolio_investment_id"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "correction_reason", limit: 500
    t.index ["entity_id"], name: "index_loan_draws_on_entity_id"
    t.index ["loan_id", "client_token"], name: "index_loan_draws_on_loan_id_and_client_token", unique: true
    t.index ["loan_id", "drawn_on"], name: "index_loan_draws_on_loan_id_and_drawn_on"
    t.index ["portfolio_investment_id"], name: "index_loan_draws_on_portfolio_investment_id", unique: true
    t.index ["user_id"], name: "index_loan_draws_on_user_id"
  end

  create_table "loan_dues", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 10, default: "scheduled", null: false
    t.string "charge_type", limit: 20
    t.string "charge_reason", limit: 500
    t.string "cancel_reason", limit: 500
    t.date "charged_from"
    t.date "charged_to"
    t.string "client_token", limit: 36
    t.bigint "user_id"
    t.bigint "loan_terms_version_id"
    t.date "period_from", null: false
    t.date "due_on", null: false
    t.date "original_on", null: false
    t.decimal "interest_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "principal_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "fee_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "pik_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "original_total_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "settled_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "state", limit: 20, default: "open", null: false
    t.date "settled_on"
    t.boolean "estimated", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "non_cash_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.json "earned_from"
    t.index ["entity_id"], name: "index_loan_dues_on_entity_id"
    t.index ["fund_id", "state", "due_on"], name: "index_loan_dues_on_fund_id_and_state_and_due_on"
    t.index ["loan_id", "client_token"], name: "index_loan_dues_on_loan_id_and_client_token", unique: true
    t.index ["loan_id", "due_on"], name: "index_loan_dues_on_loan_id_and_due_on"
    t.index ["loan_terms_version_id"], name: "index_loan_dues_on_loan_terms_version_id"
    t.index ["user_id"], name: "index_loan_dues_on_user_id"
  end

  create_table "loan_period_closes", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.date "period_from", null: false
    t.date "period_to", null: false
    t.string "open_key", limit: 40
    t.string "status", limit: 20, default: "draft", null: false
    t.bigint "fund_ledger_journal_id"
    t.bigint "reversal_journal_id"
    t.bigint "submitted_by_id"
    t.datetime "submitted_at"
    t.bigint "closed_by_id"
    t.datetime "closed_at"
    t.string "rejection_reason", limit: 500
    t.bigint "reopen_requested_by_id"
    t.string "reopen_reason", limit: 500
    t.bigint "reopened_by_id"
    t.datetime "reopened_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["closed_by_id"], name: "index_loan_period_closes_on_closed_by_id"
    t.index ["entity_id"], name: "index_loan_period_closes_on_entity_id"
    t.index ["fund_id", "period_to"], name: "index_loan_period_closes_on_fund_id_and_period_to"
    t.index ["fund_ledger_journal_id"], name: "index_loan_period_closes_on_fund_ledger_journal_id"
    t.index ["open_key"], name: "index_loan_period_closes_on_open_key", unique: true
    t.index ["reopen_requested_by_id"], name: "index_loan_period_closes_on_reopen_requested_by_id"
    t.index ["reopened_by_id"], name: "index_loan_period_closes_on_reopened_by_id"
    t.index ["reversal_journal_id"], name: "index_loan_period_closes_on_reversal_journal_id"
    t.index ["submitted_by_id"], name: "index_loan_period_closes_on_submitted_by_id"
  end

  create_table "loan_period_figures", force: :cascade do |t|
    t.bigint "loan_period_close_id", null: false
    t.bigint "loan_id", null: false
    t.decimal "outstanding_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "fell_due_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "accrued_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "accrued_before_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "opening_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "received_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "income_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "discount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "unpaid_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "receivable_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "value_cents", precision: 20, scale: 2
    t.boolean "value_typed", default: false, null: false
    t.decimal "exchange_rate", precision: 20, scale: 8
    t.decimal "receivable_fund_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["loan_id"], name: "index_loan_period_figures_on_loan_id"
    t.index ["loan_period_close_id", "loan_id"], name: "idx_loan_period_figures_close_loan", unique: true
  end

  create_table "loan_receipt_matches", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_receipt_id", null: false
    t.bigint "loan_due_id", null: false
    t.decimal "fee_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "interest_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "principal_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_loan_receipt_matches_on_entity_id"
    t.index ["loan_due_id"], name: "index_loan_receipt_matches_on_loan_due_id"
    t.index ["loan_receipt_id"], name: "index_loan_receipt_matches_on_loan_receipt_id"
  end

  create_table "loan_receipts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.string "kind", limit: 10, default: "received", null: false
    t.date "received_on", null: false
    t.decimal "cash_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "tax_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "early_principal_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "on_account_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "excess_use", limit: 10
    t.decimal "exchange_rate", precision: 20, scale: 8
    t.string "reference", limit: 100
    t.string "client_token", limit: 36, null: false
    t.bigint "reversal_of_id"
    t.string "reversal_reason", limit: 500
    t.datetime "reversed_at"
    t.bigint "portfolio_cashflow_id"
    t.bigint "portfolio_investment_id"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "added_principal_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.bigint "loan_credit_decision_id"
    t.bigint "fund_ledger_journal_id"
    t.decimal "uplift_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.bigint "capital_distribution_id"
    t.index ["capital_distribution_id"], name: "index_loan_receipts_on_capital_distribution_id"
    t.index ["entity_id", "reference"], name: "index_loan_receipts_on_entity_id_and_reference"
    t.index ["entity_id"], name: "index_loan_receipts_on_entity_id"
    t.index ["fund_ledger_journal_id"], name: "index_loan_receipts_on_fund_ledger_journal_id"
    t.index ["loan_credit_decision_id"], name: "index_loan_receipts_on_loan_credit_decision_id"
    t.index ["loan_id", "client_token"], name: "index_loan_receipts_on_loan_id_and_client_token", unique: true
    t.index ["loan_id", "received_on"], name: "index_loan_receipts_on_loan_id_and_received_on"
    t.index ["portfolio_cashflow_id"], name: "index_loan_receipts_on_portfolio_cashflow_id"
    t.index ["portfolio_investment_id"], name: "index_loan_receipts_on_portfolio_investment_id"
    t.index ["reversal_of_id"], name: "index_loan_receipts_on_reversal_of_id", unique: true
    t.index ["user_id"], name: "index_loan_receipts_on_user_id"
  end

  create_table "loan_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.integer "non_accrual_days", default: 90, null: false
    t.string "close_frequency", limit: 10, default: "quarterly", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "interest_receivable_account_id"
    t.bigint "interest_income_account_id"
    t.bigint "tax_receivable_account_id"
    t.bigint "on_account_account_id"
    t.index ["entity_id"], name: "index_loan_settings_on_entity_id"
    t.index ["fund_id"], name: "index_loan_settings_on_fund_id", unique: true
  end

  create_table "loan_terms_drafts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_id", null: false
    t.bigint "user_id", null: false
    t.text "description", null: false
    t.bigint "source_document_id"
    t.string "status", limit: 10, default: "drafting", null: false
    t.integer "current_round_no", default: 0, null: false
    t.json "terms"
    t.json "sources"
    t.json "questions"
    t.json "known_figures"
    t.json "locked_paths"
    t.json "sent_context"
    t.string "failure_reason", limit: 120
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_loan_terms_drafts_on_entity_id"
    t.index ["loan_id"], name: "index_loan_terms_drafts_on_loan_id"
    t.index ["source_document_id"], name: "index_loan_terms_drafts_on_source_document_id"
    t.index ["user_id"], name: "index_loan_terms_drafts_on_user_id"
  end

  create_table "loan_terms_rounds", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "loan_terms_draft_id", null: false
    t.integer "round_no", null: false
    t.string "kind", limit: 12, null: false
    t.text "input"
    t.json "changes_offered"
    t.json "terms_before"
    t.string "status", limit: 10, default: "proposed", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_loan_terms_rounds_on_entity_id"
    t.index ["loan_terms_draft_id", "round_no"], name: "index_loan_terms_rounds_on_loan_terms_draft_id_and_round_no", unique: true
    t.index ["user_id"], name: "index_loan_terms_rounds_on_user_id"
  end

  create_table "loan_terms_versions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investment_instrument_id", null: false
    t.integer "version_no", default: 1, null: false
    t.string "status", limit: 12, default: "draft", null: false
    t.date "effective_from"
    t.integer "schema_version", default: 1, null: false
    t.json "terms", null: false
    t.json "schedule_snapshot"
    t.bigint "source_document_id"
    t.string "source_reference", limit: 250
    t.string "schedule_source", limit: 10, default: "built", null: false
    t.date "maturity_on"
    t.string "rate_type", limit: 10
    t.string "rating", limit: 20
    t.string "seniority", limit: 20
    t.string "security_note", limit: 250
    t.datetime "submitted_at"
    t.datetime "approved_at"
    t.bigint "approved_by_id"
    t.string "rejection_reason", limit: 500
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "loan_terms_draft_id"
    t.index ["approved_by_id"], name: "index_loan_terms_versions_on_approved_by_id"
    t.index ["entity_id"], name: "index_loan_terms_versions_on_entity_id"
    t.index ["investment_instrument_id", "status"], name: "idx_loan_terms_status"
    t.index ["investment_instrument_id", "version_no"], name: "idx_loan_terms_version_no", unique: true
    t.index ["loan_terms_draft_id"], name: "index_loan_terms_versions_on_loan_terms_draft_id"
    t.index ["maturity_on"], name: "index_loan_terms_versions_on_maturity_on"
    t.index ["source_document_id"], name: "index_loan_terms_versions_on_source_document_id"
  end

  create_table "loans", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "investment_instrument_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.bigint "aggregate_portfolio_investment_id"
    t.string "name", limit: 100, null: false
    t.string "borrower_name", limit: 100, null: false
    t.string "currency", limit: 5, null: false
    t.string "live_key", limit: 45
    t.string "status", limit: 15, default: "draft", null: false
    t.decimal "commitment_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "outstanding_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "overdue_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.date "oldest_unpaid_on"
    t.date "next_due_on"
    t.decimal "next_due_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "accrued_interest_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "on_account_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.bigint "document_folder_id"
    t.date "non_accrual_from"
    t.datetime "position_at"
    t.boolean "partly_modelled", default: false, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "credit_status", limit: 15, default: "performing", null: false
    t.index ["aggregate_portfolio_investment_id"], name: "index_loans_on_aggregate_portfolio_investment_id", unique: true
    t.index ["deleted_at"], name: "index_loans_on_deleted_at"
    t.index ["document_folder_id"], name: "index_loans_on_document_folder_id"
    t.index ["entity_id"], name: "index_loans_on_entity_id"
    t.index ["fund_id", "next_due_on"], name: "index_loans_on_fund_id_and_next_due_on"
    t.index ["fund_id", "oldest_unpaid_on"], name: "index_loans_on_fund_id_and_oldest_unpaid_on"
    t.index ["fund_id", "status"], name: "index_loans_on_fund_id_and_status"
    t.index ["investment_instrument_id"], name: "index_loans_on_investment_instrument_id"
    t.index ["live_key"], name: "index_loans_on_live_key", unique: true
    t.index ["portfolio_company_id"], name: "index_loans_on_portfolio_company_id"
  end

  create_table "market_data_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "kind", limit: 15, null: false
    t.string "provider", limit: 20, null: false
    t.date "run_date", null: false
    t.string "status", limit: 10, default: "running", null: false
    t.integer "loaded_count", default: 0, null: false
    t.json "missing"
    t.text "error_message"
    t.datetime "notified_at"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "kind", "provider", "run_date"], name: "idx_market_data_runs_unique", unique: true
    t.index ["entity_id"], name: "index_market_data_runs_on_entity_id"
  end

  create_table "market_data_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id"
    t.boolean "fx_feed_enabled", default: false, null: false
    t.json "fx_providers"
    t.boolean "price_feed_enabled", default: false, null: false
    t.json "price_providers"
    t.string "pivot_currency", limit: 5, default: "USD", null: false
    t.json "fund_defaults"
    t.integer "max_rate_age_days"
    t.integer "max_price_age_days"
    t.decimal "price_move_threshold_pct", precision: 5, scale: 2
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "index_market_data_settings_on_deleted_at"
    t.index ["entity_id", "fund_id"], name: "index_market_data_settings_on_entity_id_and_fund_id", unique: true
    t.index ["entity_id"], name: "index_market_data_settings_on_entity_id"
    t.index ["fund_id"], name: "index_market_data_settings_on_fund_id"
  end

  create_table "messages", force: :cascade do |t|
    t.string "role", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "chat_id", null: false
    t.boolean "cache_until_here", default: false, null: false
    t.string "finish_reason"
    t.json "citations"
    t.json "server_tool_calls"
    t.json "raw_content"
    t.json "raw_reasoning"
    t.string "cache_ttl"
    t.string "phase"
    t.text "continuation"
    t.index ["chat_id"], name: "index_messages_on_chat_id"
  end

  create_table "mobile_devices", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "devise_api_token_id"
    t.string "install_id", limit: 64, null: false
    t.string "platform", limit: 10, null: false
    t.string "name", limit: 100
    t.string "app_version", limit: 20
    t.string "region_code", limit: 10, null: false
    t.string "push_token"
    t.boolean "push_enabled", default: true, null: false
    t.string "push_status", limit: 20, default: "none", null: false
    t.datetime "last_used_at", null: false
    t.datetime "last_push_at"
    t.datetime "revoked_at"
    t.string "revoked_reason", limit: 30
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["devise_api_token_id"], name: "index_mobile_devices_on_devise_api_token_id"
    t.index ["push_token"], name: "index_mobile_devices_on_push_token", unique: true
    t.index ["user_id", "install_id"], name: "index_mobile_devices_on_user_id_and_install_id", unique: true
    t.index ["user_id", "revoked_at", "last_used_at"], name: "idx_mobile_devices_live"
  end

  create_table "mobile_push_deliveries", force: :cascade do |t|
    t.bigint "noticed_notification_id", null: false
    t.bigint "mobile_device_id", null: false
    t.string "status", limit: 10, default: "pending", null: false
    t.string "ticket_id", limit: 64
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["mobile_device_id", "created_at"], name: "idx_mobile_push_deliveries_device"
    t.index ["noticed_notification_id", "mobile_device_id"], name: "idx_mobile_push_deliveries_unique", unique: true
    t.index ["ticket_id"], name: "index_mobile_push_deliveries_on_ticket_id"
  end

  create_table "nda_acceptances", force: :cascade do |t|
    t.bigint "nda_config_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.string "status", limit: 20, null: false
    t.integer "nda_version", default: 1, null: false
    t.string "ip_address", limit: 45
    t.string "user_agent", limit: 500
    t.datetime "accepted_at"
    t.datetime "declined_at"
    t.datetime "created_at", null: false
    t.text "reason"
    t.index ["entity_id"], name: "idx_nda_acceptances_entity"
    t.index ["investor_id"], name: "idx_nda_acceptances_investor"
    t.index ["nda_config_id", "investor_id", "created_at"], name: "idx_nda_acceptances_gate_lookup"
    t.index ["user_id"], name: "idx_nda_acceptances_user"
  end

  create_table "nda_config_versions", force: :cascade do |t|
    t.bigint "nda_config_id", null: false
    t.integer "version", null: false
    t.text "nda_document_data", null: false
    t.boolean "resign_required", default: true, null: false
    t.bigint "uploaded_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["nda_config_id", "resign_required", "version"], name: "idx_nda_config_versions_resign_lookup"
    t.index ["nda_config_id", "version"], name: "idx_nda_config_versions_config_version", unique: true
    t.index ["nda_config_id"], name: "index_nda_config_versions_on_nda_config_id"
    t.index ["uploaded_by_id"], name: "index_nda_config_versions_on_uploaded_by_id"
  end

  create_table "nda_configs", force: :cascade do |t|
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "entity_id", null: false
    t.boolean "enabled", default: true, null: false
    t.text "nda_document_data"
    t.string "acceptance_method", limit: 20, default: "click_through", null: false
    t.string "validity_type", limit: 20, default: "until_revoked", null: false
    t.integer "validity_days"
    t.date "validity_date"
    t.string "contact_email"
    t.text "notification_emails"
    t.integer "version", default: 1, null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_nda_configs_on_created_by_id"
    t.index ["deleted_at"], name: "idx_nda_configs_deleted_at"
    t.index ["entity_id"], name: "index_nda_configs_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "idx_nda_configs_owner_uniq", unique: true
    t.index ["updated_by_id"], name: "index_nda_configs_on_updated_by_id"
  end

  create_table "nda_exemptions", force: :cascade do |t|
    t.bigint "nda_config_id", null: false
    t.bigint "user_id", null: false
    t.bigint "exempted_by_id", null: false
    t.string "reason", limit: 500
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exempted_by_id"], name: "fk_rails_5f97b1d2e6"
    t.index ["nda_config_id", "user_id"], name: "idx_nda_exemptions_config_user", unique: true
    t.index ["user_id"], name: "idx_nda_exemptions_user"
  end

  create_table "nda_expiry_reminders", force: :cascade do |t|
    t.bigint "nda_config_id", null: false
    t.bigint "investor_id", null: false
    t.date "expiry_date", null: false
    t.string "kind", limit: 20, null: false
    t.datetime "sent_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["investor_id"], name: "fk_nda_expiry_reminders_investor"
    t.index ["nda_config_id", "investor_id", "expiry_date", "kind"], name: "idx_nda_expiry_reminders_dedup", unique: true
    t.index ["nda_config_id"], name: "idx_nda_expiry_reminders_config"
  end

  create_table "nda_signatories", force: :cascade do |t|
    t.bigint "nda_config_id", null: false
    t.bigint "user_id", null: false
    t.bigint "tagged_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["nda_config_id", "user_id"], name: "idx_nda_signatories_config_user", unique: true
    t.index ["tagged_by_id"], name: "fk_rails_5f7e75e570"
    t.index ["user_id"], name: "idx_nda_signatories_user"
  end

  create_table "notes", force: :cascade do |t|
    t.text "details"
    t.integer "entity_id"
    t.integer "user_id"
    t.integer "investor_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.date "on"
    t.string "tags", limit: 100
    t.string "owner_type", default: "Investor"
    t.bigint "owner_id"
    t.bigint "touch_point_id"
    t.index ["deleted_at"], name: "index_notes_on_deleted_at"
    t.index ["entity_id"], name: "index_notes_on_entity_id"
    t.index ["investor_id"], name: "index_notes_on_investor_id"
    t.index ["owner_type", "owner_id"], name: "index_notes_on_owner"
    t.index ["touch_point_id"], name: "index_notes_on_touch_point_id"
    t.index ["user_id"], name: "index_notes_on_user_id"
  end

  create_table "noticed_events", force: :cascade do |t|
    t.string "type"
    t.string "record_type"
    t.bigint "record_id"
    t.json "params"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "notifications_count"
    t.virtual "entity_id", type: :bigint, as: "json_extract(`params`,'$.entity_id')"
    t.index ["entity_id"], name: "index_noticed_events_on_entity_id"
    t.index ["record_type", "record_id"], name: "index_noticed_events_on_record"
  end

  create_table "noticed_notifications", force: :cascade do |t|
    t.string "type"
    t.bigint "event_id", null: false
    t.string "recipient_type", null: false
    t.bigint "recipient_id", null: false
    t.datetime "read_at", precision: nil
    t.datetime "seen_at", precision: nil
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "email_sent", default: false
    t.json "email"
    t.boolean "whatsapp_sent", default: false
    t.text "whatsapp"
    t.string "subject"
    t.string "tracking_id"
    t.bigint "entity_id"
    t.datetime "bounced_at"
    t.string "bounce_type"
    t.string "bounce_subtype"
    t.datetime "complained_at"
    t.string "complaint_feedback_type"
    t.string "skip_reason"
    t.datetime "skip_reported_at"
    t.index ["entity_id"], name: "index_noticed_notifications_on_entity_id"
    t.index ["event_id"], name: "index_noticed_notifications_on_event_id"
    t.index ["recipient_type", "recipient_id"], name: "index_noticed_notifications_on_recipient"
    t.index ["skip_reason", "skip_reported_at"], name: "idx_on_skip_reason_skip_reported_at_d6fdbc6bb6"
    t.index ["tracking_id"], name: "index_noticed_notifications_on_tracking_id", unique: true
  end

  create_table "notifications", force: :cascade do |t|
    t.string "recipient_type", null: false
    t.bigint "recipient_id", null: false
    t.string "type", null: false
    t.json "params"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "entity_id", null: false
    t.boolean "email_sent", default: false
    t.text "email"
    t.boolean "whatsapp_sent", default: false
    t.text "whatsapp"
    t.index ["entity_id"], name: "index_notifications_on_entity_id"
    t.index ["read_at"], name: "index_notifications_on_read_at"
    t.index ["recipient_type", "recipient_id"], name: "index_notifications_on_recipient"
  end

  create_table "nudges", force: :cascade do |t|
    t.text "to"
    t.text "subject"
    t.text "msg_body"
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.string "item_type"
    t.bigint "item_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "cc"
    t.text "bcc"
    t.index ["entity_id"], name: "index_nudges_on_entity_id"
    t.index ["item_type", "item_id"], name: "index_nudges_on_item"
    t.index ["user_id"], name: "index_nudges_on_user_id"
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.bigint "resource_owner_id", null: false
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.bigint "resource_owner_id"
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.string "refresh_token"
    t.integer "expires_in"
    t.string "scopes"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "previous_refresh_token", default: "", null: false
    t.bigint "entity_id"
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["entity_id"], name: "index_oauth_access_tokens_on_entity_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.string "name", null: false
    t.string "uid", null: false
    t.string "secret", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.boolean "confidential", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
  end

  create_table "oauth_openid_requests", force: :cascade do |t|
    t.bigint "access_grant_id", null: false
    t.string "nonce", null: false
    t.index ["access_grant_id"], name: "index_oauth_openid_requests_on_access_grant_id"
  end

  create_table "obligation_fulfillments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "side_letter_obligation_id", null: false
    t.date "fulfilled_at", null: false
    t.bigint "fulfilled_by_id"
    t.text "fulfillment_method"
    t.string "period_covered", limit: 40
    t.bigint "document_id"
    t.bigint "task_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_obligation_fulfillments_on_entity_id"
    t.index ["side_letter_obligation_id"], name: "index_obligation_fulfillments_on_side_letter_obligation_id"
    t.index ["task_id"], name: "index_obligation_fulfillments_on_task_id"
  end

  create_table "obligation_reminders", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "side_letter_obligation_id", null: false
    t.string "kind", limit: 10, null: false
    t.date "due_date"
    t.bigint "task_id"
    t.bigint "recipient_user_id"
    t.datetime "sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_obligation_reminders_on_entity_id"
    t.index ["side_letter_obligation_id", "kind", "due_date"], name: "idx_obligation_reminders_dedup"
    t.index ["side_letter_obligation_id"], name: "index_obligation_reminders_on_side_letter_obligation_id"
  end

  create_table "offers", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "secondary_sale_id", null: false
    t.integer "quantity", default: 0
    t.decimal "percentage", precision: 10, default: "0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "holding_id"
    t.boolean "approved", default: false
    t.integer "granted_by_user_id"
    t.bigint "investor_id", null: false
    t.string "offer_type", limit: 15
    t.string "PAN", limit: 15
    t.text "address"
    t.string "bank_account_number", limit: 40
    t.string "bank_name", limit: 50
    t.text "bank_routing_info"
    t.string "buyer_confirmation", limit: 10
    t.text "buyer_notes"
    t.bigint "buyer_id"
    t.decimal "final_price", precision: 10, scale: 2, default: "0.0"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "allocation_quantity", default: 0
    t.decimal "allocation_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "allocation_percentage", precision: 5, scale: 2, default: "0.0"
    t.string "acquirer_name"
    t.boolean "verified", default: false
    t.text "comments"
    t.boolean "final_agreement", default: false
    t.bigint "interest_id"
    t.bigint "form_type_id"
    t.text "signature_data"
    t.text "spa_data"
    t.text "id_proof_data"
    t.text "address_proof_data"
    t.text "docs_uploaded_check"
    t.boolean "auto_match", default: true
    t.text "pan_card_data"
    t.boolean "pan_verified", default: false
    t.text "pan_verification_response"
    t.string "pan_verification_status"
    t.string "ifsc_code", limit: 20
    t.boolean "bank_verified", default: false
    t.text "bank_verification_response"
    t.string "bank_verification_status"
    t.string "full_name", limit: 100
    t.string "demat", limit: 20
    t.string "city", limit: 20
    t.bigint "final_agreement_user_id"
    t.string "custom_matching_vals"
    t.boolean "esign_completed", default: false
    t.datetime "deleted_at"
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.string "seller_signatory_emails"
    t.decimal "price", precision: 20, scale: 2, default: "0.0"
    t.boolean "completed", default: false
    t.index ["buyer_id"], name: "index_offers_on_buyer_id"
    t.index ["custom_matching_vals"], name: "index_offers_on_custom_matching_vals"
    t.index ["deleted_at"], name: "index_offers_on_deleted_at"
    t.index ["document_folder_id"], name: "index_offers_on_document_folder_id"
    t.index ["entity_id"], name: "index_offers_on_entity_id"
    t.index ["final_agreement_user_id"], name: "index_offers_on_final_agreement_user_id"
    t.index ["form_type_id"], name: "index_offers_on_form_type_id"
    t.index ["interest_id"], name: "index_offers_on_interest_id"
    t.index ["investor_id"], name: "index_offers_on_investor_id"
    t.index ["secondary_sale_id"], name: "index_offers_on_secondary_sale_id"
    t.index ["user_id"], name: "index_offers_on_user_id"
  end

  create_table "otp_deliveries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "channel", default: "sms", null: false
    t.string "to_number_digest", limit: 64, null: false
    t.string "to_number_last4", limit: 4
    t.string "provider_message_id"
    t.string "status", null: false
    t.string "error_code"
    t.integer "segments"
    t.string "purpose", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider_message_id"], name: "index_otp_deliveries_on_provider_message_id"
    t.index ["to_number_digest", "created_at"], name: "index_otp_deliveries_on_to_number_digest_and_created_at"
    t.index ["user_id", "created_at"], name: "index_otp_deliveries_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_otp_deliveries_on_user_id"
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.decimal "amount", precision: 10, scale: 2, default: "0.0", null: false
    t.string "plan", limit: 30
    t.decimal "discount", precision: 10, scale: 2, default: "0.0"
    t.string "reference_number"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_payments_on_deleted_at"
    t.index ["entity_id"], name: "index_payments_on_entity_id"
    t.index ["user_id"], name: "index_payments_on_user_id"
  end

  create_table "payout_batch_items", force: :cascade do |t|
    t.bigint "payout_batch_id", null: false
    t.bigint "capital_distribution_payment_id", null: false
    t.bigint "investor_kyc_id"
    t.string "investor_name", null: false
    t.string "routing_number", limit: 20
    t.string "account_last4", limit: 4
    t.decimal "amount_cents", precision: 20, scale: 2, null: false
    t.string "sec_code", limit: 3
    t.datetime "created_at", null: false
    t.index ["capital_distribution_payment_id"], name: "index_payout_batch_items_on_capital_distribution_payment_id"
    t.index ["payout_batch_id"], name: "index_payout_batch_items_on_payout_batch_id"
  end

  create_table "payout_batches", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_distribution_id", null: false
    t.integer "number", null: false
    t.string "kind", limit: 20, null: false
    t.string "status", limit: 20, default: "open", null: false
    t.date "effective_date", null: false
    t.integer "payments_count", default: 0, null: false
    t.decimal "total_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.string "currency", limit: 3, null: false
    t.text "file_data", null: false
    t.string "file_name", null: false
    t.integer "format_version"
    t.bigint "created_by_id", null: false
    t.bigint "cancelled_by_id"
    t.datetime "cancelled_at"
    t.string "cancel_reason", limit: 500
    t.datetime "approvers_notified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_distribution_id", "number"], name: "index_payout_batches_on_capital_distribution_id_and_number", unique: true
    t.index ["entity_id"], name: "index_payout_batches_on_entity_id"
    t.index ["fund_id"], name: "index_payout_batches_on_fund_id"
  end

  create_table "payout_file_formats", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "status", limit: 20, default: "awaiting", null: false
    t.string "bank_routing_number", limit: 9
    t.string "bank_name", limit: 23
    t.string "company_id", limit: 10
    t.string "company_name", limit: 16
    t.string "entry_description", limit: 10, default: "DISTRIB"
    t.string "routing_source", limit: 100
    t.json "account_type_map"
    t.boolean "offset_debit", default: false, null: false
    t.string "offset_account_number"
    t.text "template_data"
    t.integer "header_row", default: 1, null: false
    t.json "column_mappings"
    t.bigint "changed_by_id"
    t.datetime "changed_at"
    t.bigint "confirmed_by_id"
    t.datetime "confirmed_at"
    t.boolean "only_approver", default: false, null: false
    t.datetime "approvers_notified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_payout_file_formats_on_entity_id"
    t.index ["fund_id"], name: "index_payout_file_formats_on_fund_id", unique: true
  end

  create_table "permissions", force: :cascade do |t|
    t.bigint "user_id"
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.string "email"
    t.integer "permissions"
    t.bigint "entity_id", null: false
    t.bigint "granted_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role", limit: 20
    t.index ["entity_id"], name: "index_permissions_on_entity_id"
    t.index ["granted_by_id"], name: "index_permissions_on_granted_by_id"
    t.index ["owner_type", "owner_id"], name: "index_permissions_on_owner"
    t.index ["user_id"], name: "index_permissions_on_user_id"
  end

  create_table "phone_change_requests", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "requested_by_id", null: false
    t.string "new_call_code", limit: 3, null: false
    t.string "new_phone", limit: 100, null: false
    t.string "code_digest", limit: 64
    t.datetime "expires_at", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "verified_at"
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["requested_by_id"], name: "index_phone_change_requests_on_requested_by_id"
    t.index ["user_id", "created_at"], name: "index_phone_change_requests_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_phone_change_requests_on_user_id"
  end

  create_table "portfolio_attributions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "sold_pi_id", null: false
    t.bigint "bought_pi_id", null: false
    t.decimal "quantity", precision: 24, scale: 8, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "cost_of_sold_cents", precision: 20, scale: 2, default: "0.0"
    t.datetime "deleted_at"
    t.date "investment_date"
    t.decimal "sale_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "gain_cents", precision: 20, scale: 2, default: "0.0"
    t.index ["bought_pi_id", "deleted_at", "sold_pi_id", "quantity"], name: "idx_pa_bought_deleted_sold_qty"
    t.index ["bought_pi_id", "deleted_at", "sold_pi_id"], name: "idx_portfolio_attributions_bought_sold_deleted"
    t.index ["bought_pi_id"], name: "index_portfolio_attributions_on_bought_pi_id"
    t.index ["deleted_at"], name: "index_portfolio_attributions_on_deleted_at"
    t.index ["entity_id"], name: "index_portfolio_attributions_on_entity_id"
    t.index ["fund_id"], name: "index_portfolio_attributions_on_fund_id"
    t.index ["sold_pi_id"], name: "index_portfolio_attributions_on_sold_pi_id"
  end

  create_table "portfolio_cashflows", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.bigint "aggregate_portfolio_investment_id", null: false
    t.date "payment_date"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "import_upload_id"
    t.string "tag", limit: 100, default: ""
    t.string "instrument"
    t.bigint "investment_instrument_id", null: false
    t.bigint "form_type_id"
    t.json "json_fields"
    t.bigint "document_folder_id"
    t.index ["aggregate_portfolio_investment_id"], name: "index_portfolio_cashflows_on_aggregate_portfolio_investment_id"
    t.index ["document_folder_id"], name: "index_portfolio_cashflows_on_document_folder_id"
    t.index ["entity_id"], name: "index_portfolio_cashflows_on_entity_id"
    t.index ["form_type_id"], name: "index_portfolio_cashflows_on_form_type_id"
    t.index ["fund_id"], name: "index_portfolio_cashflows_on_fund_id"
    t.index ["investment_instrument_id"], name: "index_portfolio_cashflows_on_investment_instrument_id"
    t.index ["payment_date"], name: "index_portfolio_cashflows_on_payment_date"
    t.index ["portfolio_company_id"], name: "index_portfolio_cashflows_on_portfolio_company_id"
  end

  create_table "portfolio_investments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "form_type_id"
    t.bigint "portfolio_company_id", null: false
    t.string "portfolio_company_name", limit: 100
    t.date "investment_date"
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "quantity", precision: 24, scale: 8, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "document_folder_id"
    t.bigint "aggregate_portfolio_investment_id", null: false
    t.decimal "sold_quantity", precision: 24, scale: 8, default: "0.0"
    t.decimal "net_quantity", precision: 24, scale: 8, default: "0.0"
    t.decimal "cost_of_sold_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "gain_cents", precision: 20, scale: 2, default: "0.0"
    t.string "folio_id", limit: 40
    t.bigint "capital_commitment_id"
    t.string "category", limit: 10
    t.string "sub_category", limit: 100
    t.string "sector", limit: 100
    t.boolean "startup", default: true
    t.string "investment_domicile", limit: 10, default: "Domestic"
    t.datetime "deleted_at"
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.bigint "investment_instrument_id"
    t.decimal "quantity_as_of_date", precision: 10, default: "0"
    t.decimal "base_amount_cents", precision: 20, scale: 2
    t.bigint "exchange_rate_id"
    t.decimal "transfer_quantity", precision: 20, scale: 2, default: "0.0"
    t.decimal "transfer_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "net_amount_cents", precision: 20, scale: 2
    t.decimal "net_bought_amount_cents", precision: 20, scale: 2
    t.decimal "net_bought_quantity", precision: 20, scale: 2
    t.decimal "cost_of_remaining_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "unrealized_gain_cents", precision: 20, scale: 2, default: "0.0"
    t.boolean "compliant", default: false
    t.decimal "ex_expenses_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "ex_expenses_base_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.date "conversion_date"
    t.date "snapshot_date"
    t.boolean "snapshot", default: false
    t.bigint "orignal_id"
    t.decimal "instrument_currency_fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "instrument_currency_cost_of_remaining_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "instrument_currency_unrealized_gain_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "ref_id", default: 0, null: false
    t.bigint "capital_distribution_id"
    t.json "excused_folio_ids", null: false
    t.boolean "proforma", default: false, null: false
    t.decimal "tracking_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "tracking_fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.bigint "valuation_id"
    t.decimal "entity_currency_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "entity_currency_fmv_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "unrealized_price_effect_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.decimal "realized_price_effect_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.date "fmv_as_of"
    t.bigint "fmv_exchange_rate_id"
    t.decimal "fmv_exchange_rate", precision: 20, scale: 8
    t.index ["aggregate_portfolio_investment_id"], name: "index_portfolio_investments_on_aggregate_portfolio_investment_id"
    t.index ["capital_commitment_id"], name: "index_portfolio_investments_on_capital_commitment_id"
    t.index ["capital_distribution_id"], name: "index_portfolio_investments_on_capital_distribution_id"
    t.index ["conversion_date"], name: "index_portfolio_investments_on_conversion_date"
    t.index ["deleted_at"], name: "index_portfolio_investments_on_deleted_at"
    t.index ["document_folder_id"], name: "index_portfolio_investments_on_document_folder_id"
    t.index ["entity_id"], name: "index_portfolio_investments_on_entity_id"
    t.index ["exchange_rate_id"], name: "index_portfolio_investments_on_exchange_rate_id"
    t.index ["form_type_id"], name: "index_portfolio_investments_on_form_type_id"
    t.index ["fund_id"], name: "index_portfolio_investments_on_fund_id"
    t.index ["id", "investment_date"], name: "idx_portfolio_investments_id_date"
    t.index ["investment_date"], name: "index_portfolio_investments_on_investment_date"
    t.index ["investment_instrument_id"], name: "index_portfolio_investments_on_investment_instrument_id"
    t.index ["portfolio_company_id", "id"], name: "idx_pi_company_id_id"
    t.index ["portfolio_company_id"], name: "index_portfolio_investments_on_portfolio_company_id"
    t.index ["snapshot_date"], name: "index_portfolio_investments_on_snapshot_date"
    t.index ["valuation_id"], name: "index_portfolio_investments_on_valuation_id"
  end

  create_table "portfolio_report_drafts", force: :cascade do |t|
    t.bigint "portfolio_company_id", null: false
    t.bigint "portfolio_report_id", null: false
    t.bigint "portfolio_report_template_id", null: false
    t.bigint "user_id", null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.string "kpi_period_type", null: false
    t.string "kpi_tag", null: false
    t.integer "n_periods", default: 6, null: false
    t.json "selected_kpi_mapping_ids"
    t.json "kpi_table_data"
    t.json "section_data"
    t.string "status", default: "configuring", null: false
    t.bigint "generated_document_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["generated_document_id"], name: "index_portfolio_report_drafts_on_generated_document_id"
    t.index ["portfolio_company_id"], name: "index_portfolio_report_drafts_on_portfolio_company_id"
    t.index ["portfolio_report_id"], name: "index_portfolio_report_drafts_on_portfolio_report_id"
    t.index ["portfolio_report_template_id"], name: "index_portfolio_report_drafts_on_portfolio_report_template_id"
    t.index ["status"], name: "index_portfolio_report_drafts_on_status"
    t.index ["user_id"], name: "index_portfolio_report_drafts_on_user_id"
  end

  create_table "portfolio_report_extracts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "portfolio_report_id", null: false
    t.bigint "portfolio_report_section_id"
    t.bigint "portfolio_company_id", null: false
    t.date "start_date"
    t.date "end_date"
    t.json "data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.json "source_document_ids"
    t.index ["deleted_at"], name: "index_portfolio_report_extracts_on_deleted_at"
    t.index ["entity_id"], name: "index_portfolio_report_extracts_on_entity_id"
    t.index ["portfolio_company_id"], name: "index_portfolio_report_extracts_on_portfolio_company_id"
    t.index ["portfolio_report_id"], name: "index_portfolio_report_extracts_on_portfolio_report_id"
    t.index ["portfolio_report_section_id"], name: "index_portfolio_report_extracts_on_portfolio_report_section_id"
  end

  create_table "portfolio_report_sections", force: :cascade do |t|
    t.bigint "portfolio_report_id", null: false
    t.string "name", limit: 50
    t.text "data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "tags", limit: 100
    t.string "icon", limit: 50
    t.index ["portfolio_report_id"], name: "index_portfolio_report_sections_on_portfolio_report_id"
  end

  create_table "portfolio_report_templates", force: :cascade do |t|
    t.bigint "portfolio_report_id", null: false
    t.string "name", null: false
    t.string "output_format", null: false
    t.json "branding"
    t.json "section_order"
    t.json "kpi_layout"
    t.bigint "style_document_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "auto_generate_enabled", default: false, null: false
    t.string "auto_generate_frequency"
    t.integer "auto_generate_day", default: 1
    t.datetime "auto_generate_last_run_at"
    t.index ["portfolio_report_id"], name: "index_portfolio_report_templates_on_portfolio_report_id"
    t.index ["style_document_id"], name: "index_portfolio_report_templates_on_style_document_id"
  end

  create_table "portfolio_reports", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "name"
    t.string "tags", limit: 100
    t.boolean "include_kpi", default: false
    t.boolean "include_portfolio_investments", default: false
    t.json "sections"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "document_folder_id"
    t.boolean "consolidated", default: false, null: false
    t.index ["document_folder_id"], name: "index_portfolio_reports_on_document_folder_id"
    t.index ["entity_id"], name: "index_portfolio_reports_on_entity_id"
  end

  create_table "portfolio_scenarios", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "name", limit: 100
    t.bigint "user_id", null: false
    t.text "calculations"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_portfolio_scenarios_on_entity_id"
    t.index ["fund_id"], name: "index_portfolio_scenarios_on_fund_id"
    t.index ["user_id"], name: "index_portfolio_scenarios_on_user_id"
  end

  create_table "quick_link_steps", force: :cascade do |t|
    t.string "name"
    t.text "link"
    t.text "description"
    t.bigint "quick_link_id", null: false
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["quick_link_id"], name: "index_quick_link_steps_on_quick_link_id"
  end

  create_table "quick_links", force: :cascade do |t|
    t.string "name"
    t.text "description"
    t.string "tags"
    t.bigint "entity_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_quick_links_on_entity_id"
  end

  create_table "ratio_formulas", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "level"
    t.string "action"
    t.json "account_entry_names"
    t.string "period"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "import_upload_id"
    t.string "ratio"
    t.string "label", limit: 30
    t.string "entry_type", limit: 60
    t.boolean "cumulative", default: false
    t.string "parent_type"
    t.boolean "skip_portfolio_fmv", default: false, null: false
    t.index ["deleted_at"], name: "index_ratio_formulas_on_deleted_at"
    t.index ["entity_id"], name: "index_ratio_formulas_on_entity_id"
    t.index ["fund_id"], name: "index_ratio_formulas_on_fund_id"
    t.index ["import_upload_id"], name: "index_ratio_formulas_on_import_upload_id"
  end

  create_table "record_email_addresses", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "owner_type", limit: 40, null: false
    t.bigint "owner_id", null: false
    t.string "local_part", limit: 60, null: false
    t.datetime "retired_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_record_email_addresses_on_entity_id"
    t.index ["local_part"], name: "index_record_email_addresses_on_local_part", unique: true
    t.index ["owner_type", "owner_id"], name: "index_record_email_addresses_on_owner"
  end

  create_table "reminders", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.boolean "sent", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "note"
    t.date "due_date"
    t.string "email"
    t.index ["entity_id"], name: "index_reminders_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_reminders_on_owner"
  end

  create_table "report_insights", force: :cascade do |t|
    t.bigint "report_id", null: false
    t.bigint "entity_id", null: false
    t.string "status"
    t.text "ai_response"
    t.text "status_message"
    t.text "prompt_used"
    t.text "notes"
    t.json "charts_spec"
    t.integer "record_count"
    t.datetime "triggered_at"
    t.string "trigger_type"
    t.bigint "triggered_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "summary"
    t.index ["entity_id"], name: "index_report_insights_on_entity_id"
    t.index ["report_id"], name: "index_report_insights_on_report_id"
  end

  create_table "report_schedules", force: :cascade do |t|
    t.bigint "report_id", null: false
    t.string "frequency", null: false
    t.text "recipients", null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "last_run_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "next_run_at"
    t.integer "run_on_day"
    t.time "run_at_time", default: "2000-01-01 09:00:00", null: false
    t.string "timezone", limit: 50, default: "UTC", null: false
    t.index ["next_run_at", "enabled"], name: "idx_report_schedules_polling"
    t.index ["report_id"], name: "index_report_schedules_on_report_id"
  end

  create_table "reports", force: :cascade do |t|
    t.bigint "entity_id"
    t.bigint "user_id", null: false
    t.string "name"
    t.string "category", limit: 30
    t.text "description"
    t.text "url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "tag_list"
    t.string "curr_role", limit: 10, default: "employee"
    t.string "model"
    t.text "metadata"
    t.json "template"
    t.text "template_xls_data"
    t.text "ai_prompt"
    t.boolean "send_notification", default: false
    t.string "notification_recipients"
    t.string "notification_ccs"
    t.integer "notification_start_after", default: 0
    t.string "notification_start_unit", default: "days"
    t.integer "notification_repeat_interval", default: 1
    t.string "notification_repeat_unit", default: "days"
    t.datetime "notify_next_run_at"
    t.datetime "notify_last_run_at"
    t.boolean "report_builder", default: false, null: false
    t.boolean "is_view", default: false, null: false
    t.string "view_target"
    t.boolean "shared", default: false, null: false
    t.datetime "last_run_at"
    t.index ["entity_id"], name: "index_reports_on_entity_id"
    t.index ["user_id"], name: "index_reports_on_user_id"
  end

  create_table "rm_mappings", force: :cascade do |t|
    t.bigint "rm_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "rm_entity_id", null: false
    t.integer "permissions", default: 0
    t.boolean "approved", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_rm_mappings_on_entity_id"
    t.index ["investor_id"], name: "index_rm_mappings_on_investor_id"
    t.index ["rm_entity_id"], name: "index_rm_mappings_on_rm_entity_id"
    t.index ["rm_id"], name: "index_rm_mappings_on_rm_id"
  end

  create_table "roles", force: :cascade do |t|
    t.string "name"
    t.string "resource_type"
    t.bigint "resource_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_roles_on_deleted_at"
    t.index ["name", "resource_type", "resource_id"], name: "index_roles_on_name_and_resource_type_and_resource_id"
    t.index ["name"], name: "index_roles_on_name"
    t.index ["resource_type", "resource_id"], name: "index_roles_on_resource"
  end

  create_table "ruby_llm_batches", force: :cascade do |t|
    t.string "provider_batch_id", null: false
    t.string "provider", null: false
    t.string "status", null: false
    t.string "raw_status"
    t.boolean "completed", default: false, null: false
    t.string "chat_type"
    t.string "batch_protocol"
    t.json "chat_ids"
    t.json "request_counts"
    t.json "reported_cost"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider", "provider_batch_id"], name: "index_ruby_llm_batches_on_provider_and_provider_batch_id", unique: true
    t.index ["status"], name: "index_ruby_llm_batches_on_status"
  end

  create_table "ruby_llm_chat_files", force: :cascade do |t|
    t.string "chat_type", null: false
    t.bigint "chat_id", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "path", null: false
    t.string "content_type"
    t.bigint "byte_size"
    t.string "digest"
    t.text "text"
    t.string "read_digest"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chat_type", "chat_id", "path"], name: "index_ruby_llm_chat_files_on_chat_type_and_chat_id_and_path"
    t.index ["owner_type", "owner_id"], name: "index_ruby_llm_chat_files_on_owner_type_and_owner_id"
  end

  create_table "ruby_llm_mcp_credentials", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "key", null: false
    t.text "data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_ruby_llm_mcp_credentials_on_key", unique: true
    t.index ["owner_type", "owner_id"], name: "index_ruby_llm_mcp_credentials_on_owner"
  end

  create_table "ruby_llm_models", force: :cascade do |t|
    t.string "model_id", null: false
    t.string "name", null: false
    t.string "provider", null: false
    t.string "family"
    t.datetime "model_created_at"
    t.integer "context_window"
    t.integer "max_output_tokens"
    t.date "knowledge_cutoff"
    t.json "modalities"
    t.json "capabilities"
    t.json "pricing"
    t.json "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "unlisted_at"
    t.index ["family"], name: "index_ruby_llm_models_on_family"
    t.index ["provider", "model_id"], name: "index_ruby_llm_models_on_provider_and_model_id", unique: true
    t.index ["provider"], name: "index_ruby_llm_models_on_provider"
  end

  create_table "ruby_llm_provider_files", force: :cascade do |t|
    t.string "blob_key", null: false
    t.string "provider", null: false
    t.string "account", null: false
    t.text "file_id", null: false
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["blob_key", "provider", "account"], name: "index_ruby_llm_provider_files_uniqueness", unique: true
  end

  create_table "ruby_llm_queued_messages", force: :cascade do |t|
    t.string "chat_type", null: false
    t.bigint "chat_id", null: false
    t.string "sender_type"
    t.bigint "sender_id"
    t.text "content"
    t.boolean "steer", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chat_type", "chat_id"], name: "index_ruby_llm_queued_messages_on_chat_type_and_chat_id"
    t.index ["sender_type", "sender_id"], name: "index_ruby_llm_queued_messages_on_sender_type_and_sender_id"
  end

  create_table "ruby_llm_tool_calls", force: :cascade do |t|
    t.string "tool_call_id", null: false
    t.string "name", null: false
    t.json "arguments"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "message_id", null: false
    t.text "thought_signature"
    t.string "message_type", null: false
    t.string "result_type"
    t.bigint "result_id"
    t.string "approval"
    t.boolean "remote", default: false, null: false
    t.json "mcp_state"
    t.json "mcp_result"
    t.string "provider_call_id"
    t.string "namespace"
    t.datetime "claimed_until"
    t.index ["message_type", "message_id"], name: "index_ruby_llm_tool_calls_on_message_type_and_message_id"
    t.index ["name"], name: "index_ruby_llm_tool_calls_on_name"
    t.index ["result_type", "result_id"], name: "index_ruby_llm_tool_calls_on_result_type_and_result_id"
    t.index ["tool_call_id"], name: "index_ruby_llm_tool_calls_on_tool_call_id", unique: true
  end

  create_table "ruby_llm_usages", force: :cascade do |t|
    t.string "chat_type"
    t.bigint "chat_id"
    t.string "message_type"
    t.bigint "message_id"
    t.string "operation", null: false
    t.string "provider", null: false
    t.string "model", null: false
    t.string "status", null: false
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.integer "cache_read_tokens"
    t.integer "cache_write_tokens"
    t.integer "thinking_tokens"
    t.decimal "input_cost", precision: 16, scale: 10
    t.decimal "output_cost", precision: 16, scale: 10
    t.decimal "cache_read_cost", precision: 16, scale: 10
    t.decimal "cache_write_cost", precision: 16, scale: 10
    t.decimal "thinking_cost", precision: 16, scale: 10
    t.decimal "total_cost", precision: 16, scale: 10
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "server_tool_use"
    t.string "owner_type"
    t.bigint "owner_id"
    t.bigint "entity_id"
    t.string "api_key_fingerprint", limit: 12
    t.string "workflow_id"
    t.string "workflow_name"
    t.string "workflow_step_id"
    t.string "workflow_step_name"
    t.integer "characters"
    t.decimal "audio_seconds", precision: 16, scale: 6
    t.integer "search_units"
    t.decimal "characters_cost", precision: 16, scale: 10
    t.decimal "audio_seconds_cost", precision: 16, scale: 10
    t.decimal "search_units_cost", precision: 16, scale: 10
    t.index ["chat_type", "chat_id"], name: "index_ruby_llm_usages_on_chat_type_and_chat_id"
    t.index ["entity_id"], name: "index_ruby_llm_usages_on_entity_id"
    t.index ["message_type", "message_id"], name: "index_ruby_llm_usages_on_message_type_and_message_id"
    t.index ["owner_type", "owner_id"], name: "index_ruby_llm_usages_on_owner"
    t.index ["status"], name: "index_ruby_llm_usages_on_status"
    t.index ["workflow_id"], name: "index_ruby_llm_usages_on_workflow_id"
    t.check_constraint "operation in ('chat','embedding','moderation','image','speech','transcription','ocr','rerank','judgment','video','research','code_execution')"
    t.check_constraint "status in ('pending','succeeded','failed','cancelled')"
  end

  create_table "scenario_investments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "portfolio_scenario_id", null: false
    t.bigint "user_id", null: false
    t.date "transaction_date"
    t.bigint "portfolio_company_id", null: false
    t.decimal "price_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "quantity", precision: 20, scale: 2, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "investment_instrument_id"
    t.index ["entity_id"], name: "index_scenario_investments_on_entity_id"
    t.index ["fund_id"], name: "index_scenario_investments_on_fund_id"
    t.index ["investment_instrument_id"], name: "index_scenario_investments_on_investment_instrument_id"
    t.index ["portfolio_company_id"], name: "index_scenario_investments_on_portfolio_company_id"
    t.index ["portfolio_scenario_id"], name: "index_scenario_investments_on_portfolio_scenario_id"
    t.index ["user_id"], name: "index_scenario_investments_on_user_id"
  end

  create_table "secondary_sales", force: :cascade do |t|
    t.string "name"
    t.bigint "entity_id", null: false
    t.date "start_date"
    t.date "end_date"
    t.integer "percent_allowed", default: 0
    t.decimal "min_price", precision: 20, scale: 2
    t.decimal "max_price", precision: 20, scale: 2
    t.boolean "active", default: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "total_offered_quantity", default: 0
    t.boolean "visible_externally", default: false
    t.datetime "deleted_at"
    t.decimal "final_price", precision: 10, scale: 2, default: "0.0"
    t.decimal "total_offered_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "total_interest_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.integer "total_interest_quantity", default: 0
    t.decimal "allocation_percentage", precision: 7, scale: 4, default: "0.0"
    t.string "allocation_status", limit: 10
    t.string "price_type", limit: 15
    t.boolean "finalized", default: false
    t.text "seller_doc_list"
    t.decimal "seller_transaction_fees_pct", precision: 5, scale: 2
    t.bigint "form_type_id"
    t.boolean "lock_allocations", default: false
    t.date "offer_end_date"
    t.string "support_email"
    t.text "buyer_doc_list"
    t.string "sale_type", limit: 10, default: "Regular"
    t.bigint "indicative_quantity", default: 0
    t.string "show_quantity", limit: 10
    t.boolean "no_offer_emails", default: false
    t.boolean "no_interest_emails", default: false
    t.boolean "manage_offers", default: false
    t.boolean "manage_interests", default: false
    t.text "spa_data"
    t.boolean "disable_pan_kyc", default: false
    t.boolean "disable_bank_kyc", default: false
    t.text "custom_matching_fields"
    t.text "cmf_allocation_percentage"
    t.bigint "document_folder_id"
    t.json "json_fields"
    t.boolean "show_holdings", default: true
    t.bigint "data_room_folder_id"
    t.bigint "secondary_sale_form_type_id"
    t.bigint "offer_form_type_id"
    t.bigint "interest_form_type_id"
    t.decimal "allocation_quantity", precision: 10, scale: 2, default: "0.0"
    t.decimal "allocation_amount_cents", precision: 20, scale: 2, default: "0.0"
    t.string "notification_employee_ids"
    t.text "interest_pivot_custom_fields"
    t.text "offer_pivot_custom_fields"
    t.boolean "ask_for_kyc", default: false, null: false
    t.bigint "individual_kyc_form_type_id"
    t.bigint "non_individual_kyc_form_type_id"
    t.index ["data_room_folder_id"], name: "index_secondary_sales_on_data_room_folder_id"
    t.index ["deleted_at"], name: "index_secondary_sales_on_deleted_at"
    t.index ["document_folder_id"], name: "index_secondary_sales_on_document_folder_id"
    t.index ["entity_id"], name: "index_secondary_sales_on_entity_id"
    t.index ["form_type_id"], name: "index_secondary_sales_on_form_type_id"
    t.index ["individual_kyc_form_type_id"], name: "index_secondary_sales_on_individual_kyc_form_type_id"
    t.index ["interest_form_type_id"], name: "index_secondary_sales_on_interest_form_type_id"
    t.index ["non_individual_kyc_form_type_id"], name: "index_secondary_sales_on_non_individual_kyc_form_type_id"
    t.index ["offer_form_type_id"], name: "index_secondary_sales_on_offer_form_type_id"
    t.index ["secondary_sale_form_type_id"], name: "index_secondary_sales_on_secondary_sale_form_type_id"
  end

  create_table "security_events", force: :cascade do |t|
    t.string "uid", limit: 36, null: false
    t.bigint "entity_id"
    t.string "kind", limit: 40, null: false
    t.string "category", limit: 20, null: false
    t.string "outcome", limit: 10, default: "success", null: false
    t.string "door", limit: 20, null: false
    t.bigint "user_id"
    t.bigint "actor_id"
    t.bigint "impersonator_id"
    t.string "identifier_digest", limit: 64
    t.string "ip_address", limit: 45
    t.string "user_agent"
    t.string "request_id", limit: 36
    t.string "region", limit: 5, null: false
    t.json "details"
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.index ["entity_id", "occurred_at"], name: "index_security_events_on_entity_id_and_occurred_at"
    t.index ["ip_address", "occurred_at"], name: "index_security_events_on_ip_address_and_occurred_at"
    t.index ["kind", "occurred_at"], name: "index_security_events_on_kind_and_occurred_at"
    t.index ["occurred_at"], name: "index_security_events_on_occurred_at"
    t.index ["uid"], name: "index_security_events_on_uid", unique: true
    t.index ["user_id", "occurred_at"], name: "index_security_events_on_user_id_and_occurred_at"
  end

  create_table "shareholder_positions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "fund_id"
    t.bigint "import_upload_id"
    t.string "position_type", limit: 50, null: false
    t.decimal "position_amount", precision: 20, scale: 2
    t.date "position_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.bigint "portfolio_company_id"
    t.string "investor_label"
    t.string "category"
    t.string "instrument"
    t.string "subgroup"
    t.string "round_name"
    t.decimal "quantity_actual", precision: 20, scale: 2
    t.string "status", default: "approved"
    t.bigint "approved_by_user_id"
    t.datetime "approved_at"
    t.decimal "fully_diluted_percentage", precision: 10, scale: 4
    t.index ["category"], name: "index_shareholder_positions_on_category"
    t.index ["deleted_at"], name: "index_shareholder_positions_on_deleted_at"
    t.index ["entity_id", "investor_id", "fund_id", "position_date"], name: "idx_shareholder_positions_entity_investor_fund_as_of"
    t.index ["entity_id"], name: "index_shareholder_positions_on_entity_id"
    t.index ["fund_id"], name: "index_shareholder_positions_on_fund_id"
    t.index ["import_upload_id"], name: "index_shareholder_positions_on_import_upload_id"
    t.index ["instrument"], name: "index_shareholder_positions_on_instrument"
    t.index ["investor_id"], name: "index_shareholder_positions_on_investor_id"
    t.index ["investor_label"], name: "index_shareholder_positions_on_investor_label"
    t.index ["portfolio_company_id"], name: "fk_rails_0b3307a652"
    t.index ["position_date"], name: "index_shareholder_positions_on_position_date"
    t.index ["round_name"], name: "index_shareholder_positions_on_round_name"
    t.index ["status"], name: "index_shareholder_positions_on_status"
    t.index ["subgroup"], name: "index_shareholder_positions_on_subgroup"
  end

  create_table "side_letter_obligations", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "side_letter_id"
    t.string "obligation_type", limit: 20, null: false
    t.string "title", null: false
    t.text "description"
    t.string "source_clause", limit: 100
    t.bigint "owner_user_id"
    t.string "owner_team", limit: 20
    t.string "trigger_type", limit: 20, null: false
    t.text "trigger_description"
    t.string "frequency_rrule", limit: 100
    t.date "next_due_date"
    t.string "review_status", limit: 20, default: "pending_review", null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.string "status", limit: 20
    t.bigint "task_recurrence_rule_id"
    t.integer "reminder_days_before", default: 7, null: false
    t.boolean "mfn_relevant", default: false, null: false
    t.string "mfn_review_status", limit: 25, default: "not_reviewed", null: false
    t.string "extracted_by", limit: 10, default: "manual", null: false
    t.decimal "ai_confidence", precision: 5, scale: 4
    t.boolean "delta", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "legal_category", default: 2, comment: "0=condition_precedent, 1=condition_subsequent, 2=side_letter_obligation"
    t.string "sourceable_type", limit: 50
    t.bigint "sourceable_id"
    t.index ["entity_id"], name: "index_side_letter_obligations_on_entity_id"
    t.index ["next_due_date"], name: "index_side_letter_obligations_on_next_due_date"
    t.index ["owner_user_id"], name: "index_side_letter_obligations_on_owner_user_id"
    t.index ["review_status"], name: "index_side_letter_obligations_on_review_status"
    t.index ["side_letter_id"], name: "index_side_letter_obligations_on_side_letter_id"
    t.index ["sourceable_type", "sourceable_id"], name: "idx_slo_sourceable"
    t.index ["task_recurrence_rule_id"], name: "index_side_letter_obligations_on_task_recurrence_rule_id"
  end

  create_table "side_letters", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "capital_commitment_id", null: false
    t.bigint "document_id", null: false
    t.date "executed_at"
    t.string "extraction_status", limit: 20, default: "pending", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_commitment_id"], name: "index_side_letters_on_capital_commitment_id"
    t.index ["document_id"], name: "index_side_letters_on_document_id"
    t.index ["entity_id"], name: "index_side_letters_on_entity_id"
  end

  create_table "slack_apps", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "inbound_token", limit: 40, null: false
    t.string "client_id", limit: 40
    t.text "client_secret"
    t.text "signing_secret"
    t.string "team_id", limit: 20
    t.string "team_name"
    t.bigint "saved_by_id"
    t.datetime "saved_at"
    t.datetime "last_verified_at"
    t.datetime "last_failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_slack_apps_on_entity_id", unique: true
    t.index ["inbound_token"], name: "index_slack_apps_on_inbound_token", unique: true
    t.index ["saved_by_id"], name: "index_slack_apps_on_saved_by_id"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", limit: 1024, null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "spv_acknowledgements", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.text "text", null: false
    t.string "text_digest", limit: 64, null: false
    t.boolean "required", null: false
    t.boolean "agreed", null: false
    t.bigint "answered_by_id", null: false
    t.datetime "answered_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_spv_acknowledgements_on_entity_id"
    t.index ["fund_id", "investor_kyc_id", "text_digest", "agreed"], name: "idx_spv_acknowledgements_once", unique: true
    t.index ["investor_kyc_id"], name: "index_spv_acknowledgements_on_investor_kyc_id"
  end

  create_table "spv_conversion_lines", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "spv_conversion_id", null: false
    t.bigint "expression_of_interest_id", null: false
    t.bigint "investor_id", null: false
    t.bigint "investor_kyc_id"
    t.bigint "capital_commitment_id", null: false
    t.decimal "amount_cents", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_spv_conversion_lines_on_entity_id"
    t.index ["spv_conversion_id", "expression_of_interest_id"], name: "idx_spv_conversion_lines_unique_eoi", unique: true
  end

  create_table "spv_conversions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "investment_opportunity_id", null: false
    t.bigint "active_io_id"
    t.bigint "fund_id"
    t.bigint "spv_template_id", null: false
    t.bigint "user_id", null: false
    t.string "fund_name", null: false
    t.date "commitment_date", null: false
    t.string "status", limit: 10, default: "pending", null: false
    t.string "error_message", limit: 500
    t.datetime "completed_at"
    t.datetime "undone_at"
    t.bigint "undone_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_io_id"], name: "index_spv_conversions_on_active_io_id", unique: true
    t.index ["entity_id"], name: "index_spv_conversions_on_entity_id"
    t.index ["fund_id"], name: "index_spv_conversions_on_fund_id"
    t.index ["investment_opportunity_id"], name: "index_spv_conversions_on_investment_opportunity_id"
  end

  create_table "spv_filing_checks", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "spv_filing_id", null: false
    t.string "outcome", limit: 10, null: false
    t.string "accession_number", limit: 20, null: false
    t.json "results", null: false
    t.datetime "created_at", null: false
    t.index ["entity_id"], name: "index_spv_filing_checks_on_entity_id"
    t.index ["spv_filing_id", "created_at"], name: "index_spv_filing_checks_on_spv_filing_id_and_created_at"
  end

  create_table "spv_filings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "state", limit: 2, default: "", null: false
    t.integer "sequence", default: 1, null: false
    t.date "triggered_on"
    t.date "due_on"
    t.boolean "due_assumed", default: false, null: false
    t.boolean "provisional", default: false, null: false
    t.bigint "rule_id"
    t.string "status", limit: 15, default: "open", null: false
    t.date "filed_on"
    t.string "filed_by", limit: 10
    t.string "accession_number", limit: 20
    t.bigint "evidenced_by_id"
    t.datetime "checked_at"
    t.string "not_required_reason"
    t.boolean "not_required_manual", default: false, null: false
    t.date "reminded_on"
    t.date "overdue_notified_on"
    t.bigint "document_folder_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "index_spv_filings_on_deleted_at"
    t.index ["entity_id", "status", "due_on"], name: "index_spv_filings_on_entity_id_and_status_and_due_on"
    t.index ["fund_id", "kind", "state", "sequence"], name: "index_spv_filings_on_fund_id_and_kind_and_state_and_sequence", unique: true
    t.index ["rule_id"], name: "index_spv_filings_on_rule_id"
  end

  create_table "spv_limit_alerts", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "kind", limit: 20, null: false
    t.string "level", limit: 20, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_spv_limit_alerts_on_entity_id"
    t.index ["fund_id", "kind", "level"], name: "index_spv_limit_alerts_on_fund_id_and_kind_and_level", unique: true
  end

  create_table "spv_offerings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.string "cik", limit: 10
    t.bigint "offering_amount_cents"
    t.date "closed_on"
    t.string "first_sale_source", limit: 10
    t.string "first_sale_reason", limit: 500
    t.bigint "first_sale_document_id"
    t.bigint "first_sale_confirmed_by_id"
    t.datetime "first_sale_confirmed_at"
    t.date "proposed_first_sale_date"
    t.bigint "proposed_document_id"
    t.json "rejected_document_ids"
    t.date "first_sale_alerted_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_spv_offerings_on_entity_id"
    t.index ["fund_id"], name: "index_spv_offerings_on_fund_id", unique: true
  end

  create_table "spv_sales", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id", null: false
    t.date "sold_on", null: false
    t.string "country_code", limit: 2
    t.string "us_state_code", limit: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_commitment_id"], name: "index_spv_sales_on_capital_commitment_id", unique: true
    t.index ["entity_id"], name: "index_spv_sales_on_entity_id"
    t.index ["fund_id", "us_state_code"], name: "index_spv_sales_on_fund_id_and_us_state_code"
  end

  create_table "spv_settings", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "spv_template_id"
    t.string "target_company", limit: 100
    t.string "structure", limit: 20, default: "llc", null: false
    t.string "formation_state", limit: 2, default: "DE"
    t.string "ein"
    t.string "exemption", limit: 6, default: "506b", null: false
    t.string "ic_exemption", limit: 4, default: "3c1", null: false
    t.integer "max_investors", default: 100
    t.string "default_unit_type", limit: 40, default: "Member", null: false
    t.string "fund_close_name", limit: 40, default: "First Close", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "declaration_terms"
    t.integer "declaration_valid_months", default: 12, null: false
    t.boolean "declaration_reuse", default: true, null: false
    t.index ["entity_id"], name: "index_spv_settings_on_entity_id"
    t.index ["fund_id"], name: "index_spv_settings_on_fund_id", unique: true
  end

  create_table "spv_templates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "name", limit: 100, null: false
    t.string "market", limit: 2, default: "us"
    t.string "structure", limit: 20, default: "llc", null: false
    t.string "formation_state", limit: 2, default: "DE"
    t.string "exemption", limit: 6, default: "506b", null: false
    t.string "ic_exemption", limit: 4, default: "3c1", null: false
    t.integer "max_investors", default: 100
    t.string "default_unit_type", limit: 40, default: "Member", null: false
    t.string "fund_close_name", limit: 40, default: "First Close", null: false
    t.string "folio_id_prefix", limit: 10, default: "F-"
    t.decimal "management_fee", precision: 24, scale: 8, default: "0.0", null: false
    t.decimal "setup_fee", precision: 24, scale: 8, default: "0.0", null: false
    t.decimal "carry", precision: 24, scale: 8, default: "0.0", null: false
    t.bigint "source_fund_id"
    t.boolean "archived", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "declaration_terms"
    t.integer "declaration_valid_months", default: 12, null: false
    t.boolean "declaration_reuse", default: true, null: false
    t.index ["entity_id", "name"], name: "index_spv_templates_on_entity_id_and_name", unique: true
    t.index ["source_fund_id"], name: "index_spv_templates_on_source_fund_id"
  end

  create_table "stamp_papers", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.text "notes"
    t.string "tags"
    t.string "sign_on_page", limit: 5
    t.string "note_on_page", limit: 5
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_stamp_papers_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_stamp_papers_on_owner"
  end

  create_table "stock_adjustments", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "portfolio_company_id", null: false
    t.bigint "user_id", null: false
    t.decimal "adjustment", precision: 12, scale: 8, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "category", limit: 10
    t.string "sub_category", limit: 100
    t.bigint "investment_instrument_id"
    t.index ["entity_id"], name: "index_stock_adjustments_on_entity_id"
    t.index ["investment_instrument_id"], name: "index_stock_adjustments_on_investment_instrument_id"
    t.index ["portfolio_company_id"], name: "index_stock_adjustments_on_portfolio_company_id"
    t.index ["user_id"], name: "index_stock_adjustments_on_user_id"
  end

  create_table "stock_conversions", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "from_portfolio_investment_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "from_instrument_id", null: false
    t.decimal "from_quantity", precision: 20, scale: 2
    t.bigint "to_instrument_id", null: false
    t.decimal "to_quantity", precision: 20, scale: 2
    t.bigint "to_portfolio_investment_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "conversion_date"
    t.datetime "deleted_at"
    t.index ["conversion_date"], name: "index_stock_conversions_on_conversion_date"
    t.index ["deleted_at"], name: "index_stock_conversions_on_deleted_at"
    t.index ["entity_id"], name: "index_stock_conversions_on_entity_id"
    t.index ["from_instrument_id"], name: "index_stock_conversions_on_from_instrument_id"
    t.index ["from_portfolio_investment_id", "conversion_date", "deleted_at"], name: "idx_stock_conversions_from_investment_date_deleted"
    t.index ["from_portfolio_investment_id"], name: "index_stock_conversions_on_from_portfolio_investment_id"
    t.index ["fund_id"], name: "index_stock_conversions_on_fund_id"
    t.index ["to_instrument_id"], name: "index_stock_conversions_on_to_instrument_id"
    t.index ["to_portfolio_investment_id"], name: "index_stock_conversions_on_to_portfolio_investment_id"
  end

  create_table "support_agent_reports", force: :cascade do |t|
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.string "owner_name", limit: 50
    t.bigint "support_agent_id", null: false
    t.string "support_agent_name", limit: 50
    t.json "json_fields"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", limit: 10
    t.boolean "latest", default: false, null: false
    t.index ["owner_type", "owner_id", "latest"], name: "idx_support_agent_reports_owner_latest"
    t.index ["owner_type", "owner_id"], name: "index_support_agent_reports_on_owner"
    t.index ["support_agent_id"], name: "index_support_agent_reports_on_support_agent_id"
  end

  create_table "support_agents", force: :cascade do |t|
    t.string "name", limit: 30
    t.string "description"
    t.bigint "entity_id", null: false
    t.bigint "form_type_id"
    t.string "agent_type", limit: 30
    t.json "json_fields"
    t.bigint "document_folder_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "enabled", default: true, null: false
    t.boolean "with_steps", default: false
    t.string "llm_model"
    t.string "category"
    t.index ["document_folder_id"], name: "index_support_agents_on_document_folder_id"
    t.index ["entity_id"], name: "index_support_agents_on_entity_id"
    t.index ["form_type_id"], name: "index_support_agents_on_form_type_id"
  end

  create_table "support_assistant_reads", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "agent_chat_session_id"
    t.bigint "agent_chat_message_id"
    t.string "request_id", limit: 64
    t.string "tool", limit: 60, null: false
    t.string "argument_summary"
    t.string "outcome", limit: 10, null: false
    t.string "reason", limit: 60
    t.boolean "flagged", default: false, null: false
    t.string "code_rev", limit: 64, null: false
    t.datetime "created_at", null: false
    t.string "call_ref", limit: 8
    t.json "figures"
    t.index ["agent_chat_session_id"], name: "index_support_assistant_reads_on_agent_chat_session_id"
    t.index ["entity_id", "created_at"], name: "index_support_assistant_reads_on_entity_id_and_created_at"
    t.index ["flagged", "created_at"], name: "index_support_assistant_reads_on_flagged_and_created_at"
    t.index ["request_id", "call_ref"], name: "index_support_assistant_reads_on_request_id_and_call_ref"
    t.index ["request_id"], name: "index_support_assistant_reads_on_request_id"
    t.index ["user_id", "created_at"], name: "index_support_assistant_reads_on_user_id_and_created_at"
  end

  create_table "support_client_mappings", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.date "end_date"
    t.boolean "enabled", default: true
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "enable_user_login", default: false
    t.string "user_emails"
    t.index ["deleted_at"], name: "index_support_client_mappings_on_deleted_at"
    t.index ["entity_id"], name: "index_support_client_mappings_on_entity_id"
    t.index ["user_id"], name: "index_support_client_mappings_on_user_id"
  end

  create_table "support_console_queries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "entity_id", null: false
    t.bigint "agent_chat_session_id"
    t.bigint "agent_chat_message_id"
    t.integer "event_seq", null: false
    t.text "sql_text", null: false
    t.string "outcome", limit: 10, null: false
    t.string "reason"
    t.boolean "flagged", default: false, null: false
    t.integer "row_count"
    t.integer "duration_ms"
    t.integer "lag_seconds"
    t.string "code_rev", limit: 40, null: false
    t.datetime "created_at", null: false
    t.boolean "hide_pii", default: false, null: false
    t.integer "masked_count", default: 0, null: false
    t.index ["agent_chat_message_id", "event_seq"], name: "idx_on_agent_chat_message_id_event_seq_d01e8f181d", unique: true
    t.index ["agent_chat_session_id"], name: "index_support_console_queries_on_agent_chat_session_id"
    t.index ["entity_id", "created_at"], name: "index_support_console_queries_on_entity_id_and_created_at"
    t.index ["flagged", "created_at"], name: "index_support_console_queries_on_flagged_and_created_at"
    t.index ["user_id", "created_at"], name: "index_support_console_queries_on_user_id_and_created_at"
  end

  create_table "sync_records", force: :cascade do |t|
    t.string "syncable_type", null: false
    t.bigint "syncable_id", null: false
    t.string "openwebui_id"
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["openwebui_id"], name: "index_sync_records_on_openwebui_id"
    t.index ["syncable_type", "syncable_id"], name: "index_sync_records_on_syncable"
  end

  create_table "taggings", force: :cascade do |t|
    t.bigint "tag_id"
    t.string "taggable_type"
    t.bigint "taggable_id"
    t.string "tagger_type"
    t.bigint "tagger_id"
    t.string "context", limit: 128
    t.datetime "created_at"
    t.string "tenant", limit: 128
    t.index ["context"], name: "index_taggings_on_context"
    t.index ["tag_id", "taggable_id", "taggable_type", "context", "tagger_id", "tagger_type"], name: "taggings_idx", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
    t.index ["taggable_id", "taggable_type", "context"], name: "taggings_taggable_context_idx"
    t.index ["taggable_id", "taggable_type", "tagger_id", "context"], name: "taggings_idy"
    t.index ["taggable_id"], name: "index_taggings_on_taggable_id"
    t.index ["taggable_type", "taggable_id"], name: "index_taggings_on_taggable_type_and_taggable_id"
    t.index ["taggable_type"], name: "index_taggings_on_taggable_type"
    t.index ["tagger_id", "tagger_type"], name: "index_taggings_on_tagger_id_and_tagger_type"
    t.index ["tagger_id"], name: "index_taggings_on_tagger_id"
    t.index ["tagger_type", "tagger_id"], name: "index_taggings_on_tagger_type_and_tagger_id"
    t.index ["tenant"], name: "index_taggings_on_tenant"
  end

  create_table "tags", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "taggings_count", default: 0
    t.index ["name"], name: "index_tags_on_name", unique: true
  end

  create_table "task_recurrence_rules", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.json "task_template_payload"
    t.string "rrule"
    t.datetime "start_date"
    t.datetime "end_date"
    t.integer "max_occurrences"
    t.datetime "generated_until"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_task_recurrence_rules_on_entity_id"
  end

  create_table "task_templates", force: :cascade do |t|
    t.string "for_class", limit: 40, null: false
    t.string "tag_list", limit: 100, null: false
    t.text "details"
    t.integer "due_in_days", default: 1
    t.string "action_link"
    t.string "help_link"
    t.integer "position"
    t.bigint "entity_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_task_templates_on_entity_id"
    t.index ["for_class"], name: "index_task_templates_on_for_class"
  end

  create_table "tasks", force: :cascade do |t|
    t.text "details"
    t.bigint "entity_id", null: false
    t.bigint "for_entity_id"
    t.boolean "completed", default: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.bigint "form_type_id"
    t.date "due_date"
    t.integer "assigned_to_id"
    t.string "tags", limit: 50
    t.text "response"
    t.boolean "for_support", default: false
    t.bigint "task_template_id"
    t.string "category", limit: 40
    t.bigint "task_recurrence_rule_id"
    t.datetime "original_start_date"
    t.boolean "is_exception", default: false
    t.bigint "document_folder_id"
    t.integer "import_upload_id"
    t.date "completed_on"
    t.bigint "touch_point_id"
    t.string "status", limit: 20, default: "todo", null: false
    t.index ["document_folder_id"], name: "fk_rails_62c414fe83"
    t.index ["entity_id", "completed", "due_date"], name: "index_tasks_on_entity_completed_due_date"
    t.index ["entity_id", "completed_on"], name: "index_tasks_on_entity_completed_on"
    t.index ["entity_id"], name: "index_tasks_on_entity_id"
    t.index ["for_entity_id"], name: "index_tasks_on_for_entity_id"
    t.index ["form_type_id"], name: "index_tasks_on_form_type_id"
    t.index ["import_upload_id"], name: "index_tasks_on_import_upload_id"
    t.index ["owner_type", "owner_id"], name: "index_tasks_on_owner"
    t.index ["status"], name: "index_tasks_on_status"
    t.index ["task_recurrence_rule_id"], name: "index_tasks_on_task_recurrence_rule_id"
    t.index ["task_template_id"], name: "index_tasks_on_task_template_id"
    t.index ["touch_point_id"], name: "index_tasks_on_touch_point_id"
    t.index ["user_id"], name: "index_tasks_on_user_id"
  end

  create_table "tear_sheet_presentations", force: :cascade do |t|
    t.bigint "portfolio_report_extract_id", null: false
    t.bigint "entity_id", null: false
    t.string "title"
    t.json "blueprint"
    t.text "content_html"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_tear_sheet_presentations_on_entity_id"
    t.index ["portfolio_report_extract_id"], name: "index_tear_sheet_presentations_on_portfolio_report_extract_id", unique: true
  end

  create_table "template_authoring_runs", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "support_agent_id", null: false
    t.bigint "requested_by_id", null: false
    t.bigint "source_document_id", null: false
    t.string "source_checksum", limit: 64
    t.string "template_type", limit: 40, null: false
    t.string "primary_sample_type", null: false
    t.bigint "primary_sample_id", null: false
    t.string "second_sample_type"
    t.bigint "second_sample_id"
    t.string "state", limit: 20, default: "analysing", null: false
    t.integer "round", default: 0, null: false
    t.integer "max_rounds", default: 5, null: false
    t.bigint "result_document_id"
    t.bigint "primary_proof_document_id"
    t.bigint "second_proof_document_id"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id", "state"], name: "index_template_authoring_runs_on_entity_id_and_state"
    t.index ["entity_id"], name: "index_template_authoring_runs_on_entity_id"
    t.index ["primary_proof_document_id"], name: "idx_tar_on_primary_proof"
    t.index ["primary_sample_type", "primary_sample_id"], name: "idx_tar_on_primary_sample"
    t.index ["requested_by_id"], name: "index_template_authoring_runs_on_requested_by_id"
    t.index ["result_document_id"], name: "idx_tar_on_result_document"
    t.index ["second_proof_document_id"], name: "idx_tar_on_second_proof"
    t.index ["second_sample_type", "second_sample_id"], name: "idx_tar_on_second_sample"
    t.index ["source_document_id"], name: "index_template_authoring_runs_on_source_document_id"
    t.index ["support_agent_id"], name: "index_template_authoring_runs_on_support_agent_id"
  end

  create_table "template_brackets", force: :cascade do |t|
    t.bigint "template_authoring_run_id", null: false
    t.string "normalised_text", null: false
    t.string "raw_text", limit: 500, null: false
    t.json "locations", null: false
    t.integer "occurrence_count", default: 0, null: false
    t.text "context_sentence"
    t.string "kind", limit: 20
    t.string "expression"
    t.string "expected_meaning", limit: 500
    t.text "rendered_value"
    t.text "second_rendered_value"
    t.string "consistency_verdict", limit: 20
    t.string "exercised_by", limit: 20
    t.decimal "ai_confidence", precision: 5, scale: 4
    t.string "review_status", limit: 20, default: "proposed", null: false
    t.text "question"
    t.text "reason"
    t.json "shown_values"
    t.bigint "answered_by_id"
    t.datetime "answered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "rejected_expressions"
    t.index ["answered_by_id"], name: "idx_tb_on_answered_by"
    t.index ["template_authoring_run_id", "normalised_text"], name: "idx_tb_unique_text_per_run", unique: true
    t.index ["template_authoring_run_id", "review_status"], name: "idx_tb_on_run_and_review_status"
    t.index ["template_authoring_run_id"], name: "idx_tb_on_run"
  end

  create_table "template_checks", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "document_id", null: false
    t.string "file_id", null: false
    t.string "status", limit: 12, null: false
    t.integer "problem_count", default: 0, null: false
    t.integer "stop_count", default: 0, null: false
    t.integer "auto_fixable_count", default: 0, null: false
    t.json "result"
    t.string "source", limit: 12, null: false
    t.bigint "user_id"
    t.bigint "before_fix_document_id"
    t.string "fix_nonce", limit: 36
    t.datetime "created_at", null: false
    t.index ["before_fix_document_id"], name: "index_template_checks_on_before_fix_document_id"
    t.index ["document_id", "file_id", "created_at"], name: "index_template_checks_on_doc_file_created"
    t.index ["entity_id"], name: "index_template_checks_on_entity_id"
    t.index ["fix_nonce"], name: "index_template_checks_on_fix_nonce", unique: true
    t.index ["user_id"], name: "index_template_checks_on_user_id"
  end

  create_table "ticker_feeds", force: :cascade do |t|
    t.string "ticker", limit: 10
    t.decimal "price_cents", precision: 20, scale: 2
    t.string "name", limit: 100
    t.string "source", limit: 10
    t.date "for_date"
    t.datetime "for_time"
    t.string "price_type", limit: 3
    t.string "currency", limit: 3
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "tie_out_figures", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.bigint "fund_id", null: false
    t.bigint "capital_commitment_id"
    t.date "as_of_date", null: false
    t.string "name", limit: 125, null: false
    t.string "entry_type", limit: 60
    t.decimal "amount_cents", precision: 30, scale: 8, default: "0.0", null: false
    t.bigint "user_id", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["capital_commitment_id"], name: "index_tie_out_figures_on_capital_commitment_id"
    t.index ["entity_id"], name: "index_tie_out_figures_on_entity_id"
    t.index ["fund_id", "as_of_date", "capital_commitment_id", "name"], name: "idx_tie_out_figures_lookup"
    t.index ["fund_id"], name: "index_tie_out_figures_on_fund_id"
    t.index ["user_id"], name: "index_tie_out_figures_on_user_id"
  end

  create_table "us_state_filing_rules", force: :cascade do |t|
    t.bigint "entity_id"
    t.string "state", limit: 2, null: false
    t.boolean "required"
    t.integer "days_after_sale", default: 15, null: false
    t.integer "renewal_months"
    t.bigint "fee_cents"
    t.string "fee_note"
    t.string "late_fee_note"
    t.string "renewal_fee_note"
    t.string "filing_method"
    t.string "deadline_confidence", limit: 6
    t.string "fee_confidence", limit: 6
    t.string "note", limit: 500
    t.string "source_url", limit: 500
    t.date "checked_on"
    t.date "legal_reviewed_on"
    t.date "effective_from", null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["state", "entity_id", "effective_from"], name: "idx_us_state_filing_rules_lookup"
  end

  create_table "user_alerts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "message"
    t.bigint "entity_id", null: false
    t.string "level", limit: 8
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_user_alerts_on_entity_id"
    t.index ["user_id"], name: "index_user_alerts_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "first_name"
    t.string "last_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.string "phone", limit: 100
    t.boolean "active", default: true
    t.integer "entity_id"
    t.datetime "deleted_at"
    t.boolean "system_created", default: false
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.boolean "accept_terms", default: false
    t.boolean "whatsapp_enabled", default: false
    t.boolean "sale_notification", default: false
    t.string "curr_role", limit: 20
    t.bigint "permissions", default: 0, null: false
    t.string "dept", limit: 20
    t.text "signature_data"
    t.string "entity_type", limit: 25
    t.timestamp "accepted_terms_on"
    t.bigint "advisor_entity_id"
    t.bigint "investor_advisor_id"
    t.string "call_code", limit: 3, default: "91"
    t.integer "extended_permissions", default: 0
    t.boolean "enable_support"
    t.string "advisor_entity_roles", limit: 100
    t.integer "failed_attempts", default: 0
    t.string "unlock_token"
    t.datetime "locked_at"
    t.json "json_fields"
    t.bigint "form_type_id"
    t.string "session_token"
    t.string "regions"
    t.string "primary_region"
    t.string "last_synced_ccf_hex", limit: 64
    t.datetime "last_synced_at"
    t.integer "primary_region_id"
    t.string "tag_list"
    t.json "preferences"
    t.boolean "two_factor_enabled", default: false, null: false
    t.text "otp_secret"
    t.integer "consumed_timestep"
    t.text "otp_backup_codes"
    t.string "two_factor_mode"
    t.datetime "two_factor_reset_at"
    t.integer "two_factor_reset_by_id"
    t.string "calendar_feed_token", limit: 40
    t.string "webauthn_id", limit: 128
    t.index ["calendar_feed_token"], name: "index_users_on_calendar_feed_token", unique: true
    t.index ["call_code", "phone"], name: "index_users_on_call_code_and_phone"
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["entity_id"], name: "index_users_on_entity_id"
    t.index ["form_type_id"], name: "index_users_on_form_type_id"
    t.index ["last_synced_ccf_hex"], name: "index_users_on_last_synced_ccf_hex"
    t.index ["regions"], name: "index_users_on_regions"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["webauthn_id"], name: "index_users_on_webauthn_id", unique: true
  end

  create_table "users_roles", id: false, force: :cascade do |t|
    t.bigint "user_id"
    t.bigint "role_id"
    t.index ["role_id"], name: "index_users_roles_on_role_id"
    t.index ["user_id", "role_id"], name: "index_users_roles_on_user_id_and_role_id"
    t.index ["user_id"], name: "index_users_roles_on_user_id"
  end

  create_table "validation_rule_overrides", force: :cascade do |t|
    t.bigint "validation_rule_id", null: false
    t.bigint "entity_id", null: false
    t.boolean "enabled", default: true, null: false
    t.json "param_overrides", null: false
    t.string "message_override"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "severity_override"
    t.index ["created_by_id"], name: "index_validation_rule_overrides_on_created_by_id"
    t.index ["entity_id"], name: "index_validation_rule_overrides_on_entity_id"
    t.index ["validation_rule_id", "entity_id"], name: "idx_validation_rule_overrides_unique", unique: true
    t.index ["validation_rule_id"], name: "index_validation_rule_overrides_on_validation_rule_id"
  end

  create_table "validation_rules", force: :cascade do |t|
    t.bigint "entity_id"
    t.string "target_model", null: false
    t.string "name", null: false
    t.text "description"
    t.json "condition_tree", null: false
    t.json "params", null: false
    t.string "severity", default: "warning", null: false
    t.string "message_template", null: false
    t.boolean "enabled", default: false, null: false
    t.boolean "is_default", default: false, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_validation_rules_on_created_by_id"
    t.index ["entity_id"], name: "index_validation_rules_on_entity_id"
    t.index ["name", "target_model", "entity_id"], name: "idx_validation_rules_unique_name", unique: true
    t.index ["target_model"], name: "index_validation_rules_on_target_model"
  end

  create_table "valuations", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.date "valuation_date"
    t.decimal "valuation_cents", precision: 20, scale: 2, default: "0.0"
    t.decimal "per_share_value_cents", precision: 20, scale: 8, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "form_type_id"
    t.string "owner_type"
    t.bigint "owner_id"
    t.text "report_data"
    t.decimal "net_valuation_cents", precision: 20, scale: 2, default: "0.0"
    t.datetime "deleted_at"
    t.string "category", limit: 10
    t.string "sub_category", limit: 100
    t.json "json_fields"
    t.bigint "import_upload_id"
    t.bigint "investment_instrument_id"
    t.decimal "base_amount_cents", precision: 20, scale: 2
    t.string "name"
    t.boolean "synthetic", default: false, null: false
    t.string "source", limit: 10, default: "manual", null: false
    t.string "provider", limit: 40
    t.string "price_type", limit: 10, default: "close", null: false
    t.index ["deleted_at"], name: "index_valuations_on_deleted_at"
    t.index ["entity_id"], name: "index_valuations_on_entity_id"
    t.index ["form_type_id"], name: "index_valuations_on_form_type_id"
    t.index ["investment_instrument_id", "deleted_at", "synthetic", "source", "valuation_date"], name: "idx_latest_valuation"
    t.index ["investment_instrument_id"], name: "index_valuations_on_investment_instrument_id"
    t.index ["owner_id", "owner_type", "deleted_at"], name: "idx_valuations_full_optimized"
    t.index ["owner_type", "owner_id"], name: "index_valuations_on_owner"
    t.index ["valuation_date"], name: "index_valuations_on_valuation_date"
  end

  create_table "versions", force: :cascade do |t|
    t.string "item_type"
    t.string "{:null=>false, :limit=>191}"
    t.bigint "item_id", null: false
    t.string "event", null: false
    t.string "whodunnit"
    t.text "object"
    t.datetime "created_at"
    t.text "object_changes"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
  end

  create_table "video_kycs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "investor_kyc_id", null: false
    t.bigint "entity_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_video_kycs_on_entity_id"
    t.index ["investor_kyc_id"], name: "index_video_kycs_on_investor_kyc_id"
    t.index ["user_id"], name: "index_video_kycs_on_user_id"
  end

  create_table "viewed_bies", force: :cascade do |t|
    t.string "owner_type", null: false
    t.bigint "owner_id", null: false
    t.bigint "user_id"
    t.bigint "entity_id", null: false
    t.integer "count", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["entity_id"], name: "index_viewed_bies_on_entity_id"
    t.index ["owner_type", "owner_id"], name: "index_viewed_bies_on_owner"
    t.index ["user_id"], name: "index_viewed_bies_on_user_id"
  end

  create_table "warehouse_items", force: :cascade do |t|
    t.bigint "agent_ingested_email_id", null: false
    t.bigint "deal_id", null: false
    t.string "parsed_intent", limit: 20
    t.json "candidate_stakeholder_ids"
    t.datetime "resolved_at"
    t.bigint "resolved_by_id"
    t.string "resolution", limit: 20
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_ingested_email_id"], name: "index_warehouse_items_on_agent_ingested_email_id"
    t.index ["deal_id", "resolved_at"], name: "index_warehouse_items_on_deal_id_and_resolved_at"
    t.index ["deal_id"], name: "index_warehouse_items_on_deal_id"
    t.index ["resolved_by_id"], name: "index_warehouse_items_on_resolved_by_id"
  end

  create_table "webauthn_credentials", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "external_id", null: false
    t.text "public_key", null: false
    t.bigint "sign_count", default: 0, null: false
    t.string "nickname", limit: 60, null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_webauthn_credentials_on_external_id", unique: true
    t.index ["user_id"], name: "index_webauthn_credentials_on_user_id"
  end

  create_table "website_leads", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "firm"
    t.string "role"
    t.text "message"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_campaign"
    t.string "utm_content"
    t.string "utm_term"
    t.string "landing_page"
    t.string "referrer"
    t.datetime "submitted_at", null: false
    t.string "request_ip", limit: 45
    t.string "user_agent", limit: 512
    t.text "raw_payload"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_website_leads_on_email"
    t.index ["request_ip", "submitted_at"], name: "index_website_leads_on_request_ip_and_submitted_at"
    t.index ["submitted_at"], name: "index_website_leads_on_submitted_at"
    t.index ["utm_source", "submitted_at"], name: "index_website_leads_on_utm_source_and_submitted_at"
  end

  create_table "workflow_actor_responses", force: :cascade do |t|
    t.bigint "workflow_instance_id", null: false
    t.bigint "actor_id", null: false
    t.integer "step_position", null: false
    t.string "state", null: false
    t.text "note"
    t.integer "channel", default: 0, null: false
    t.datetime "responded_at", null: false
    t.boolean "archived", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_workflow_actor_responses_on_actor_id"
    t.index ["workflow_instance_id", "step_position", "actor_id"], name: "index_wf_actor_responses_on_instance_step_actor"
    t.index ["workflow_instance_id"], name: "index_workflow_actor_responses_on_workflow_instance_id"
  end

  create_table "workflow_assignments", force: :cascade do |t|
    t.string "workflowable_type", null: false
    t.bigint "workflowable_id", null: false
    t.bigint "workflow_template_id", null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["workflow_template_id"], name: "index_workflow_assignments_on_workflow_template_id"
    t.index ["workflowable_type", "workflowable_id"], name: "index_workflow_assignments_on_workflowable", unique: true
  end

  create_table "workflow_auto_assignment_rules", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "workflowable_type", null: false
    t.bigint "workflow_template_id", null: false
    t.bigint "created_by_id"
    t.boolean "auto_launch", default: false, null: false
    t.integer "priority", default: 0, null: false
    t.text "conditions"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_workflow_auto_assignment_rules_on_created_by_id"
    t.index ["entity_id", "workflowable_type", "priority"], name: "idx_wf_auto_rules_entity_type_priority"
    t.index ["entity_id"], name: "index_workflow_auto_assignment_rules_on_entity_id"
    t.index ["workflow_template_id"], name: "index_workflow_auto_assignment_rules_on_workflow_template_id"
  end

  create_table "workflow_instances", force: :cascade do |t|
    t.bigint "workflow_template_id", null: false
    t.bigint "launched_by_id"
    t.json "template_snapshot", null: false
    t.integer "current_step_position", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "workflowable_type", null: false
    t.bigint "workflowable_id", null: false
    t.bigint "workflow_assignment_id"
    t.bigint "entity_id", null: false
    t.boolean "evaluated", default: false, null: false, comment: "True when the snapshot has a non-human step; only these are evaluated from data and ticked"
    t.json "step_results", comment: "Cache of the last evaluation per step position (status, message, link, times); never the source of truth"
    t.datetime "current_step_since", comment: "When the current step became current, stamped from the data; reminder intervals run from here"
    t.datetime "completed_at", comment: "When the instance last completed; it can reopen, and the tick stops 30 days after this"
    t.index ["entity_id"], name: "index_workflow_instances_on_entity_id"
    t.index ["evaluated", "status"], name: "index_workflow_instances_on_evaluated_and_status"
    t.index ["launched_by_id"], name: "index_workflow_instances_on_launched_by_id"
    t.index ["workflow_assignment_id"], name: "index_workflow_instances_on_workflow_assignment_id"
    t.index ["workflow_template_id"], name: "index_workflow_instances_on_workflow_template_id"
    t.index ["workflowable_type", "workflowable_id", "status"], name: "index_workflow_instances_on_workflowable_and_status"
  end

  create_table "workflow_state_changes", force: :cascade do |t|
    t.bigint "workflow_instance_id", null: false
    t.integer "step_position", null: false
    t.bigint "actor_id"
    t.string "from_state"
    t.string "to_state", null: false
    t.text "note"
    t.integer "channel", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_workflow_state_changes_on_actor_id"
    t.index ["workflow_instance_id", "step_position", "to_state", "created_at"], name: "index_workflow_state_changes_on_instance_position_state_time"
    t.index ["workflow_instance_id", "step_position"], name: "index_wf_state_changes_on_instance_and_step"
    t.index ["workflow_instance_id"], name: "index_workflow_state_changes_on_workflow_instance_id"
  end

  create_table "workflow_step_actors", force: :cascade do |t|
    t.bigint "workflow_step_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_workflow_step_actors_on_user_id"
    t.index ["workflow_step_id", "user_id"], name: "index_workflow_step_actors_unique", unique: true
    t.index ["workflow_step_id"], name: "index_workflow_step_actors_on_workflow_step_id"
  end

  create_table "workflow_steps", force: :cascade do |t|
    t.bigint "workflow_template_id", null: false
    t.integer "position", null: false
    t.string "name", null: false
    t.text "description"
    t.string "states", default: "Approved,Rejected,Needs Info", null: false
    t.integer "quorum_rule", default: 0, null: false
    t.integer "on_reject_rule", default: 0, null: false
    t.integer "on_reject_target_step"
    t.integer "reminder_interval_days"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "notify_on_activation", default: true, null: false
    t.integer "kind", default: 0, null: false, comment: "How the step completes: 0=human (votes), 1=system (data check), 2=acknowledge (one confirmation)"
    t.string "check_key", limit: 100, comment: "Registered check deciding a system/acknowledge step, e.g. capital_call.approve_notices"
    t.string "skip_key", limit: 100, comment: "Registered check that makes the step not applicable when true"
    t.bigint "owner_user_id", comment: "User reminded when a system/acknowledge step stalls; NULL = the record's default owner (e.g. the call's creator)"
    t.string "unlocks", comment: "CSV of button labels this step unlocks once passed or not applicable"
    t.boolean "keep_on_regress", default: false, null: false, comment: "Keep this step's sign-offs when an undoing action moves the workflow back before it"
    t.index ["owner_user_id"], name: "index_workflow_steps_on_owner_user_id"
    t.index ["workflow_template_id", "position"], name: "index_workflow_steps_on_template_and_position", unique: true
    t.index ["workflow_template_id"], name: "index_workflow_steps_on_workflow_template_id"
  end

  create_table "workflow_templates", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "reminder_interval_days"
    t.boolean "attach_document_in_email", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "workflowable_type"
    t.string "gated_button_labels"
    t.string "system_key", limit: 50, comment: "Identity of a seeded template (capital_call_full, capital_call_light) so re-seeding finds it after a rename"
    t.boolean "enabled", default: true, null: false, comment: "False stops the template being assigned or launched on new records; workflows already running keep going"
    t.boolean "notify_by_email", default: true, null: false, comment: "Send workflow emails (step activation, reminders, review needed, journey complete) for this template"
    t.boolean "notify_by_whatsapp", default: false, null: false, comment: "Also send workflow messages on WhatsApp — only ever to employees of the entity"
    t.index ["entity_id", "system_key"], name: "index_workflow_templates_on_entity_id_and_system_key", unique: true
    t.index ["entity_id"], name: "index_workflow_templates_on_entity_id"
  end

  create_table "zoho_sign_connections", force: :cascade do |t|
    t.bigint "entity_id", null: false
    t.string "region", limit: 10, null: false
    t.string "client_id", limit: 100, null: false
    t.text "client_secret", null: false
    t.text "refresh_token", null: false
    t.string "status", limit: 20, default: "connected", null: false
    t.datetime "connected_at", null: false
    t.datetime "last_verified_at"
    t.datetime "last_webhook_at"
    t.string "last_error"
    t.string "webhook_token", limit: 40, null: false
    t.text "webhook_secret", null: false
    t.datetime "webhook_secret_revealed_at"
    t.bigint "connected_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["connected_by_id"], name: "index_zoho_sign_connections_on_connected_by_id"
    t.index ["entity_id"], name: "index_zoho_sign_connections_on_entity_id", unique: true
    t.index ["webhook_token"], name: "index_zoho_sign_connections_on_webhook_token", unique: true
  end

  add_foreign_key "access_rights", "entities"
  add_foreign_key "access_rights", "investors", column: "access_to_investor_id"
  add_foreign_key "access_rights", "users"
  add_foreign_key "access_rights", "users", column: "granted_by_id"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "agent_charts", "entities"
  add_foreign_key "agent_chat_message_feedbacks", "agent_chat_messages"
  add_foreign_key "agent_chat_message_feedbacks", "entities"
  add_foreign_key "agent_chat_message_feedbacks", "users"
  add_foreign_key "agent_chat_message_feedbacks", "users", column: "reviewed_by_id"
  add_foreign_key "agent_chat_messages", "agent_chat_sessions"
  add_foreign_key "agent_chat_sessions", "support_agents"
  add_foreign_key "agent_chat_sessions", "users", column: "analyst_id"
  add_foreign_key "agent_chat_sessions", "users", column: "support_user_id"
  add_foreign_key "agent_execution_logs", "agent_schedules"
  add_foreign_key "agent_execution_logs", "entities"
  add_foreign_key "agent_execution_logs", "support_agents"
  add_foreign_key "agent_execution_logs", "users", column: "triggered_by_id"
  add_foreign_key "agent_ingested_emails", "deals"
  add_foreign_key "agent_ingested_emails", "users", column: "sender_user_id"
  add_foreign_key "agent_outbox_approvals", "entities"
  add_foreign_key "agent_outbox_approvals", "users"
  add_foreign_key "agent_outbox_approvals", "webauthn_credentials", on_delete: :nullify
  add_foreign_key "agent_outbox_messages", "agent_outbox_approvals", column: "approval_id"
  add_foreign_key "agent_outbox_messages", "entities"
  add_foreign_key "agent_outbox_messages", "funds"
  add_foreign_key "agent_outbox_messages", "investors"
  add_foreign_key "agent_outbox_messages", "users", column: "requested_by_id"
  add_foreign_key "agent_schedules", "entities"
  add_foreign_key "agent_schedules", "support_agents"
  add_foreign_key "agent_schedules", "users", column: "created_by_id"
  add_foreign_key "aggregate_portfolio_investments", "entities"
  add_foreign_key "aggregate_portfolio_investments", "folders", column: "document_folder_id"
  add_foreign_key "aggregate_portfolio_investments", "form_types"
  add_foreign_key "aggregate_portfolio_investments", "funds"
  add_foreign_key "aggregate_portfolio_investments", "investment_instruments"
  add_foreign_key "aggregate_portfolio_investments", "investors", column: "portfolio_company_id"
  add_foreign_key "ai_checks", "ai_rules"
  add_foreign_key "ai_checks", "entities"
  add_foreign_key "ai_kpi_shadow_runs", "documents"
  add_foreign_key "ai_kpi_shadow_runs", "entities"
  add_foreign_key "ai_portfolio_reports", "folders"
  add_foreign_key "ai_portfolio_reports", "investment_criteria_templates"
  add_foreign_key "ai_presentations", "entities"
  add_foreign_key "ai_report_sections", "ai_portfolio_reports"
  add_foreign_key "ai_rules", "entities"
  add_foreign_key "allocation_group_run_items", "allocation_group_runs"
  add_foreign_key "allocation_group_run_items", "allocation_run_templates"
  add_foreign_key "allocation_group_run_items", "allocation_runs"
  add_foreign_key "allocation_group_run_items", "funds"
  add_foreign_key "allocation_group_runs", "allocation_group_runs", column: "resumed_from_id"
  add_foreign_key "allocation_group_runs", "allocation_run_template_groups"
  add_foreign_key "allocation_group_runs", "entities"
  add_foreign_key "allocation_group_runs", "users"
  add_foreign_key "allocation_run_formula_stats", "allocation_runs"
  add_foreign_key "allocation_run_formula_stats", "entities"
  add_foreign_key "allocation_run_formula_stats", "funds"
  add_foreign_key "allocation_run_replaced_entries", "allocation_runs", column: "replaced_by_run_id"
  add_foreign_key "allocation_run_replaced_entries", "entities"
  add_foreign_key "allocation_run_replaced_entries", "funds"
  add_foreign_key "allocation_run_reports", "allocation_runs"
  add_foreign_key "allocation_run_reports", "entities"
  add_foreign_key "allocation_run_reports", "funds"
  add_foreign_key "allocation_run_reports", "users"
  add_foreign_key "allocation_run_template_group_items", "allocation_run_template_groups"
  add_foreign_key "allocation_run_template_group_items", "allocation_run_templates"
  add_foreign_key "allocation_run_template_groups", "entities"
  add_foreign_key "allocation_run_template_groups", "users"
  add_foreign_key "allocation_run_templates", "documents", column: "statement_document_id"
  add_foreign_key "allocation_run_templates", "entities"
  add_foreign_key "allocation_run_templates", "funds"
  add_foreign_key "allocation_run_templates", "users"
  add_foreign_key "allocation_runs", "entities"
  add_foreign_key "allocation_runs", "funds"
  add_foreign_key "allocation_runs", "users"
  add_foreign_key "allocations", "entities"
  add_foreign_key "allocations", "folders", column: "document_folder_id"
  add_foreign_key "allocations", "form_types"
  add_foreign_key "allocations", "interests"
  add_foreign_key "allocations", "offers"
  add_foreign_key "allocations", "secondary_sales"
  add_foreign_key "aml_reports", "entities"
  add_foreign_key "aml_reports", "folders", column: "document_folder_id"
  add_foreign_key "aml_reports", "investor_kycs"
  add_foreign_key "aml_reports", "investors"
  add_foreign_key "api_tokens", "devise_api_tokens"
  add_foreign_key "api_tokens", "users"
  add_foreign_key "approval_makers", "entities"
  add_foreign_key "approval_makers", "users"
  add_foreign_key "approval_responses", "approvals"
  add_foreign_key "approval_responses", "entities"
  add_foreign_key "approval_responses", "entities", column: "response_entity_id"
  add_foreign_key "approval_responses", "folders", column: "document_folder_id"
  add_foreign_key "approval_responses", "form_types"
  add_foreign_key "approval_responses", "investors"
  add_foreign_key "approval_responses", "users", column: "response_user_id"
  add_foreign_key "approvals", "entities"
  add_foreign_key "approvals", "folders", column: "document_folder_id"
  add_foreign_key "assistant_tasks", "entities"
  add_foreign_key "assistant_tasks", "users"
  add_foreign_key "bank_detail_changes", "entities"
  add_foreign_key "bank_detail_changes", "investor_kycs"
  add_foreign_key "bank_detail_changes", "users", column: "changed_by_id"
  add_foreign_key "bank_detail_changes", "users", column: "confirmed_by_id"
  add_foreign_key "benchmark_rates", "entities"
  add_foreign_key "call_fees", "capital_calls"
  add_foreign_key "call_fees", "entities"
  add_foreign_key "call_fees", "funds"
  add_foreign_key "capital_calls", "entities"
  add_foreign_key "capital_calls", "folders", column: "document_folder_id"
  add_foreign_key "capital_calls", "funds"
  add_foreign_key "capital_calls", "users", column: "approved_by_user_id"
  add_foreign_key "capital_commitments", "entities"
  add_foreign_key "capital_commitments", "exchange_rates"
  add_foreign_key "capital_commitments", "folders", column: "document_folder_id"
  add_foreign_key "capital_commitments", "funds"
  add_foreign_key "capital_commitments", "funds", column: "feeder_fund_id"
  add_foreign_key "capital_commitments", "investor_kycs"
  add_foreign_key "capital_commitments", "investors"
  add_foreign_key "capital_commitments", "users", column: "investor_signatory_id"
  add_foreign_key "capital_distribution_payments", "capital_commitments"
  add_foreign_key "capital_distribution_payments", "capital_distributions"
  add_foreign_key "capital_distribution_payments", "entities"
  add_foreign_key "capital_distribution_payments", "exchange_rates"
  add_foreign_key "capital_distribution_payments", "folders", column: "document_folder_id"
  add_foreign_key "capital_distribution_payments", "form_types"
  add_foreign_key "capital_distribution_payments", "funds"
  add_foreign_key "capital_distribution_payments", "investors"
  add_foreign_key "capital_distributions", "capital_commitments"
  add_foreign_key "capital_distributions", "entities"
  add_foreign_key "capital_distributions", "folders", column: "document_folder_id"
  add_foreign_key "capital_distributions", "form_types"
  add_foreign_key "capital_distributions", "funds"
  add_foreign_key "capital_distributions", "users", column: "approved_by_user_id"
  add_foreign_key "capital_remittance_payments", "capital_remittances"
  add_foreign_key "capital_remittance_payments", "entities"
  add_foreign_key "capital_remittance_payments", "exchange_rates"
  add_foreign_key "capital_remittance_payments", "form_types"
  add_foreign_key "capital_remittance_payments", "funds"
  add_foreign_key "capital_remittances", "capital_calls"
  add_foreign_key "capital_remittances", "capital_commitments"
  add_foreign_key "capital_remittances", "entities"
  add_foreign_key "capital_remittances", "exchange_rates"
  add_foreign_key "capital_remittances", "folders", column: "document_folder_id"
  add_foreign_key "capital_remittances", "funds"
  add_foreign_key "capital_remittances", "investors"
  add_foreign_key "chats", "ruby_llm_models"
  add_foreign_key "ci_profiles", "entities"
  add_foreign_key "ci_profiles", "funds"
  add_foreign_key "ci_track_records", "entities"
  add_foreign_key "ci_track_records", "investment_opportunities"
  add_foreign_key "ci_widgets", "entities"
  add_foreign_key "ci_widgets", "investment_opportunities"
  add_foreign_key "ckyc_connections", "entities"
  add_foreign_key "ckyc_identities", "entities"
  add_foreign_key "ckyc_submissions", "ckyc_identities"
  add_foreign_key "ckyc_submissions", "entities"
  add_foreign_key "ckyc_submissions", "investor_kycs"
  add_foreign_key "commitment_adjustments", "capital_commitments"
  add_foreign_key "commitment_adjustments", "entities"
  add_foreign_key "commitment_adjustments", "exchange_rates"
  add_foreign_key "commitment_adjustments", "funds"
  add_foreign_key "compliance_check_drafts", "compliance_pack_versions"
  add_foreign_key "compliance_check_drafts", "entities"
  add_foreign_key "compliance_check_drafts", "users"
  add_foreign_key "compliance_duties", "entities"
  add_foreign_key "compliance_duties", "fund_compliance_packs"
  add_foreign_key "compliance_entity_setups", "entities"
  add_foreign_key "compliance_pack_versions", "compliance_packs"
  add_foreign_key "compliance_packs", "entities"
  add_foreign_key "compliance_register_items", "entities"
  add_foreign_key "compliance_register_items", "fund_compliance_packs"
  add_foreign_key "compliance_register_items", "funds"
  add_foreign_key "compliance_requests", "entities"
  add_foreign_key "compliance_results", "compliance_runs"
  add_foreign_key "compliance_results", "entities"
  add_foreign_key "compliance_results", "fund_compliance_packs"
  add_foreign_key "compliance_runs", "entities"
  add_foreign_key "compliance_runs", "funds"
  add_foreign_key "corporate_action_suggestions", "entities"
  add_foreign_key "corporate_action_suggestions", "investment_instruments"
  add_foreign_key "corporate_action_suggestions", "stock_adjustments"
  add_foreign_key "corporate_action_suggestions", "users", column: "resolved_by_id"
  add_foreign_key "custom_notifications", "entities"
  add_foreign_key "custom_notifications", "folders", column: "document_folder_id"
  add_foreign_key "customer_support_escalations", "agent_chat_sessions"
  add_foreign_key "customer_support_escalations", "entities"
  add_foreign_key "customer_support_escalations", "users"
  add_foreign_key "customer_support_escalations", "users", column: "resolved_by_id"
  add_foreign_key "dashboard_widgets", "entities"
  add_foreign_key "deal_activities", "deal_investors"
  add_foreign_key "deal_activities", "deals"
  add_foreign_key "deal_activities", "folders", column: "document_folder_id"
  add_foreign_key "deal_docs", "deal_activities"
  add_foreign_key "deal_docs", "deal_investors"
  add_foreign_key "deal_docs", "deals"
  add_foreign_key "deal_docs", "users"
  add_foreign_key "deal_ingest_addresses", "deals"
  add_foreign_key "deal_investors", "deal_activities"
  add_foreign_key "deal_investors", "deals"
  add_foreign_key "deal_investors", "entities"
  add_foreign_key "deal_investors", "folders", column: "document_folder_id"
  add_foreign_key "deal_investors", "form_types"
  add_foreign_key "deal_investors", "investor_kycs"
  add_foreign_key "deal_investors", "investors"
  add_foreign_key "dealing_dates", "capital_calls", column: "subscription_call_id"
  add_foreign_key "dealing_dates", "capital_distributions", column: "redemption_distribution_id"
  add_foreign_key "dealing_dates", "entities"
  add_foreign_key "dealing_dates", "funds"
  add_foreign_key "dealing_dates", "users", column: "closed_by_id"
  add_foreign_key "dealing_dates", "users", column: "confirmed_by_id"
  add_foreign_key "dealing_fills", "capital_distribution_payments"
  add_foreign_key "dealing_fills", "capital_remittances"
  add_foreign_key "dealing_fills", "dealing_dates"
  add_foreign_key "dealing_fills", "dealing_orders"
  add_foreign_key "dealing_fills", "documents"
  add_foreign_key "dealing_fills", "entities"
  add_foreign_key "dealing_fills", "fund_navs"
  add_foreign_key "dealing_fills", "fund_units"
  add_foreign_key "dealing_fills", "funds"
  add_foreign_key "dealing_orders", "capital_commitments"
  add_foreign_key "dealing_orders", "capital_remittances"
  add_foreign_key "dealing_orders", "dealing_dates"
  add_foreign_key "dealing_orders", "entities"
  add_foreign_key "dealing_orders", "funds"
  add_foreign_key "dealing_orders", "investor_kycs"
  add_foreign_key "dealing_orders", "investors"
  add_foreign_key "dealing_orders", "users", column: "accepted_by_id"
  add_foreign_key "dealing_orders", "users", column: "amount_reduced_by_id"
  add_foreign_key "dealing_orders", "users", column: "cancelled_by_id"
  add_foreign_key "dealing_orders", "users", column: "entered_by_id"
  add_foreign_key "dealing_orders", "users", column: "signatory_verified_by_id"
  add_foreign_key "deals", "deals", column: "clone_from_id"
  add_foreign_key "deals", "entities"
  add_foreign_key "deals", "folders", column: "data_room_folder_id"
  add_foreign_key "deals", "folders", column: "document_folder_id"
  add_foreign_key "deals", "form_types"
  add_foreign_key "deals", "form_types", column: "individual_kyc_form_type_id"
  add_foreign_key "deals", "form_types", column: "non_individual_kyc_form_type_id"
  add_foreign_key "derivative_contracts", "documents", column: "agreement_document_id"
  add_foreign_key "derivative_contracts", "entities"
  add_foreign_key "derivative_contracts", "funds"
  add_foreign_key "derivative_contracts", "investment_instruments", column: "underlying_instrument_id"
  add_foreign_key "derivative_events", "derivative_contracts"
  add_foreign_key "derivative_events", "entities"
  add_foreign_key "derivative_events", "funds"
  add_foreign_key "derivative_events", "import_uploads"
  add_foreign_key "derivative_events", "portfolio_investments"
  add_foreign_key "distribution_action_proposals", "entities"
  add_foreign_key "distribution_action_proposals", "users"
  add_foreign_key "distribution_action_proposals", "webauthn_credentials", on_delete: :nullify
  add_foreign_key "doc_check_results", "doc_check_runs", on_delete: :cascade
  add_foreign_key "doc_check_results", "doc_checks", on_delete: :nullify
  add_foreign_key "doc_check_results", "entities"
  add_foreign_key "doc_check_results", "users", column: "resolved_by_id", on_delete: :nullify
  add_foreign_key "doc_check_runs", "entities"
  add_foreign_key "doc_check_runs", "users", on_delete: :nullify
  add_foreign_key "doc_checks", "entities"
  add_foreign_key "doc_shares", "documents"
  add_foreign_key "document_comments", "documents"
  add_foreign_key "document_comments", "entities"
  add_foreign_key "document_comments", "users"
  add_foreign_key "document_facts", "document_readings"
  add_foreign_key "document_facts", "entities"
  add_foreign_key "document_facts", "users", column: "confirmed_by_id"
  add_foreign_key "document_page_reads", "documents"
  add_foreign_key "document_page_reads", "entities"
  add_foreign_key "document_readings", "documents"
  add_foreign_key "document_readings", "entities"
  add_foreign_key "document_signoffs", "documents"
  add_foreign_key "document_signoffs", "entities"
  add_foreign_key "documents", "folders"
  add_foreign_key "documents", "form_types"
  add_foreign_key "documents", "users"
  add_foreign_key "documents", "users", column: "approved_by_id"
  add_foreign_key "e_signatures", "documents"
  add_foreign_key "e_signatures", "entities"
  add_foreign_key "e_signatures", "users"
  add_foreign_key "entities", "folders", column: "root_folder_id"
  add_foreign_key "entity_settings", "entities"
  add_foreign_key "esign_logs", "documents"
  add_foreign_key "esign_logs", "entities"
  add_foreign_key "event_attendees", "events"
  add_foreign_key "event_attendees", "users"
  add_foreign_key "events", "entities"
  add_foreign_key "evergreen_class_terms", "entities"
  add_foreign_key "evergreen_class_terms", "evergreen_fund_settings"
  add_foreign_key "evergreen_class_terms", "funds"
  add_foreign_key "evergreen_fund_settings", "documents", column: "contract_note_template_id"
  add_foreign_key "evergreen_fund_settings", "documents", column: "redemption_advice_template_id"
  add_foreign_key "evergreen_fund_settings", "entities"
  add_foreign_key "evergreen_fund_settings", "funds"
  add_foreign_key "evergreen_fund_settings", "users", column: "enabled_by_id"
  add_foreign_key "evergreen_fund_settings", "workflow_templates", column: "redemption_journey_template_id"
  add_foreign_key "evergreen_fund_settings", "workflow_templates", column: "subscription_journey_template_id"
  add_foreign_key "evergreen_notification_logs", "entities"
  add_foreign_key "evergreen_notification_logs", "funds"
  add_foreign_key "exchange_rates", "entities"
  add_foreign_key "exchange_rates", "folders", column: "document_folder_id"
  add_foreign_key "exchange_rates", "import_uploads"
  add_foreign_key "excused_investors", "aggregate_portfolio_investments"
  add_foreign_key "excused_investors", "capital_commitments"
  add_foreign_key "excused_investors", "entities"
  add_foreign_key "excused_investors", "funds"
  add_foreign_key "excused_investors", "investors", column: "portfolio_company_id"
  add_foreign_key "excused_investors", "portfolio_investments"
  add_foreign_key "expression_of_interests", "entities"
  add_foreign_key "expression_of_interests", "entities", column: "eoi_entity_id"
  add_foreign_key "expression_of_interests", "folders", column: "document_folder_id"
  add_foreign_key "expression_of_interests", "form_types"
  add_foreign_key "expression_of_interests", "investment_opportunities"
  add_foreign_key "expression_of_interests", "investor_kycs"
  add_foreign_key "expression_of_interests", "investors"
  add_foreign_key "expression_of_interests", "users"
  add_foreign_key "expression_of_interests", "users", column: "investor_signatory_id"
  add_foreign_key "faq_threads", "users"
  add_foreign_key "favorites", "entities"
  add_foreign_key "favorites", "reports"
  add_foreign_key "favorites", "users"
  add_foreign_key "fees", "entities"
  add_foreign_key "financial_statement_accounts", "entities"
  add_foreign_key "financial_statement_accounts", "funds"
  add_foreign_key "financial_statement_definitions", "entities"
  add_foreign_key "financial_statement_definitions", "funds"
  add_foreign_key "financial_statement_layout_rows", "entities"
  add_foreign_key "financial_statement_layout_rows", "financial_statement_accounts"
  add_foreign_key "financial_statement_layout_rows", "financial_statement_definitions"
  add_foreign_key "financial_statement_layout_rows", "funds"
  add_foreign_key "financial_statement_mapping_rules", "entities"
  add_foreign_key "financial_statement_mapping_rules", "financial_statement_accounts"
  add_foreign_key "financial_statement_mapping_rules", "funds"
  add_foreign_key "financial_statement_mapping_suggestions", "entities"
  add_foreign_key "financial_statement_mapping_suggestions", "funds"
  add_foreign_key "financial_statement_mapping_suggestions", "users"
  add_foreign_key "financial_statement_settings", "entities"
  add_foreign_key "financial_statement_settings", "funds"
  add_foreign_key "financial_statements", "allocation_runs", column: "accounting_allocation_run_id", on_delete: :nullify
  add_foreign_key "financial_statements", "allocation_runs", column: "statements_allocation_run_id", on_delete: :nullify
  add_foreign_key "financial_statements", "entities"
  add_foreign_key "financial_statements", "funds"
  add_foreign_key "financial_statements", "users", column: "locked_by_id"
  add_foreign_key "folders", "entities"
  add_foreign_key "form_custom_fields", "form_types"
  add_foreign_key "form_types", "entities"
  add_foreign_key "fund_borrowing_repayments", "entities"
  add_foreign_key "fund_borrowing_repayments", "fund_borrowings"
  add_foreign_key "fund_borrowing_repayments", "users"
  add_foreign_key "fund_borrowing_repayments", "users", column: "reversed_by_id"
  add_foreign_key "fund_borrowings", "entities"
  add_foreign_key "fund_borrowings", "fund_facilities"
  add_foreign_key "fund_borrowings", "funds"
  add_foreign_key "fund_borrowings", "users"
  add_foreign_key "fund_borrowings", "users", column: "reversed_by_id"
  add_foreign_key "fund_compliance_packs", "compliance_pack_versions"
  add_foreign_key "fund_compliance_packs", "compliance_packs"
  add_foreign_key "fund_compliance_packs", "entities"
  add_foreign_key "fund_compliance_packs", "funds"
  add_foreign_key "fund_facilities", "entities"
  add_foreign_key "fund_facilities", "funds"
  add_foreign_key "fund_facilities", "users"
  add_foreign_key "fund_formulas", "entities"
  add_foreign_key "fund_formulas", "funds"
  add_foreign_key "fund_ledger_account_settings", "entities"
  add_foreign_key "fund_ledger_account_settings", "financial_statement_accounts", column: "settles_against_account_id"
  add_foreign_key "fund_ledger_account_settings", "financial_statement_accounts", on_delete: :cascade
  add_foreign_key "fund_ledger_account_settings", "funds"
  add_foreign_key "fund_ledger_journal_lines", "entities"
  add_foreign_key "fund_ledger_journal_lines", "financial_statement_accounts"
  add_foreign_key "fund_ledger_journal_lines", "fund_ledger_journals", on_delete: :cascade
  add_foreign_key "fund_ledger_journal_lines", "funds"
  add_foreign_key "fund_ledger_journals", "entities"
  add_foreign_key "fund_ledger_journals", "folders", column: "document_folder_id"
  add_foreign_key "fund_ledger_journals", "fund_ledger_journals", column: "reversal_of_id"
  add_foreign_key "fund_ledger_journals", "funds"
  add_foreign_key "fund_ledger_journals", "users", column: "approved_by_id"
  add_foreign_key "fund_ledger_settings", "entities"
  add_foreign_key "fund_ledger_settings", "funds"
  add_foreign_key "fund_ledger_system_accounts", "entities"
  add_foreign_key "fund_ledger_system_accounts", "financial_statement_accounts"
  add_foreign_key "fund_ledger_system_accounts", "funds"
  add_foreign_key "fund_navs", "entities"
  add_foreign_key "fund_navs", "funds"
  add_foreign_key "fund_navs", "users", column: "approved_by_id"
  add_foreign_key "fund_navs", "users", column: "prepared_by_id"
  add_foreign_key "fund_ratio_run_templates", "entities"
  add_foreign_key "fund_ratio_run_templates", "funds", column: "anchor_fund_id"
  add_foreign_key "fund_ratio_run_templates", "users"
  add_foreign_key "fund_ratio_runs", "entities"
  add_foreign_key "fund_ratio_runs", "fund_ratio_run_templates"
  add_foreign_key "fund_ratio_runs", "funds", column: "anchor_fund_id"
  add_foreign_key "fund_ratio_runs", "users"
  add_foreign_key "fund_ratio_workings", "fund_ratios", on_delete: :cascade
  add_foreign_key "fund_ratios", "capital_commitments"
  add_foreign_key "fund_ratios", "entities"
  add_foreign_key "fund_ratios", "form_types"
  add_foreign_key "fund_ratios", "funds"
  add_foreign_key "fund_ratios", "valuations"
  add_foreign_key "fund_reports", "entities"
  add_foreign_key "fund_reports", "form_types"
  add_foreign_key "fund_reports", "funds"
  add_foreign_key "fund_scenario_assumptions", "entities"
  add_foreign_key "fund_scenario_assumptions", "fund_scenarios"
  add_foreign_key "fund_scenario_assumptions", "funds"
  add_foreign_key "fund_scenario_results", "entities"
  add_foreign_key "fund_scenario_results", "fund_scenarios"
  add_foreign_key "fund_scenario_results", "funds"
  add_foreign_key "fund_scenarios", "entities"
  add_foreign_key "fund_scenarios", "funds"
  add_foreign_key "fund_scenarios", "users"
  add_foreign_key "fund_unit_settings", "entities"
  add_foreign_key "fund_unit_settings", "form_types"
  add_foreign_key "fund_unit_settings", "funds"
  add_foreign_key "fund_unit_transfers", "capital_commitments", column: "from_commitment_id"
  add_foreign_key "fund_unit_transfers", "capital_commitments", column: "to_commitment_id"
  add_foreign_key "fund_unit_transfers", "entities"
  add_foreign_key "fund_unit_transfers", "funds"
  add_foreign_key "fund_units", "capital_commitments"
  add_foreign_key "fund_units", "entities"
  add_foreign_key "fund_units", "funds"
  add_foreign_key "fund_units", "investors"
  add_foreign_key "funding_rounds", "entities"
  add_foreign_key "funds", "entities"
  add_foreign_key "funds", "folders", column: "data_room_folder_id"
  add_foreign_key "funds", "folders", column: "document_folder_id"
  add_foreign_key "funds", "form_types", column: "individual_kyc_form_type_id"
  add_foreign_key "funds", "form_types", column: "non_individual_kyc_form_type_id"
  add_foreign_key "funds", "fund_formulas", column: "lp_allocation_fund_formula_id", on_delete: :nullify
  add_foreign_key "funds", "fund_formulas", column: "lp_fmv_fund_formula_id", on_delete: :nullify
  add_foreign_key "funds", "funds", column: "master_fund_id"
  add_foreign_key "funds", "import_uploads"
  add_foreign_key "funds", "users", column: "fund_signatory_id"
  add_foreign_key "funds", "users", column: "trustee_signatory_id"
  add_foreign_key "grid_view_preferences", "custom_grid_views"
  add_foreign_key "import_uploads", "entities"
  add_foreign_key "import_uploads", "users"
  add_foreign_key "incoming_emails", "entities"
  add_foreign_key "incoming_emails", "folders", column: "document_folder_id"
  add_foreign_key "incoming_emails", "users", column: "filed_by_user_id"
  add_foreign_key "incoming_emails", "users", column: "sender_user_id"
  add_foreign_key "integration_account_mappings", "entities"
  add_foreign_key "integration_account_mappings", "integration_connections"
  add_foreign_key "integration_connect_links", "entities"
  add_foreign_key "integration_connect_links", "integration_connections"
  add_foreign_key "integration_connect_links", "investors"
  add_foreign_key "integration_connect_links", "users", column: "sent_by_id"
  add_foreign_key "integration_connections", "entities"
  add_foreign_key "integration_connections", "users", column: "connected_by_id"
  add_foreign_key "integration_connections", "users", column: "disconnected_by_id"
  add_foreign_key "integration_connections", "users", column: "paused_by_id"
  add_foreign_key "integration_field_mappings", "entities"
  add_foreign_key "integration_field_mappings", "integration_connections"
  add_foreign_key "integration_record_links", "entities"
  add_foreign_key "integration_record_links", "integration_connections"
  add_foreign_key "integration_review_items", "entities"
  add_foreign_key "integration_review_items", "integration_connections"
  add_foreign_key "integration_review_items", "users", column: "reviewed_by_id"
  add_foreign_key "integration_showcase_runs", "entities"
  add_foreign_key "integration_showcase_runs", "users", column: "started_by_id"
  add_foreign_key "integration_showcases", "entities"
  add_foreign_key "integration_showcases", "users", column: "prepared_by_id"
  add_foreign_key "integration_simulated_api_calls", "entities"
  add_foreign_key "integration_simulated_api_calls", "integration_connections"
  add_foreign_key "integration_simulated_records", "entities"
  add_foreign_key "integration_simulated_records", "integration_connections"
  add_foreign_key "integration_simulated_records", "users", column: "created_by_id"
  add_foreign_key "integration_simulated_records", "users", column: "updated_by_id"
  add_foreign_key "integration_sync_runs", "entities"
  add_foreign_key "integration_sync_runs", "integration_connections"
  add_foreign_key "integration_sync_runs", "users", column: "created_by_id"
  add_foreign_key "interests", "folders", column: "document_folder_id"
  add_foreign_key "interests", "form_types"
  add_foreign_key "interests", "funding_rounds"
  add_foreign_key "interests", "import_uploads"
  add_foreign_key "interests", "investor_kycs"
  add_foreign_key "interests", "investors"
  add_foreign_key "interests", "secondary_sales"
  add_foreign_key "interests", "users"
  add_foreign_key "interests", "users", column: "final_agreement_user_id"
  add_foreign_key "interests", "users", column: "status_updated_by_id"
  add_foreign_key "investment_criteria_templates", "entities"
  add_foreign_key "investment_criteria_templates", "users", column: "created_by_user_id"
  add_foreign_key "investment_instruments", "entities"
  add_foreign_key "investment_instruments", "form_types"
  add_foreign_key "investment_instruments", "investors", column: "portfolio_company_id"
  add_foreign_key "investment_opportunities", "entities"
  add_foreign_key "investment_opportunities", "folders", column: "data_room_folder_id"
  add_foreign_key "investment_opportunities", "folders", column: "document_folder_id"
  add_foreign_key "investment_opportunities", "form_types"
  add_foreign_key "investment_opportunities", "form_types", column: "individual_kyc_form_type_id"
  add_foreign_key "investment_opportunities", "form_types", column: "non_individual_kyc_form_type_id"
  add_foreign_key "investments", "form_types"
  add_foreign_key "investments", "investors", column: "portfolio_company_id"
  add_foreign_key "investor_accesses", "entities", column: "investor_entity_id"
  add_foreign_key "investor_advisors", "entities"
  add_foreign_key "investor_advisors", "users"
  add_foreign_key "investor_advisors", "users", column: "created_by_id"
  add_foreign_key "investor_kpi_mappings", "entities"
  add_foreign_key "investor_kpi_mappings", "form_types"
  add_foreign_key "investor_kpi_mappings", "investors"
  add_foreign_key "investor_kycs", "entities"
  add_foreign_key "investor_kycs", "folders", column: "document_folder_id"
  add_foreign_key "investor_kycs", "form_types"
  add_foreign_key "investor_kycs", "investors"
  add_foreign_key "investor_kycs", "users", column: "investor_user_id"
  add_foreign_key "investor_kycs", "users", column: "verified_by_id"
  add_foreign_key "investor_notice_entries", "entities"
  add_foreign_key "investor_notice_entries", "entities", column: "investor_entity_id"
  add_foreign_key "investor_notice_entries", "investor_notices"
  add_foreign_key "investor_notice_entries", "investors"
  add_foreign_key "investor_notice_items", "entities"
  add_foreign_key "investor_notice_items", "investor_notices"
  add_foreign_key "investor_notices", "entities"
  add_foreign_key "investors", "folders", column: "document_folder_id"
  add_foreign_key "investors", "form_types"
  add_foreign_key "investors", "users", column: "managed_by_user_id"
  add_foreign_key "jarvis_briefing_events", "entities"
  add_foreign_key "jarvis_decks", "entities"
  add_foreign_key "jarvis_decks", "jarvis_sessions"
  add_foreign_key "jarvis_decks", "users"
  add_foreign_key "jarvis_decks", "users", column: "reviewed_by_id"
  add_foreign_key "jarvis_house_rules", "entities"
  add_foreign_key "jarvis_house_rules", "users", column: "updated_by_id"
  add_foreign_key "jarvis_lookups", "entities"
  add_foreign_key "jarvis_lookups", "jarvis_sessions"
  add_foreign_key "jarvis_lookups", "users"
  add_foreign_key "jarvis_plan_steps", "jarvis_plans"
  add_foreign_key "jarvis_plans", "entities"
  add_foreign_key "jarvis_plans", "users"
  add_foreign_key "jarvis_plans", "webauthn_credentials", on_delete: :nullify
  add_foreign_key "jarvis_sessions", "entities"
  add_foreign_key "jarvis_sessions", "users"
  add_foreign_key "jarvis_turns", "entities"
  add_foreign_key "jarvis_turns", "jarvis_sessions"
  add_foreign_key "jarvis_turns", "users"
  add_foreign_key "kanban_boards", "entities"
  add_foreign_key "kanban_cards", "entities"
  add_foreign_key "kanban_cards", "kanban_boards"
  add_foreign_key "kanban_cards", "kanban_columns"
  add_foreign_key "kanban_columns", "entities"
  add_foreign_key "kanban_columns", "kanban_boards"
  add_foreign_key "kpi_chart_settings", "entities"
  add_foreign_key "kpi_chart_settings", "investors", column: "portfolio_company_id"
  add_foreign_key "kpi_chart_settings", "users"
  add_foreign_key "kpi_reports", "entities"
  add_foreign_key "kpi_reports", "entities", column: "owner_id"
  add_foreign_key "kpi_reports", "folders", column: "document_folder_id"
  add_foreign_key "kpi_reports", "form_types"
  add_foreign_key "kpi_reports", "investors", column: "portfolio_company_id"
  add_foreign_key "kpi_reports", "users"
  add_foreign_key "kpis", "entities"
  add_foreign_key "kpis", "entities", column: "owner_id"
  add_foreign_key "kpis", "form_types"
  add_foreign_key "kpis", "investor_kpi_mappings"
  add_foreign_key "kpis", "investors", column: "portfolio_company_id"
  add_foreign_key "kpis", "kpi_reports"
  add_foreign_key "kra_connections", "entities"
  add_foreign_key "kyc_data", "entities"
  add_foreign_key "kyc_data", "investor_kycs"
  add_foreign_key "loan_covenant_tests", "documents", on_delete: :nullify
  add_foreign_key "loan_covenant_tests", "entities"
  add_foreign_key "loan_covenant_tests", "kpi_reports", on_delete: :nullify
  add_foreign_key "loan_covenant_tests", "loan_covenants"
  add_foreign_key "loan_covenant_tests", "users"
  add_foreign_key "loan_covenants", "entities"
  add_foreign_key "loan_covenants", "loans"
  add_foreign_key "loan_covenants", "users"
  add_foreign_key "loan_credit_decisions", "entities"
  add_foreign_key "loan_credit_decisions", "investment_instruments", column: "share_instrument_id", on_delete: :nullify
  add_foreign_key "loan_credit_decisions", "loan_covenant_tests"
  add_foreign_key "loan_credit_decisions", "loans"
  add_foreign_key "loan_credit_decisions", "portfolio_investments", on_delete: :nullify
  add_foreign_key "loan_credit_decisions", "users", column: "decided_by_id"
  add_foreign_key "loan_credit_decisions", "users", column: "requested_by_id"
  add_foreign_key "loan_credit_decisions", "valuations", on_delete: :nullify
  add_foreign_key "loan_daily_runs", "entities"
  add_foreign_key "loan_draws", "entities"
  add_foreign_key "loan_draws", "loans"
  add_foreign_key "loan_draws", "portfolio_investments"
  add_foreign_key "loan_draws", "users"
  add_foreign_key "loan_dues", "entities"
  add_foreign_key "loan_dues", "funds"
  add_foreign_key "loan_dues", "loan_terms_versions"
  add_foreign_key "loan_dues", "loans"
  add_foreign_key "loan_dues", "users"
  add_foreign_key "loan_period_closes", "entities"
  add_foreign_key "loan_period_closes", "fund_ledger_journals", column: "reversal_journal_id", on_delete: :nullify
  add_foreign_key "loan_period_closes", "fund_ledger_journals", on_delete: :nullify
  add_foreign_key "loan_period_closes", "funds"
  add_foreign_key "loan_period_closes", "users", column: "closed_by_id"
  add_foreign_key "loan_period_closes", "users", column: "reopen_requested_by_id"
  add_foreign_key "loan_period_closes", "users", column: "reopened_by_id"
  add_foreign_key "loan_period_closes", "users", column: "submitted_by_id"
  add_foreign_key "loan_period_figures", "loan_period_closes"
  add_foreign_key "loan_period_figures", "loans"
  add_foreign_key "loan_receipt_matches", "entities"
  add_foreign_key "loan_receipt_matches", "loan_dues"
  add_foreign_key "loan_receipt_matches", "loan_receipts"
  add_foreign_key "loan_receipts", "capital_distributions", on_delete: :nullify
  add_foreign_key "loan_receipts", "entities"
  add_foreign_key "loan_receipts", "fund_ledger_journals", on_delete: :nullify
  add_foreign_key "loan_receipts", "loan_credit_decisions"
  add_foreign_key "loan_receipts", "loan_receipts", column: "reversal_of_id"
  add_foreign_key "loan_receipts", "loans"
  add_foreign_key "loan_receipts", "portfolio_cashflows", on_delete: :nullify
  add_foreign_key "loan_receipts", "portfolio_investments", on_delete: :nullify
  add_foreign_key "loan_receipts", "users"
  add_foreign_key "loan_settings", "entities"
  add_foreign_key "loan_settings", "funds"
  add_foreign_key "loan_terms_drafts", "documents", column: "source_document_id", on_delete: :nullify
  add_foreign_key "loan_terms_drafts", "entities"
  add_foreign_key "loan_terms_drafts", "loans"
  add_foreign_key "loan_terms_drafts", "users"
  add_foreign_key "loan_terms_rounds", "entities"
  add_foreign_key "loan_terms_rounds", "loan_terms_drafts"
  add_foreign_key "loan_terms_rounds", "users"
  add_foreign_key "loan_terms_versions", "documents", column: "source_document_id"
  add_foreign_key "loan_terms_versions", "entities"
  add_foreign_key "loan_terms_versions", "investment_instruments"
  add_foreign_key "loan_terms_versions", "loan_terms_drafts"
  add_foreign_key "loan_terms_versions", "users", column: "approved_by_id"
  add_foreign_key "loans", "aggregate_portfolio_investments"
  add_foreign_key "loans", "entities"
  add_foreign_key "loans", "folders", column: "document_folder_id"
  add_foreign_key "loans", "funds"
  add_foreign_key "loans", "investment_instruments"
  add_foreign_key "loans", "investors", column: "portfolio_company_id"
  add_foreign_key "market_data_runs", "entities"
  add_foreign_key "market_data_settings", "entities"
  add_foreign_key "market_data_settings", "funds"
  add_foreign_key "messages", "chats"
  add_foreign_key "mobile_devices", "devise_api_tokens", on_delete: :nullify
  add_foreign_key "mobile_devices", "users"
  add_foreign_key "mobile_push_deliveries", "mobile_devices", on_delete: :cascade
  add_foreign_key "mobile_push_deliveries", "noticed_notifications", on_delete: :cascade
  add_foreign_key "nda_acceptances", "entities"
  add_foreign_key "nda_acceptances", "investors"
  add_foreign_key "nda_acceptances", "nda_configs"
  add_foreign_key "nda_acceptances", "users"
  add_foreign_key "nda_config_versions", "nda_configs", on_delete: :cascade
  add_foreign_key "nda_config_versions", "users", column: "uploaded_by_id"
  add_foreign_key "nda_exemptions", "nda_configs"
  add_foreign_key "nda_exemptions", "users"
  add_foreign_key "nda_exemptions", "users", column: "exempted_by_id"
  add_foreign_key "nda_signatories", "nda_configs"
  add_foreign_key "nda_signatories", "users"
  add_foreign_key "nda_signatories", "users", column: "tagged_by_id"
  add_foreign_key "nudges", "entities"
  add_foreign_key "nudges", "users"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_openid_requests", "oauth_access_grants", column: "access_grant_id", on_delete: :cascade
  add_foreign_key "obligation_fulfillments", "entities"
  add_foreign_key "obligation_fulfillments", "side_letter_obligations"
  add_foreign_key "obligation_reminders", "entities"
  add_foreign_key "obligation_reminders", "side_letter_obligations"
  add_foreign_key "offers", "entities"
  add_foreign_key "offers", "folders", column: "document_folder_id"
  add_foreign_key "offers", "form_types"
  add_foreign_key "offers", "interests"
  add_foreign_key "offers", "secondary_sales"
  add_foreign_key "offers", "users"
  add_foreign_key "offers", "users", column: "final_agreement_user_id"
  add_foreign_key "otp_deliveries", "users"
  add_foreign_key "payments", "entities"
  add_foreign_key "payments", "users"
  add_foreign_key "permissions", "entities"
  add_foreign_key "permissions", "users"
  add_foreign_key "permissions", "users", column: "granted_by_id"
  add_foreign_key "phone_change_requests", "users"
  add_foreign_key "phone_change_requests", "users", column: "requested_by_id"
  add_foreign_key "portfolio_attributions", "entities"
  add_foreign_key "portfolio_attributions", "funds"
  add_foreign_key "portfolio_attributions", "portfolio_investments", column: "bought_pi_id"
  add_foreign_key "portfolio_attributions", "portfolio_investments", column: "sold_pi_id"
  add_foreign_key "portfolio_cashflows", "aggregate_portfolio_investments"
  add_foreign_key "portfolio_cashflows", "entities"
  add_foreign_key "portfolio_cashflows", "folders", column: "document_folder_id"
  add_foreign_key "portfolio_cashflows", "form_types"
  add_foreign_key "portfolio_cashflows", "funds"
  add_foreign_key "portfolio_cashflows", "investment_instruments"
  add_foreign_key "portfolio_cashflows", "investors", column: "portfolio_company_id"
  add_foreign_key "portfolio_investments", "capital_commitments"
  add_foreign_key "portfolio_investments", "capital_distributions"
  add_foreign_key "portfolio_investments", "entities"
  add_foreign_key "portfolio_investments", "exchange_rates"
  add_foreign_key "portfolio_investments", "folders", column: "document_folder_id"
  add_foreign_key "portfolio_investments", "form_types"
  add_foreign_key "portfolio_investments", "funds"
  add_foreign_key "portfolio_investments", "investment_instruments"
  add_foreign_key "portfolio_investments", "investors", column: "portfolio_company_id"
  add_foreign_key "portfolio_investments", "valuations"
  add_foreign_key "portfolio_report_drafts", "documents", column: "generated_document_id"
  add_foreign_key "portfolio_report_drafts", "investors", column: "portfolio_company_id"
  add_foreign_key "portfolio_report_drafts", "portfolio_report_templates"
  add_foreign_key "portfolio_report_drafts", "portfolio_reports"
  add_foreign_key "portfolio_report_drafts", "users"
  add_foreign_key "portfolio_report_extracts", "entities"
  add_foreign_key "portfolio_report_extracts", "investors", column: "portfolio_company_id"
  add_foreign_key "portfolio_report_extracts", "portfolio_report_sections"
  add_foreign_key "portfolio_report_extracts", "portfolio_reports"
  add_foreign_key "portfolio_report_sections", "portfolio_reports"
  add_foreign_key "portfolio_report_templates", "documents", column: "style_document_id"
  add_foreign_key "portfolio_report_templates", "portfolio_reports"
  add_foreign_key "portfolio_reports", "entities"
  add_foreign_key "portfolio_reports", "folders", column: "document_folder_id"
  add_foreign_key "portfolio_scenarios", "entities"
  add_foreign_key "portfolio_scenarios", "funds"
  add_foreign_key "portfolio_scenarios", "users"
  add_foreign_key "quick_link_steps", "quick_links"
  add_foreign_key "quick_links", "entities"
  add_foreign_key "ratio_formulas", "entities"
  add_foreign_key "ratio_formulas", "funds"
  add_foreign_key "record_email_addresses", "entities"
  add_foreign_key "reminders", "entities"
  add_foreign_key "report_insights", "entities"
  add_foreign_key "report_insights", "reports"
  add_foreign_key "report_schedules", "reports"
  add_foreign_key "reports", "entities"
  add_foreign_key "reports", "users"
  add_foreign_key "rm_mappings", "entities"
  add_foreign_key "rm_mappings", "entities", column: "rm_entity_id"
  add_foreign_key "rm_mappings", "investors"
  add_foreign_key "rm_mappings", "investors", column: "rm_id"
  add_foreign_key "scenario_investments", "entities"
  add_foreign_key "scenario_investments", "funds"
  add_foreign_key "scenario_investments", "investment_instruments"
  add_foreign_key "scenario_investments", "investors", column: "portfolio_company_id"
  add_foreign_key "scenario_investments", "portfolio_scenarios"
  add_foreign_key "scenario_investments", "users"
  add_foreign_key "secondary_sales", "entities"
  add_foreign_key "secondary_sales", "folders", column: "data_room_folder_id"
  add_foreign_key "secondary_sales", "folders", column: "document_folder_id"
  add_foreign_key "secondary_sales", "form_types"
  add_foreign_key "secondary_sales", "form_types", column: "individual_kyc_form_type_id"
  add_foreign_key "secondary_sales", "form_types", column: "interest_form_type_id"
  add_foreign_key "secondary_sales", "form_types", column: "non_individual_kyc_form_type_id"
  add_foreign_key "secondary_sales", "form_types", column: "offer_form_type_id"
  add_foreign_key "secondary_sales", "form_types", column: "secondary_sale_form_type_id"
  add_foreign_key "shareholder_positions", "entities"
  add_foreign_key "shareholder_positions", "funds"
  add_foreign_key "shareholder_positions", "import_uploads"
  add_foreign_key "shareholder_positions", "investors"
  add_foreign_key "shareholder_positions", "investors", column: "portfolio_company_id"
  add_foreign_key "side_letter_obligations", "entities"
  add_foreign_key "side_letter_obligations", "side_letters"
  add_foreign_key "side_letters", "capital_commitments"
  add_foreign_key "side_letters", "documents"
  add_foreign_key "side_letters", "entities"
  add_foreign_key "slack_apps", "entities"
  add_foreign_key "slack_apps", "users", column: "saved_by_id"
  add_foreign_key "stamp_papers", "entities"
  add_foreign_key "stock_adjustments", "entities"
  add_foreign_key "stock_adjustments", "investment_instruments"
  add_foreign_key "stock_adjustments", "investors", column: "portfolio_company_id"
  add_foreign_key "stock_adjustments", "users"
  add_foreign_key "stock_conversions", "entities"
  add_foreign_key "stock_conversions", "funds"
  add_foreign_key "stock_conversions", "investment_instruments", column: "from_instrument_id"
  add_foreign_key "stock_conversions", "investment_instruments", column: "to_instrument_id"
  add_foreign_key "stock_conversions", "portfolio_investments", column: "from_portfolio_investment_id"
  add_foreign_key "stock_conversions", "portfolio_investments", column: "to_portfolio_investment_id"
  add_foreign_key "support_agent_reports", "support_agents"
  add_foreign_key "support_agents", "entities"
  add_foreign_key "support_agents", "folders", column: "document_folder_id"
  add_foreign_key "support_agents", "form_types"
  add_foreign_key "support_client_mappings", "entities"
  add_foreign_key "support_client_mappings", "users"
  add_foreign_key "support_console_queries", "agent_chat_messages", on_delete: :nullify
  add_foreign_key "support_console_queries", "agent_chat_sessions", on_delete: :nullify
  add_foreign_key "support_console_queries", "entities"
  add_foreign_key "support_console_queries", "users"
  add_foreign_key "taggings", "tags"
  add_foreign_key "task_recurrence_rules", "entities"
  add_foreign_key "task_templates", "entities"
  add_foreign_key "tasks", "entities"
  add_foreign_key "tasks", "folders", column: "document_folder_id"
  add_foreign_key "tasks", "form_types"
  add_foreign_key "tasks", "task_recurrence_rules"
  add_foreign_key "tasks", "task_templates"
  add_foreign_key "tasks", "users"
  add_foreign_key "tear_sheet_presentations", "entities"
  add_foreign_key "tear_sheet_presentations", "portfolio_report_extracts"
  add_foreign_key "template_authoring_runs", "documents", column: "primary_proof_document_id"
  add_foreign_key "template_authoring_runs", "documents", column: "result_document_id"
  add_foreign_key "template_authoring_runs", "documents", column: "second_proof_document_id"
  add_foreign_key "template_authoring_runs", "documents", column: "source_document_id"
  add_foreign_key "template_authoring_runs", "entities"
  add_foreign_key "template_authoring_runs", "support_agents"
  add_foreign_key "template_authoring_runs", "users", column: "requested_by_id"
  add_foreign_key "template_brackets", "template_authoring_runs"
  add_foreign_key "template_brackets", "users", column: "answered_by_id"
  add_foreign_key "tie_out_figures", "capital_commitments"
  add_foreign_key "tie_out_figures", "entities"
  add_foreign_key "tie_out_figures", "funds"
  add_foreign_key "tie_out_figures", "users"
  add_foreign_key "user_alerts", "entities"
  add_foreign_key "user_alerts", "users"
  add_foreign_key "users", "form_types"
  add_foreign_key "validation_rule_overrides", "entities"
  add_foreign_key "validation_rule_overrides", "users", column: "created_by_id"
  add_foreign_key "validation_rule_overrides", "validation_rules"
  add_foreign_key "validation_rules", "entities"
  add_foreign_key "validation_rules", "users", column: "created_by_id"
  add_foreign_key "valuations", "entities"
  add_foreign_key "valuations", "form_types"
  add_foreign_key "valuations", "investment_instruments"
  add_foreign_key "video_kycs", "entities"
  add_foreign_key "video_kycs", "investor_kycs"
  add_foreign_key "video_kycs", "users"
  add_foreign_key "viewed_bies", "entities"
  add_foreign_key "viewed_bies", "users"
  add_foreign_key "warehouse_items", "agent_ingested_emails"
  add_foreign_key "warehouse_items", "deals"
  add_foreign_key "warehouse_items", "users", column: "resolved_by_id"
  add_foreign_key "webauthn_credentials", "users"
  add_foreign_key "workflow_actor_responses", "users", column: "actor_id"
  add_foreign_key "workflow_actor_responses", "workflow_instances"
  add_foreign_key "workflow_auto_assignment_rules", "entities"
  add_foreign_key "workflow_auto_assignment_rules", "users", column: "created_by_id"
  add_foreign_key "workflow_auto_assignment_rules", "workflow_templates"
  add_foreign_key "workflow_instances", "users", column: "launched_by_id"
  add_foreign_key "workflow_instances", "workflow_templates"
  add_foreign_key "workflow_state_changes", "users", column: "actor_id"
  add_foreign_key "workflow_state_changes", "workflow_instances"
  add_foreign_key "workflow_step_actors", "users"
  add_foreign_key "workflow_step_actors", "workflow_steps"
  add_foreign_key "workflow_steps", "users", column: "owner_user_id"
  add_foreign_key "workflow_steps", "workflow_templates"
  add_foreign_key "workflow_templates", "entities"
  add_foreign_key "zoho_sign_connections", "entities"
  add_foreign_key "zoho_sign_connections", "users", column: "connected_by_id"
end
