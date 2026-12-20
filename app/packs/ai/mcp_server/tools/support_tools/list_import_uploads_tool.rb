# frozen_string_literal: true

# MCP tool: bulk uploads, their row counts and first errors (add-support-assistant, new tool 11).
class ListImportUploadsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_import_uploads"

  # The first few row errors are enough to say what went wrong; the full list is on the upload's page
  MAX_ERRORS = 5

  def self.call(server_context:, failed_only: nil, fund_id: nil, import_upload_id: nil, query: {}, sort: nil, limit: nil,
                aggregate: nil, aggregate_field: nil, group_by_field: nil)
    base = ->(user) { uploads(user, failed_only:, fund_id:, import_upload_id:) }
    list_response(server_context:, model: ImportUpload, base:, query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:) do |upload|
      errors = first_errors(upload)
      { id: upload.id, name: upload.name, import_type: upload.import_type, status: upload.status.to_s.truncate(300),
        total_rows_count: upload.total_rows_count, processed_row_count: upload.processed_row_count,
        failed_row_count: upload.failed_row_count, created_at: upload.created_at, errors:,
        # Scalars for tables (a list cell is not drawn): status alone says "Completed" even when rows failed
        outcome: upload.outcome.humanize, first_error: errors.first,
        view_link: "/import_uploads/#{upload.id}" }
    end
  end

  def self.uploads(user, failed_only:, fund_id:, import_upload_id:)
    scope = Pundit.policy_scope(user, ImportUpload)
    scope = scope.where(id: import_upload_id.to_i) if import_upload_id.present?
    scope = scope.where(id: of_fund(fund_id.to_i).select(:id)) if fund_id.present?
    failed_only ? scope.where(id: ImportUpload.unsuccessful.select(:id)) : scope
  end

  # A fund's sheets are uploaded on the fund itself or on one of its calls or distributions
  def self.of_fund(fund_id)
    ImportUpload.where(owner_type: "Fund", owner_id: fund_id)
                .or(ImportUpload.where(owner_type: "CapitalCall", owner_id: CapitalCall.where(fund_id:).select(:id)))
                .or(ImportUpload.where(owner_type: "CapitalDistribution", owner_id: CapitalDistribution.where(fund_id:).select(:id)))
  end

  # @return [Array<String>] up to MAX_ERRORS row errors, each shortened
  def self.first_errors(upload)
    raw = parse_errors(upload.row_errors)
    errors = case raw
             when Array then raw
             when Hash then raw.values
             else []
             end
    errors = [upload.error_text] if errors.empty? && upload.error_text.present?
    errors.first(MAX_ERRORS).map { |entry| (entry.is_a?(Hash) ? entry.values.join(": ") : entry.to_s).truncate(200) }
  end

  # row_errors is a JSON column; rows written as a JSON string read back as one
  def self.parse_errors(value)
    return value unless value.is_a?(String)

    JSON.parse(value)
  rescue JSON::ParserError
    [value]
  end
end
