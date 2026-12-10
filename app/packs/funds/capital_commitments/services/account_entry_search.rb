class AccountEntrySearch
  class << self
    def perform(account_entries, current_user, params)
      account_entries = account_entries.where(id: search_ids(params, current_user)) if params[:search] && params[:search][:value].present?
      account_entries.distinct
    end

    # Row count of a list relation, for pagination and the export's row cap. Same number as
    # relation.count, but never Rails' `SELECT COUNT(*) FROM (SELECT DISTINCT account_entries.* …)`
    # form: MySQL ignores MAX_EXECUTION_TIME inside that subquery and materialises every wide row.
    # ORDER BY does not change a count, and is what pushed Rails into the subquery form.
    def count(account_entries)
      unordered = account_entries.unscope(:order)
      # COUNT(DISTINCT id) counts exactly the rows SELECT DISTINCT returns: a repeated entry repeats
      # every column, id included. id alone is unique despite the [id, reporting_date] primary key.
      unordered.distinct_value ? unordered.count("account_entries.id") : unordered.count(:all)
    end

    def search_ids(params, current_user)
      query = "#{params[:search][:value]}*"
      entity_ids = [current_user.entity_id]

      # Note we have disabled AccountEntryIndex, its too much data
      # Use filters to search for AccountEntry
      search_results = AccountEntryIndex.filter(terms: { entity_id: entity_ids }).query(simple_query_string: { fields: AccountEntryIndex::SEARCH_FIELDS, query:, default_operator: 'and' })

      search_results = search_results.filter(term: { fund_id: params[:fund_id] }) if params[:fund_id].present?
      search_results = search_results.filter(term: { capital_commitment_id: params[:capital_commitment_id] }) if params[:capital_commitment_id].present?

      search_results.per(1000).map(&:id)
    end
  end
end
