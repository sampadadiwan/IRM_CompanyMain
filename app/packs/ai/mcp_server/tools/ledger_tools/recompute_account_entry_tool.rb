# frozen_string_literal: true

# MCP tool: one account entry rebuilt from its stored breakdown (add-jarvis-slow-brain D40). Surface generated from the
# `account_entry_recompute` ontology. The arithmetic is AccountEntryRebuild's.
#
# account_entries is the largest table, so, as explain_account_entry does: one row, by id AND reporting_date (the composite key),
# only the columns the explanation reads, and never the wide ones of many rows.
class RecomputeAccountEntryTool < ApplicationMcpTool
  ontology "recompute_account_entry"

  # explain_account_entry's columns plus what AccountEntryExplanation reads of an entry (generated, the parent it was split from)
  COLUMNS = (ExplainAccountEntryTool::COLUMNS + %i[generated parent_type parent_id cumulative]).uniq.freeze

  def self.call(server_context:, id:, reporting_date:)
    date = Date.iso8601(reporting_date.to_s)
    user = server_context[:user]
    # As explain_account_entry: the user's scope AND show?; the table's composite key narrows the relation first
    scope = Pundit.policy_scope(user, AccountEntry).where(reporting_date: date).select(*COLUMNS)
    entry = AssistantRecordAccess.find(user, scope, id.to_i)
    # X319 — another firm's entry, or one the user may not open, is the shared "not found" text
    return error("AccountEntry #{id} #{McpRecordLookup::NOT_FOUND}") unless entry

    json(AccountEntryRebuild.new(entry).call)
  rescue Date::Error
    error("reporting_date must be a date as YYYY-MM-DD")
  end
end
