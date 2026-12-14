# frozen_string_literal: true

# MCP tool: bulk uploads, their row counts and first errors (add-support-assistant, new tool 11).
class ListImportUploadsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_import_uploads"

  # The first few row errors are enough to say what went wrong; the full list is on the upload's page
  MAX_ERRORS = 5

  def self.call(server_context:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    list_response(server_context:, model: ImportUpload, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |upload|
      { id: upload.id, name: upload.name, import_type: upload.import_type, status: upload.status.to_s.truncate(300),
        total_rows_count: upload.total_rows_count, processed_row_count: upload.processed_row_count,
        failed_row_count: upload.failed_row_count, created_at: upload.created_at, errors: first_errors(upload),
        view_link: "/import_uploads/#{upload.id}" }
    end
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
