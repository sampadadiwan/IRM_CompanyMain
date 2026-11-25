# Two-way integrity for any CRM CapHive writes figures to (openspec/changes/salesforce-two-way-sync, generalised by
# crm-two-way-read-back): CapHive is the record for the figures it sends, the CRM is the record for its accounts.
# Each pass of a connector with `read_back?` (after won deals / opportunities):
#   ① Accounts — every matched account (Salesforce Account, HubSpot company, Dynamics account) still exists; one
#      deleted or merged away in the CRM is unmatched, so its figures stop failing, and the admins hear once.
#   ② Figures — the records CapHive wrote are read back by their external id; a field someone edited in the CRM, or
#      a record they deleted, is put right by sending CapHive's figure again. Activity says how many and which fields.
# Off per connection with settings["correct_edits"] = false (then edits are only counted). Up to 5,000 records a
# pass, oldest synced first. The CRM-specific reads and writes are the connector's hooks (IntegrationProvider:
# existing_account_ids, read_back_records, read_back_rows, send_rows), each in the CRM's own batch size.
# Worked examples: salesforce-two-way-sync H1–H3, E1–E3; crm-two-way-read-back H1–H6, E1–E5.
class IntegrationCrmReadBack
  MAX_RECORDS = 5_000
  NUMBER = /\A-?\d+(\.\d+)?(e[+-]?\d+)?\z/i

  Result = Data.define(:system, :account_word, :accounts_gone, :checked, :edited, :recreated, :corrected, :failure, :fields) do
    def detail
      parts = []
      parts << "#{accounts_gone} matched #{accounts_gone == 1 ? account_word : account_word.pluralize} gone from #{system}" if accounts_gone.positive?
      parts << figures_detail if edited.positive? || recreated.positive?
      parts.join("; ").presence
    end

    # The pass's counts with the read back added: corrections are written records, failed corrections failures
    def merge_into(counts)
      counts.merge(written: counts[:written].to_i + corrected, failed: counts[:failed].to_i + failed_count,
                   detail: [counts[:detail], detail].compact_blank.join("; ").presence)
    end

    # Corrections the CRM refused (none when the switch is off: nothing was sent)
    def failed_count = failure ? edited + recreated - corrected : 0

    private

    def figures_detail
      what = []
      what << "#{edited} edited" if edited.positive?
      what << "#{recreated} deleted" if recreated.positive?
      put = if failure
              corrected.positive? ? "#{corrected} put right, #{edited + recreated - corrected} not" : "not put right"
            else
              corrected.positive? ? "put right" : "not corrected (off)"
            end
      "#{what.join(', ')} in #{system}, #{put}#{" (#{fields.first(4).join(', ')})" if fields.any?}#{": #{failure}" if failure}"
    end
  end

  def self.call(connection, api) = new(connection, api).call

  def initialize(connection, api)
    @connection = connection
    @api = api
    @connector = connection.connector
  end

  def call
    gone = check_accounts
    checked, edited, recreated, corrected, failure, fields = check_figures
    Result.new(system: @connector.label, account_word: @connector.account_word, accounts_gone: gone, checked:, edited:, recreated:,
               corrected:, failure:, fields:)
  end

  # Numbers compare as numbers (Salesforce answers 1000.0 for 1000, HubSpot "1000", Dynamics money 1000.0), blanks
  # as blank, the rest as text
  def self.same?(ours, theirs)
    return true if ours.blank? && theirs.blank?
    return ours.to_d == theirs.to_d if numeric?(ours) && numeric?(theirs)

    ours.to_s == theirs.to_s
  end

  def self.numeric?(value) = value.is_a?(Numeric) || value.to_s.match?(NUMBER)

  private

  # ① — matched accounts the CRM no longer answers by id (deleted, or merged into another)
  def check_accounts
    links = IntegrationMatcher.links(@connection).pluck(:local_id, :external_id)
    return 0 if links.empty?

    found = @connector.existing_account_ids(@connection, @api, links.map(&:last).uniq).to_set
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
    return [0, 0, 0, 0, nil, []] if linked.empty?

    rows, = @connector.read_back_rows(@connection, CapitalCommitment.where(entity_id: @connection.entity_id, id: linked), mapping)
    remote = rows.empty? ? {} : @connector.read_back_records(@connection, @api, mapping, rows.map(&:external_id))
    edited_fields = []
    stale = rows.select do |row|
      record = remote[row.external_id]
      next true unless record

      diff = row.fields.keys.reject { |f| self.class.same?(row.fields[f], record[f]) }
      edited_fields.concat(diff)
      diff.any?
    end
    recreated = stale.count { |row| remote[row.external_id].nil? }
    corrected, failure = correct(stale, mapping)
    [rows.size, stale.size - recreated, recreated, corrected, failure, edited_fields.uniq]
  end

  # The stale rows sent again (the same upsert and fingerprint as any send): [corrected, first failure or nil]
  def correct(stale, mapping)
    return [0, nil] if stale.empty? || @connection.settings_hash["correct_edits"] == false

    failures = @connector.send_rows(@connection, @api, stale, mapping)
    [stale.size - failures.size, failures.first]
  rescue IntegrationProvider::Rejected => e # an all-or-nothing batch refused (HubSpot, Dynamics): the pass still completes
    [0, e.plain.presence || e.message]
  end
end
