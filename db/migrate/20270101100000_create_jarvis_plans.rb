# A plan: the steps Jarvis suggested for one request, approved once by the person who asked, then carried out in order by JarvisPlanRunJob
# (docs/modules/ai/jarvis/jarvis_actions_design.md §8). Never audited: the rows ARE the record of who approved what.
class CreateJarvisPlans < ActiveRecord::Migration[8.1]
  def change
    create_table :jarvis_plans do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      # No foreign key: Jarvis sessions are purged by the firm's retention, this history is not
      t.bigint :jarvis_session_id
      t.integer :turn_seq
      # The stopped plan this one finishes
      t.bigint :continues_plan_id
      t.string :title, limit: 120, null: false
      t.string :status, limit: 12, null: false, default: "draft"
      # Goes up with every change, so a card in an old tab can be told apart
      t.integer :version, null: false, default: 1
      # SHA-256 of every step, its values, order and figures
      t.string :digest, limit: 64, null: false
      t.datetime :expires_at, null: false
      # Only for a passkey approval: made when the popup opens
      t.binary :nonce, limit: 32
      t.string :challenge, limit: 64
      t.datetime :challenge_expires_at
      t.string :approval_method, limit: 10
      t.references :webauthn_credential, foreign_key: { on_delete: :nullify }
      t.datetime :approved_at
      t.datetime :stop_requested_at
      t.datetime :finished_at
      # The sentence the person was told at the end
      t.string :outcome, limit: 500
      t.string :ip, limit: 45
      t.string :user_agent, limit: 255
      t.timestamps
      t.index %i[user_id status]
      t.index %i[entity_id approved_at]
    end

    create_table :jarvis_plan_steps do |t|
      t.references :jarvis_plan, null: false, foreign_key: true
      t.integer :position, null: false
      t.string :action_key, limit: 40, null: false
      # What was asked, as strings: { "details" => ..., "due_date" => "2027-02-01" }
      t.json :inputs
      # What the person was shown: { "title" => ..., "desc" => ..., "sources" => [...] }
      t.json :preview
      t.string :fingerprint, limit: 64, null: false
      t.string :status, limit: 10, null: false, default: "pending"
      # What it created or changed. No foreign key: the record may be deleted later
      t.string :record_type, limit: 60
      t.bigint :record_id
      # Why it failed
      t.string :message, limit: 500
      t.datetime :finished_at
      t.timestamps
      t.index %i[jarvis_plan_id position], unique: true
    end
  end
end
