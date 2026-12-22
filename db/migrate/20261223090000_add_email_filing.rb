# frozen_string_literal: true

# Smart email filing — openspec/changes/smart-email-filing/lld.md#schema-detail
class AddEmailFiling < ActiveRecord::Migration[8.1]
  def change
    change_table :incoming_emails, bulk: true do |t|
      # The verified staff member who sent it in: sees it while it waits, and gets the confirmation
      t.bigint :sender_user_id
      # Why it was filed where it is, or why it waits (IncomingEmail::FILING_REASONS)
      t.string :filing_reason, limit: 40
      # Likely records found on arrival: [{ "type", "id" }]
      t.json :filing_suggestions
      # Who wrote the email a staff member forwarded
      t.string :forwarded_from
      # Claimed before the confirmation is sent, so it is sent once
      t.datetime :confirmation_sent_at
      # The Needs Filing list: a firm's emails without a record
      t.index %i[entity_id owner_id], name: "index_incoming_emails_on_entity_id_and_owner_id"
      t.index :sender_user_id
    end
    add_foreign_key :incoming_emails, :users, column: :sender_user_id

    create_table :record_email_addresses do |t|
      t.references :entity, null: false, foreign_key: true
      t.string :owner_type, limit: 40, null: false
      t.bigint :owner_id, null: false
      # The part before the @, with its random code: kyc-23-x7k2m9qd4t
      t.string :local_part, limit: 60, null: false
      # Set when replaced: mail to it then waits in Needs Filing
      t.datetime :retired_at
      t.timestamps
      t.index :local_part, unique: true
      t.index %i[owner_type owner_id], name: "index_record_email_addresses_on_owner"
    end

    # "Save replies to the record": off, so no existing email changes
    add_column :custom_notifications, :save_replies, :boolean, default: false, null: false
  end
end
