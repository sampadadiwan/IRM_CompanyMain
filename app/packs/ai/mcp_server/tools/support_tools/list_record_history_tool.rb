# frozen_string_literal: true

# MCP tool: who changed one record and when (add-support-assistant, new tool 12). Reads the audits
# of a record the user may open, kept to the rows the user's firm owns (AuditPolicy::Scope#resolve_owned,
# audits.entity_id from fix-audit-trail-client-scope): a record opened through another firm — an LP's
# view of a GP's fund — shows none of that firm's history (X63).
class ListRecordHistoryTool < ApplicationMcpTool
  ontology "list_record_history"

  MAX_ROWS = 50
  # E36, X40 — fields never shown, whatever the record: credentials, and personal or bank details
  # (InvestorKyc audits every column, so its address, birth date, IFSC and raw verification payloads
  # are in its history). On top of this, each model's ontology `unavailable:` fields are hidden.
  HIDDEN = /password|token|secret|_key\z|otp|encrypted|json_fields|properties|\Apan\z|bank|ifsc|address|
            birth|_response\z|email|phone|mobile|aadhaar|passport|signature/ix

  def self.call(server_context:, record_type:, record_id:)
    # X45, X46 — an allowed type and a record the user may open
    record, message = McpRecordLookup.find(server_context[:user], record_type, record_id)
    return error(message) unless record
    return error("#{record_type} keeps no change history") unless record.respond_to?(:own_and_associated_audits)

    # X63 — only changes owned by the user's firm (audits.entity_id): opening the record is not enough,
    # as an LP can open a GP's fund but must not read that GP's change history
    owned = AuditPolicy::Scope.new(server_context[:user], record.own_and_associated_audits).resolve_owned
    # E35 — the latest 50
    audits = owned.includes(:user).reorder(id: :desc).limit(MAX_ROWS)
    json(audits.map do |audit|
      { changed_at: audit.created_at, changed_by: audit.user.respond_to?(:full_name) ? audit.user.full_name : "system",
        action: audit.action, record: "#{audit.auditable_type} #{audit.auditable_id}", fields: changes(audit) }
    end)
  end

  # @return [Hash{String=>String}] field → "old → new", hidden fields left out, values shortened
  def self.changes(audit)
    unavailable = unavailable_fields(audit.auditable_type)
    audit.audited_changes.to_h.reject { |field, _| field.match?(HIDDEN) || unavailable.include?(field.downcase) }.to_h do |field, value|
      old_value, new_value = value.is_a?(Array) ? value : [nil, value]
      [field, "#{old_value.to_s.truncate(80)} → #{new_value.to_s.truncate(80)}"]
    end
  end

  # The fields the MCP ontology says are never returned for this model (lower-cased)
  # @return [Set<String>]
  def self.unavailable_fields(model_name)
    @unavailable_fields ||= Hash.new do |cache, name|
      entities = McpOntology.entities.values.select { |entity| entity.model_name == name }
      cache[name] = entities.flat_map { |entity| entity.unavailable.keys.map(&:downcase) }.to_set
    end
    @unavailable_fields[model_name]
  end
end
