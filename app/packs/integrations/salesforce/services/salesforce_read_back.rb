# Two-way integrity for a CRM CapHive writes figures to (openspec/changes/salesforce-two-way-sync): CapHive is the
# record for the figures it sends, Salesforce is the record for its Accounts. Each pass (after won opportunities):
#   ① Accounts — every matched Account still exists; one deleted (or merged away) in Salesforce is unmatched, so
#      its figures stop failing, and the admins hear once ("match it again on the Matches tab").
#   ② Figures — the records CapHive wrote are read back; a field someone edited in Salesforce, or a record they
#      deleted, is put right by sending CapHive's figure again. Activity says how many and which fields.
# Off per connection with settings["correct_edits"] = false (then edits are only counted). Read in batches of 200
# (one query each). Worked examples H1–H3, E1–E4, X1.
class SalesforceReadBack
  BATCH = 200
  MAX_RECORDS = 5_000

  Result = Data.define(:accounts_gone, :checked, :edited, :recreated, :corrected, :fields) do
    def detail
      parts = []
      parts << "#{accounts_gone} matched #{accounts_gone == 1 ? 'Account' : 'Accounts'} gone from Salesforce" if accounts_gone.positive?
      if edited.positive? || recreated.positive?
        what = []
        what << "#{edited} edited" if edited.positive?
        what << "#{recreated} deleted" if recreated.positive?
        put = corrected.positive? ? "put right" : "not corrected (off)"
        parts << "#{what.join(', ')} in Salesforce, #{put}#{" (#{fields.first(4).join(', ')})" if fields.any?}"
      end
      parts.join("; ").presence
    end
  end

  def initialize(connection, api, provider)
    @connection = connection
    @api = api
    @provider = provider
  end

  def call
    gone = check_accounts
    checked, edited, recreated, corrected, fields = check_figures
    Result.new(accounts_gone: gone, checked:, edited:, recreated:, corrected:, fields:)
  end

  private

  # ① — Accounts not found by Id any more (deleted, or merged into another)
  def check_accounts
    links = IntegrationMatcher.links(@connection).pluck(:local_id, :external_id)
    return 0 if links.empty?

    found = links.map(&:last).uniq.each_slice(BATCH).flat_map do |ids|
      @api.query("SELECT Id FROM Account WHERE Id IN (#{ids.map { |id| SalesforceSoql.quote(id) }.join(', ')})").map { |r| r["Id"] }
    end.to_set
    gone = links.reject { |_, account| found.include?(account) }
    gone.map(&:first).each { |investor_id| IntegrationMatcher.unmatch!(@connection, investor_id) }
    @connection.notify_accounts_gone!(gone.size) if gone.any?
    gone.size
  end

  # ② — read back what was sent; resend the rows that differ or are missing
  def check_figures
    mapping = IntegrationFieldMapping.effective(@connection, :outbound)
    linked = IntegrationRecordLink.where(integration_connection_id: @connection.id, local_type: "CapitalCommitment", external_type: mapping.object)
                                  .order(:last_synced_at).limit(MAX_RECORDS).pluck(:local_id)
    return [0, 0, 0, 0, []] if linked.empty?

    rows, = SalesforceCommitmentRows.for(@connection, CapitalCommitment.where(id: linked))
    fields = ([mapping.external_id_field] + mapping.rows.map(&:external_field)).uniq
    fields.each { |f| @provider.soql_name!(f) }
    remote = rows.map(&:external_id).each_slice(BATCH).flat_map do |ids|
      @api.query("SELECT #{fields.join(', ')} FROM #{mapping.object} WHERE #{mapping.external_id_field} IN (#{ids.map { |id| SalesforceSoql.quote(id) }.join(', ')})")
    end.index_by { |r| r[mapping.external_id_field].to_s }
    edited_fields = []
    stale = rows.select do |row|
      record = remote[row.external_id]
      next true unless record

      diff = row.fields.keys.reject { |f| same?(row.fields[f], record[f]) }
      edited_fields.concat(diff)
      diff.any?
    end
    recreated = stale.count { |row| remote[row.external_id].nil? }
    edited = stale.size - recreated
    corrected = 0
    if stale.any? && @connection.settings_hash["correct_edits"] != false
      failures = @provider.send_rows(@connection, @api, stale, mapping)
      corrected = stale.size - failures.size
    end
    [rows.size, edited, recreated, corrected, edited_fields.uniq]
  end

  # Numbers compare as numbers (Salesforce answers 1000.0 for 1000), blanks as nil, the rest as text
  def same?(ours, theirs)
    return true if ours.blank? && theirs.blank?
    return ours.to_d == theirs.to_d if numeric?(ours) && numeric?(theirs)

    ours.to_s == theirs.to_s
  end

  def numeric?(value) = value.is_a?(Numeric) || value.to_s.match?(/\A-?\d+(\.\d+)?\z/)
end
