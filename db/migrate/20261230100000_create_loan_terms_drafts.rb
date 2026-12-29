# Phase 3 tables of openspec/changes/debt-fund-management (design.md, card ①): a loan described in words, and each
# correction to it. New, empty tables, and one empty column on loan_terms_versions.
class CreateLoanTermsDrafts < ActiveRecord::Migration[8.1]
  def change
    create_table :loan_terms_drafts do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      # What was typed, or the name of the uploaded file: its sentences are kept in `sources`
      t.text :description, null: false
      t.references :source_document, foreign_key: { to_table: :documents, on_delete: :nullify }
      # drafting, ready, used or failed
      t.string :status, limit: 10, null: false, default: "drafting"
      # The last correction applied; a request made from an older one is refused (E41)
      t.integer :current_round_no, null: false, default: 0
      t.json :terms
      t.json :sources
      t.json :questions
      t.json :known_figures
      t.json :locked_paths
      # What went to the AI besides the text itself
      t.json :sent_context
      t.string :failure_reason, limit: 120
      t.timestamps
    end

    create_table :loan_terms_rounds do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan_terms_draft, null: false, foreign_key: true, index: false
      t.integer :round_no, null: false
      t.string :kind, limit: 12, null: false
      t.text :input
      t.json :changes_offered
      # Everything as it was, so undo is exact
      t.json :terms_before
      t.string :status, limit: 10, null: false, default: "proposed"
      t.references :user, null: false, foreign_key: true
      t.timestamps
      # One writer per round
      t.index %i[loan_terms_draft_id round_no], unique: true
    end

    add_reference :loan_terms_versions, :loan_terms_draft, foreign_key: true
  end
end
