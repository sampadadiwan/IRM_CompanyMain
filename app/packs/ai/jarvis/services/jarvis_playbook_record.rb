# frozen_string_literal: true

# Finds the record a checklist is about, as the signed-in user (add-jarvis-slow-brain D39, lld Algorithms "Pick checklist").
#
# Three places, in the order the checklist lists them:
#   page      the record the user is looking at (the run keeps the page reference the router already checked)
#   resolved  one record the fast brain found this turn: a lookup of this turn that returned exactly ONE row. Two investors named
#             Nair is not "the" investor: the checklist then does not run (E350)
#   derived   a remittance from a resolved investor and the capital call on the page (the notice checklist)
#
# Whatever is found is read again through McpRecordLookup (the user's Pundit scope AND show?), so a record the user may not see is
# never used and never confirmed (X318). A template can read only the attributes listed in ATTRIBUTES: the record is not handed to
# the YAML, a fixed map is.
module JarvisPlaybookRecord
  SOURCES = %w[page resolved derived].freeze
  # Per record type: the attributes a checklist's `record.<attribute>` may name. The fee entry ones are found, not stored on the record
  ATTRIBUTES = {
    "CapitalRemittance" => %w[id capital_call_id capital_commitment_id fund_id investor_id folio_id],
    "CapitalCommitment" => %w[id fund_id investor_id folio_id fee_entry_id fee_entry_date],
    "CapitalCall" => %w[id fund_id],
    "Investor" => %w[id],
    "AllocationRun" => %w[id fund_id]
  }.freeze
  # A lookup of this turn that names a record of this type when it returns exactly one row
  RESOLVED_BY = {
    "resolve_investor" => "Investor", "list_capital_remittances" => "CapitalRemittance", "list_capital_calls" => "CapitalCall",
    "list_capital_commitments" => "CapitalCommitment", "list_allocation_runs" => "AllocationRun"
  }.freeze
  # The ledger entry a "fee looks wrong" question is about: the folio's latest entry with "fee" in its name
  FEE_NAME = "%fee%"

  Found = Struct.new(:type, :id, :attributes, keyword_init: true)

  module_function

  # @param run [JarvisDeepRun]
  # @param playbook [JarvisPlaybook]
  # @return [Found, nil] nil when the record is not clear, not unique or not visible to the user
  def resolve(run, playbook)
    wanted = playbook.record_type
    known = candidates(run, playbook.sources)
    id = known[wanted]
    id = derive_remittance(run.user, known) if id.nil? && playbook.sources.include?("derived") && wanted == "CapitalRemittance"
    id && load(run.user, wanted, id)
  end

  # @return [Hash{String => Integer}] record type => id, only where exactly one id is known
  def candidates(run, sources)
    found = Hash.new { |hash, key| hash[key] = [] }
    page = run.page_ref.to_h
    found[page["type"]] << page["id"].to_i if sources.include?("page") && page["type"].present? && page["id"].present?
    resolved_ids(run).each { |type, ids| found[type].concat(ids) } if sources.include?("resolved") || sources.include?("derived")
    # Page and resolved agreeing is one record; two different ones is not clear (E350)
    found.transform_values(&:uniq).select { |_type, ids| ids.one? }.transform_values(&:first)
  end

  # The records this turn's fast lookups named, each from a lookup that returned exactly one row (its row is in the result cache)
  def resolved_ids(run)
    JarvisLookup.where(jarvis_session_id: run.jarvis_session_id, turn_seq: run.turn_seq, outcome: "ok", row_count: 1, tool_name: RESOLVED_BY.keys)
                .order(:id).pluck(:call_ref, :tool_name).each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(call_ref, tool), found|
      row = JarvisResultCache.read(run.jarvis_session, call_ref)&.dig("rows")&.first
      found[RESOLVED_BY.fetch(tool)] << row["id"].to_i if row && row["id"].present?
    end
  end

  # One remittance of this investor in this call, found through the user's own scope; none or several: nil
  def derive_remittance(user, known)
    return nil unless known["Investor"] && known["CapitalCall"]

    ids = Pundit.policy_scope(user, CapitalRemittance).where(investor_id: known["Investor"], capital_call_id: known["CapitalCall"]).limit(2).pluck(:id)
    ids.first if ids.one?
  end

  def load(user, type, id)
    record, _error = McpRecordLookup.find(user, type, id)
    return nil unless record

    attributes = ATTRIBUTES.fetch(type).index_with { |name| record[name] }
    attributes.merge!(fee_entry(user, record)) if type == "CapitalCommitment"
    Found.new(type: type, id: record.id, attributes: attributes)
  end

  # The newest "fee" entry of the folio, in the user's scope: two columns of one row (account_entries is the largest table)
  def fee_entry(user, commitment)
    id, date = Pundit.policy_scope(user, AccountEntry).where(capital_commitment_id: commitment.id, cumulative: false)
                     .where("account_entries.name LIKE ?", FEE_NAME).order(reporting_date: :desc, id: :desc).pick(:id, :reporting_date)
    { "fee_entry_id" => id, "fee_entry_date" => date&.iso8601 }
  end
end
