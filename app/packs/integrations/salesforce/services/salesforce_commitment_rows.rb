# One CapHive commitment record per commitment of a matched investor (salesforce-connector card ③, D1):
# fund, folio, currency, committed, called, paid, unfunded (= committed − called), distributed and a link
# to the commitment in CapHive. Three queries for any number of commitments; amounts in major units of
# the fund's currency. Worked examples H9–H11, E15, E16.
module SalesforceCommitmentRows
  OBJECT = "CapHive_Commitment__c".freeze
  EXTERNAL_ID = "CapHive_Id__c".freeze
  COLUMNS = %i[id investor_id fund_id folio_id committed_amount_cents call_amount_cents collected_amount_cents
               distribution_amount_cents].freeze

  Row = Data.define(:commitment_id, :investor_id, :external_id, :fields, :fingerprint)

  module_function

  # @param scope [ActiveRecord::Relation] the firm's commitments to consider
  # @return [rows, not_matched_count]
  def for(connection, scope)
    accounts = matched_accounts(connection)
    columns = scope.where(entity_id: connection.entity_id).pluck(*COLUMNS)
    funds = Fund.where(id: columns.map { |c| c[2] }.uniq).pluck(:id, :name, :currency).to_h { |id, name, ccy| [id, [name, ccy]] }
    rows = []
    not_matched = 0
    columns.each do |id, investor_id, fund_id, folio, committed, called, paid, distributed|
      account = accounts[investor_id]
      next not_matched += 1 unless account # E16

      fund_name, currency = funds.fetch(fund_id)
      fields = { EXTERNAL_ID => "CH-#{id}", "Account__c" => account, "Fund__c" => fund_name, "Folio__c" => folio.to_s,
                 "Currency__c" => currency, "Committed__c" => major(committed), "Called__c" => major(called),
                 "Paid__c" => major(paid), "Unfunded__c" => major(committed.to_d - called.to_d), "Distributed__c" => major(distributed),
                 "CapHive_URL__c" => IntegrationEventPayload.url(connection.entity, :capital_commitment_path, id) }
      rows << Row.new(commitment_id: id, investor_id:, external_id: "CH-#{id}", fields:, fingerprint: IntegrationRecordLink.fingerprint(fields))
    end
    [rows, not_matched]
  end

  # investor id → Account id, for this connection only (one query)
  def matched_accounts(connection)
    IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "Investor", external_type: "Account")
                         .pluck(:local_id, :external_id).to_h
  end

  def major(cents) = (cents.to_d / 100).round(2).to_f
end
