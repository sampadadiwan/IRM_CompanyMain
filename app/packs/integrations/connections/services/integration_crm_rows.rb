# One row per commitment of a matched investor, for any CRM (crm-connectors-hubspot-dynamics ③; the generic of
# SalesforceCommitmentRows, which Salesforce keeps): fund, folio, currency, committed, called, paid, unfunded
# (= committed − called), distributed and a link to the commitment in CapHive, named by the connection's effective
# outbound mapping. Each row also carries the matched account id, for CRMs that link by association (HubSpot) or
# need it in their own form (Dynamics' lookup binding). Three queries for any number of commitments; amounts in
# major units of the fund's currency.
module IntegrationCrmRows
  COLUMNS = %i[id investor_id fund_id folio_id committed_amount_cents call_amount_cents collected_amount_cents
               distribution_amount_cents commitment_date].freeze

  Row = Data.define(:commitment_id, :investor_id, :account_id, :external_id, :fields, :fingerprint)

  module_function

  # @param scope [ActiveRecord::Relation] the firm's commitments to consider
  # @return [rows, not_matched_count]
  def for(connection, scope, mapping = IntegrationFieldMapping.effective(connection, :outbound))
    accounts = IntegrationMatcher.links(connection).pluck(:local_id, :external_id).to_h
    columns = scope.where(entity_id: connection.entity_id).pluck(*COLUMNS)
    funds = Fund.where(id: columns.map { |c| c[2] }.uniq).pluck(:id, :name, :currency).to_h { |id, name, ccy| [id, [name, ccy]] }
    names = mapping.field_for("investor_name") ? Investor.where(id: columns.pluck(1).uniq).pluck(:id, :investor_name).to_h : {}
    rows = []
    not_matched = 0
    columns.each do |id, investor_id, fund_id, folio, committed, called, paid, distributed, commitment_date|
      account = accounts[investor_id]
      next not_matched += 1 unless account

      fund_name, currency = funds.fetch(fund_id)
      values = { "account" => account, "fund" => fund_name, "folio" => folio.to_s, "currency" => currency,
                 "committed" => major(committed), "called" => major(called), "paid" => major(paid),
                 "unfunded" => major(committed.to_d - called.to_d), "distributed" => major(distributed),
                 "caphive_url" => IntegrationEventPayload.url(connection.entity, :capital_commitment_path, id),
                 "investor_name" => names[investor_id], "commitment_date" => commitment_date }
      fields = { mapping.external_id_field => "CH-#{id}" }
      mapping.rows.each { |row| fields[row.external_field] = IntegrationFieldMapping.write(row, values[row.key]) }
      rows << Row.new(commitment_id: id, investor_id:, account_id: account, external_id: "CH-#{id}", fields:,
                      fingerprint: IntegrationRecordLink.fingerprint(fields))
    end
    [rows, not_matched]
  end

  def major(cents) = (cents.to_d / 100).round(2)
end
