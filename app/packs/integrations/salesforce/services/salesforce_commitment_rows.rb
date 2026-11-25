# One record per commitment of a matched investor (salesforce-connector card ③, D1): fund, folio, currency,
# committed, called, paid, unfunded (= committed − called), distributed and a link to the commitment in CapHive.
# Which object and fields they go to is the connection's field mapping (integration-field-mapping ⑤); without a
# saved mapping, CapHive's own commitment object and fields, exactly as before (D3). Three queries for any number
# of commitments; amounts in major units of the fund's currency. Worked examples H9–H11, E15, E16; FM H1, H2, E2.
module SalesforceCommitmentRows
  OBJECT = IntegrationFieldCatalogue::OUTBOUND_OBJECT
  EXTERNAL_ID = IntegrationFieldCatalogue::OUTBOUND_EXTERNAL_ID
  COLUMNS = %i[id investor_id fund_id folio_id committed_amount_cents call_amount_cents collected_amount_cents
               distribution_amount_cents commitment_date].freeze

  Row = Data.define(:commitment_id, :investor_id, :external_id, :fields, :fingerprint)

  module_function

  # @param scope [ActiveRecord::Relation] the firm's commitments to consider
  # @return [rows, not_matched_count]
  def for(connection, scope)
    mapping = IntegrationFieldMapping.effective(connection, :outbound)
    accounts = matched_accounts(connection)
    columns = scope.where(entity_id: connection.entity_id).pluck(*COLUMNS)
    funds = Fund.where(id: columns.map { |c| c[2] }.uniq).pluck(:id, :name, :currency).to_h { |id, name, ccy| [id, [name, ccy]] }
    names = mapping.field_for("investor_name") ? Investor.where(id: columns.pluck(1).uniq).pluck(:id, :investor_name).to_h : {}
    rows = []
    not_matched = 0
    columns.each do |id, investor_id, fund_id, folio, committed, called, paid, distributed, commitment_date|
      account = accounts[investor_id]
      next not_matched += 1 unless account # E16

      fund_name, currency = funds.fetch(fund_id)
      values = { "account" => account, "fund" => fund_name, "folio" => folio.to_s, "currency" => currency,
                 "committed" => major(committed), "called" => major(called), "paid" => major(paid),
                 "unfunded" => major(committed.to_d - called.to_d), "distributed" => major(distributed),
                 "caphive_url" => IntegrationEventPayload.url(connection.entity, :capital_commitment_path, id),
                 "investor_name" => names[investor_id], "commitment_date" => commitment_date }
      fields = { mapping.external_id_field => "CH-#{id}" }
      mapping.rows.each { |row| fields[row.external_field] = IntegrationFieldMapping.write(row, values[row.key]) }
      rows << Row.new(commitment_id: id, investor_id:, external_id: "CH-#{id}", fields:, fingerprint: IntegrationRecordLink.fingerprint(fields))
    end
    [rows, not_matched]
  end

  # investor id → Account id, for this connection only (one query)
  def matched_accounts(connection)
    IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "Investor", external_type: "Account")
                         .pluck(:local_id, :external_id).to_h
  end

  # Major units; the mapping's "major" transform writes it as today's float (identical fingerprints, FM E1)
  def major(cents) = (cents.to_d / 100).round(2)
end
