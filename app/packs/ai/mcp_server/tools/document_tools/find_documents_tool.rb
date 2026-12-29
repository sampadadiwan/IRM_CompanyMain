# frozen_string_literal: true

# MCP tool: which documents are filed on any record and everything under it, across the firm, and how many of each kind (DocumentFinder,
# DocumentTally). Names and links only. Surface generated from the `record_document` ontology.
#
# What a document says is not offered here: only a portfolio company's own papers may be quoted (find_in_company_documents).
class FindDocumentsTool < ApplicationMcpTool
  extend McpRecordRows

  ontology "find_documents"

  VIEWS = %w[list count].freeze

  # The firm's own papers: never an investor, nor an advisor acting as one
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, view: nil, record_type: nil, record_id: nil, include_related: true, name: nil, tag: nil, folder: nil,
                filed_by: nil, filed_from: nil, filed_to: nil, signing: nil, group_by: nil, limit: nil)
    user = server_context[:user]
    return error("This is for the firm's own team.") if user.curr_role_investor?
    return error("`#{view}` is not one of: #{VIEWS.join(', ')}.") if view.present? && VIEWS.exclude?(view)

    family, message = family_for(user, record_type, record_id, include_related)
    return error(message) if message

    finder = DocumentFinder.new(user:, family:, name:, tag:, folder:, filed_by:, filed_from:, filed_to:, signing:)
    return error(finder.problem) if finder.problem

    # Groups are only counted: a list asked for with group_by is a count
    view == "count" || group_by.present? ? tally(user, finder, group_by) : listed(finder, family, limit)
  end

  def self.tally(user, finder, group_by)
    result = DocumentTally.new(user:, finder:, group_by:).call
    result.is_a?(Hash) && result[:error] ? error(result[:error]) : json(result)
  end

  def self.listed(finder, family, limit)
    rows = finder.list(limit:)
    return json(rows) if rows.any?

    where = family ? "filed on #{family.looked_on}" : "in the firm's documents"
    json(rows: [], message: ["No document that matches is #{where}.", finder.limited_to].compact.join(" "))
  end
end
