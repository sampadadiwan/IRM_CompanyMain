# ③ Loads the researched default rules from data/state_rules_seed.csv. A state that already has a default is left alone,
# so a correction or a legal review is never overwritten. Every row starts as pending legal review.
# Worked example E28 — openspec/changes/us-spv-filings/business-rules.md
require "csv"

class UsStateRuleSeed
  FILE = Rails.root.join("app/packs/funds/spv_filings/data/state_rules_seed.csv")

  # @return [Hash] { added: [state codes], kept: [state codes] }; nothing is saved unless execute
  def self.call(execute: false)
    held = UsStateFilingRule.where(entity_id: nil).distinct.pluck(:state).to_set
    kept, added = CSV.read(FILE, headers: true).partition { |row| held.include?(row["state"]) }
    UsStateFilingRule.transaction { added.each { |row| UsStateFilingRule.create!(attributes(row)) } } if execute
    { added: added.pluck("state"), kept: kept.pluck("state") }
  end

  def self.attributes(row)
    { state: row["state"], required: { "yes" => true, "no" => false }[row["notice_required"]],
      days_after_sale: row["days_after_first_sale"].presence || UsStateFilingRule::DEFAULT_DAYS, renewal_months: row["renewal_months"],
      fee: row["fee_flat_usd"].presence, fee_note: row["fee_formula_note"].presence, late_fee_note: row["late_fee_note_usd"].presence,
      renewal_fee_note: row["renewal_fee_note_usd"].presence, filing_method: row["filing_method"].presence,
      deadline_confidence: row["deadline_confidence"].presence, fee_confidence: row["fee_confidence"].presence,
      source_url: row["source_url"].presence, note: row["note"].presence, checked_on: row["researched_on"], effective_from: row["researched_on"] }
  end
  private_class_method :attributes
end
