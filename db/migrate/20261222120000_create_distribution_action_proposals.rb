# One proposal to do something to a capital distribution (approve it, mark its payments completed, email its investors, create one...)
# and the passkey confirmation that settled it (docs/modules/ai/jarvis/jarvis_distribution_management_design.md).
# Never audited: the row IS the audit.
class CreateDistributionActionProposals < ActiveRecord::Migration[8.1]
  def change
    create_table :distribution_action_proposals do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      # No foreign keys on the two records: this history outlives them, and must never stop one being deleted
      t.bigint :fund_id, null: false
      # Empty for a proposal to create a distribution (the one created is in result)
      t.bigint :capital_distribution_id
      t.string :action_key, limit: 30, null: false
      t.string :status, limit: 12, null: false, default: "proposed"
      t.bigint :jarvis_session_id
      t.integer :turn_seq
      # What was asked, as strings: { "title" => ..., "payment_ids" => [...] }
      t.json :params
      # SHA-256 of the figures the person was shown, and of the whole decision
      t.string :fingerprint, limit: 64, null: false
      t.string :digest, limit: 64, null: false
      t.binary :nonce, limit: 32, null: false
      t.string :challenge, limit: 64, null: false
      t.datetime :challenge_expires_at, null: false
      t.string :confirmation_method, limit: 12
      t.references :webauthn_credential, foreign_key: { on_delete: :nullify }
      t.json :result
      t.string :ip, limit: 45
      t.string :user_agent, limit: 255
      t.datetime :confirmed_at
      t.timestamps
      t.index %i[user_id status]
      # Named: the default names are at or past MySQL's 64 characters
      t.index :capital_distribution_id, name: "index_distribution_action_proposals_on_distribution"
      t.index %i[entity_id confirmed_at], name: "index_distribution_action_proposals_on_entity_and_confirmed"
    end
  end
end
