# frozen_string_literal: true

# MCP tool to list events: those on fund calendars, or, with record_type and record_id, those of any one record and what is under it
# (RecordFamily). Surface generated from the `event` ontology. Delegates to {FundAssistantDataManager#list_fund_events}.
class ListFundEventsTool < ApplicationMcpTool
  extend McpRecordRows

  ontology "list_fund_events"

  NOT_OF_THE_FUND = "That record does not belong to the fund in fund_ids, so its events are not looked up. Leave fund_ids out to ask about the record; " \
                    "when 'This page' limits the lookups to a fund, ask the user to switch it off first."

  def self.call(server_context:, fund_ids: nil, record_type: nil, record_id: nil, words: nil, query: {}, sort: nil,
                limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    if (message = validation_error(query: query, sort: sort, aggregate: aggregate,
                                   aggregate_field: aggregate_field, group_by_field: group_by_field,
                                   fund_ids: fund_ids))
      return error(message)
    end

    words = Array(words).map { |word| word.to_s.squish.downcase }.compact_blank.uniq
    return error(RichTextWords.too_many) if words.size > RichTextWords::MAX_WORDS

    user = server_context[:user]
    family, message = family_for(user, record_type, record_id, true)
    return error(message) if message
    return error(NOT_OF_THE_FUND) if family && !of_funds?(family.record, fund_ids)

    response = json(FundAssistantDataManager.new(user:).list_fund_events(
                      fund_ids: (fund_ids unless family), events: events(user, family, words),
                      query: ransack_query(query, aggregate_field: aggregate_field, group_by_field: group_by_field),
                      sort: sort, limit: limit, aggregate: aggregate
                    ))
    with_note(with_none_said(response, (none_words(family) if family)), family&.part_note)
  end

  # Jarvis's "This page" forces the page's fund into fund_ids. A record beside it narrows that fund, so it must be the fund or one of its own
  # @return [Boolean] true when no fund is named
  def self.of_funds?(record, fund_ids)
    return true if fund_ids.blank?

    Array(fund_ids).map(&:to_i).include?(record.is_a?(Fund) ? record.id : record.try(:fund_id))
  end

  # @return [ActiveRecord::Relation, nil] nil for the fund calendars, as they were
  def self.events(user, family, words)
    return if family.nil? && words.blank?

    scope = Pundit.policy_scope(user, Event)
    scope = family ? family.filed(scope) : scope.where(owner_type: "Fund")
    return scope if words.empty?

    wanted = words.map { |word| "%#{ActiveRecord::Base.sanitize_sql_like(word)}%" }

    scope.where((["LOWER(events.title) LIKE ? OR LOWER(COALESCE(events.description, '')) LIKE ?"] * wanted.size).join(" OR "), *wanted.flat_map { |word| [word, word] })
  end

  def self.none_words(family)
    "No event that matches, past or coming, is recorded on #{family.looked_on}. Say that no date is recorded; never work one out from earlier meetings. " \
      "The dates of a company's past board meetings are in its papers (find_in_company_documents)."
  end
end
