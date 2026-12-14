# frozen_string_literal: true

# MCP tool: the Template Check for one Word template, optionally with how its conditions come out for one
# record (openspec/changes/add-sablon-template-check, card ⑧). Read-only, except that a template never
# checked gets its result stored (source "assistant", E48) so its card shows it too.
# Worked examples H11, H12, E43–E45, E48, E56–E58, X10–X12.
class CheckDocumentTemplateTool < ApplicationMcpTool
  ontology "check_document_template"

  # The most problems returned: a template with more is summarised by its counts
  MAX_PROBLEMS = 50
  NOT_WORD = "This is not a Word template; only Word templates are checked."

  def self.call(server_context:, document_id: nil, document_name: nil, record_type: nil, record_id: nil)
    user = server_context[:user]
    return error("Provide either document_id or document_name.") if document_id.blank? && document_name.blank?
    return error("Provide record_id with record_type.") if record_type.present? && record_id.blank?

    # E44 — a subclass name (IndividualKyc) is checked as its registered base type (InvestorKyc)
    record_type = TemplateContextRegistry.registered_type_for(record_type) || record_type if record_type.present?

    # X10 — a template the user may not open reads as not found
    template, message = find_template(user, document_id, document_name)
    return message if message.is_a?(MCP::Tool::Response)
    return error(message) unless template

    # E57 — only Word templates are filled in by the merge engine
    return json(template_id: template.id, name: template.name, message: NOT_WORD) unless template.template? && template.word_document?

    # X12 — the record must be one the user may open (checked before any work on the template)
    record = nil
    if record_type.present? && TemplateContextRegistry.registered?(record_type)
      record, message = McpRecordLookup.find(user, record_type, record_id)
      return error(message) unless record
    end

    # E48 — the stored result for the current file, else checked now and stored
    check = TemplateCheck.current_for(template) || TemplateCheck.check_and_record!(template, source: "assistant", user:)
    record_check = record_check_for(template, record_type, record) if record_type.present?

    # H11 — the field names the answer may show (the answer check keeps them, card ⑧)
    keep_terms(server_context, check, record_check)

    json(template_id: template.id, name: template.name, status: check.status, problem_count: check.problem_count,
         stop_count: check.stop_count, auto_fixable_count: check.auto_fixable_count,
         problems: check.problems.first(MAX_PROBLEMS), summary: check.summary,
         checked_at: check.created_at.iso8601, record_check:, view_link: "/documents/#{template.id}")
  end

  class << self
    private

    # [template, nil], [nil, message] or [nil, response] (E58: several templates share the name)
    def find_template(user, document_id, document_name)
      return McpRecordLookup.find(user, "Document", document_id) if document_id.present?

      # Exact name, templates only, those the user may open
      matches = Pundit.policy_scope(user, Document).where(template: true, name: document_name.to_s)
                      .includes(:owner).limit(10).select { |doc| Pundit.policy(user, doc).show? }
      return [nil, "No template named #{document_name.to_s.to_json} #{McpRecordLookup::NOT_FOUND}"] if matches.empty?
      return [matches.first, nil] if matches.one?

      # E58 — say which records they belong to and ask
      [nil, json(message: "#{matches.size} templates are named #{document_name.to_s.to_json}. Ask the user which one, then call again with its document_id.",
                 matches: matches.map { |doc| { document_id: doc.id, belongs_to: "#{doc.owner_type} #{doc.owner}", view_link: "/documents/#{doc.id}" } })]
    end

    # H12, E43–E45, X11 — how the template's fields come out for the record
    def record_check_for(template, record_type, record)
      # E45 — a type no generator registered: the problems are still listed
      unless record
        return { "available" => false,
                 "message" => "A record check is not available for #{record_type}; it works for #{TemplateContextRegistry.types.join(', ')}." }
      end

      reading = template.file.download { |file| SablonFieldReader.call(file.path) }
      TemplateRecordCheck.call(reading, record:).as_json
    rescue SablonFieldReader::Unreadable => e
      { "available" => false, "message" => "The template could not be read: #{e.message}" }
    end

    # Each field name as written and without its leading "=" (the answer may write it either way)
    def keep_terms(server_context, check, record_check)
      terms = server_context[:keep_terms]
      return unless terms

      fields = check.problems.flat_map { |p| p["field"].to_s.split } +
               Array(record_check&.values_at("conditions", "missing", "not_lists", "not_evaluated")).flatten.compact.pluck("field")
      fields.compact_blank.each { |field| terms.merge([field, field.delete_prefix("=")]) }
    end
  end
end
