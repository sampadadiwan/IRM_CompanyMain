# frozen_string_literal: true

# MCP tool: how one account entry was produced (add-support-assistant, new tool 8). One row only,
# by id AND reporting_date (account_entries is the largest table; its primary key is [id,
# reporting_date]) and only the columns needed (CLAUDE.md: never the wide columns of many rows).
class ExplainAccountEntryTool < ApplicationMcpTool
  ontology "explain_account_entry"

  COLUMNS = %i[id name entry_type reporting_date amount_cents folio_id fund_id entity_id capital_commitment_id
               explanation fund_formula_id].freeze

  def self.call(server_context:, id:, reporting_date:)
    date = Date.iso8601(reporting_date.to_s)
    entry = Pundit.policy_scope(server_context[:user], AccountEntry).where(id: id.to_i, reporting_date: date)
                  .select(*COLUMNS).first
    # E34 — one entry the user may see, or the shared "not found" text
    return error("AccountEntry #{id} #{McpRecordLookup::NOT_FOUND}") unless entry

    json(name: entry.name, entry_type: entry.entry_type, reporting_date: entry.reporting_date,
         amount: entry.amount.format, folio_id: entry.folio_id, **explanation_parts(entry))
  rescue Date::Error
    error("reporting_date must be a date as YYYY-MM-DD")
  end

  # The stored explanation is a list: the formula expression, its description, and a JSON breakdown
  # of the values used (the same reading as AccountEntryExplainerService).
  def self.explanation_parts(entry)
    parts = Array(entry.explanation).compact_blank
    breakdown = parts.lazy.filter_map { |part| parse_hash(part) }.first || {}
    text = parts.reject { |part| parse_hash(part) }
    { formula: text[0].to_s.truncate(1_000).presence, description: text[1].to_s.truncate(1_000).presence,
      breakdown: breakdown.first(40).to_h.transform_values { |value| value.to_s.truncate(150) } }
  end

  def self.parse_hash(part)
    parsed = part.is_a?(Hash) ? part : JSON.parse(part.to_s)
    parsed.is_a?(Hash) ? parsed : nil
  rescue JSON::ParserError
    nil
  end
end
