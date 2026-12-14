# Showcase scenario (integration-showcase M2, salesforce-connector H15): the showcase LPs are matched to
# their Salesforce Accounts; an LP's verified full payment updates that commitment's CapHive commitment
# record in the simulated Salesforce. CapHive's event, delivery job and Salesforce client run for real.
class ShowcaseLpPaysToCrm < IntegrationShowcaseScenario
  scenario key: "lp_pays_to_crm", title: "LP pays → CRM updated", milestone: "M2",
           description: "Record a payment; the LP's CRM account shows paid to date.", vendor: "Salesforce"

  step "Match the showcase LPs to their Salesforce Accounts", side: "caphive", method_name: :match
  step "An approved call with a remittance per LP", side: "caphive", method_name: :create_call
  step "Record Showcase LP 01's verified full payment", side: "caphive", method_name: :record_payment
  step "The delivery job sends it", side: "caphive", method_name: :deliver
  step "Salesforce shows Showcase LP 01 paid", side: "vendor", method_name: :record_updated

  def ready_checks
    super + [{ ok: showcase&.salesforce_connection&.deliverable?, label: "Simulated Salesforce connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  def match
    connection = showcase.salesforce_connection
    ours = IntegrationMatcher.suggest(connection).select { |s| s.investor_name.start_with?("Showcase LP") }
    IntegrationMatcher.confirm!(connection, ours.map { |s| [s.investor_id, s.account_id] })
    matched = IntegrationMatcher.links(connection).where(local_id: showcase.investor_ids).count
    check!(matched == showcase.investor_ids.size, expected: "#{showcase.investor_ids.size} LPs matched", got: matched.to_s)
    Result.of(caphive: "Matches: #{matched} showcase LPs matched",
              links: [{ "label" => "Matches tab", "path" => url_helpers.integration_connection_path(connection, tab: "matches") }])
  end

  def create_call
    call = ShowcaseSlackEvents.create_call!(showcase, user, approved: true)
    ShowcaseSlackEvents.create_remittances!(call)
    ctx["call_id"] = call.id
    Result.of(caphive: "#{call.name} · approved · 20 remittances", links: [{ "label" => "Open call", "path" => url_helpers.capital_call_path(call) }])
  end

  def record_payment
    remittance = CapitalRemittance.where(capital_call_id: ctx["call_id"], entity_id: entity.id).order(:id).first
    remittance.collected_amount_cents = remittance.call_amount_cents
    remittance.verified = true
    remittance.status = "Paid"
    remittance.save!(validate: false)
    ctx["commitment_id"] = remittance.capital_commitment_id
    run = showcase.salesforce_connection.integration_sync_runs.where(event_name: "capital_remittance.paid", subject: remittance).last
    check!(run.present?, expected: "one Activity entry for the payment", got: "none")
    ctx["run_id"] = run.id
    Result.of(caphive: "#{remittance.investor_name}: Paid (verified) · Activity: #{run.display_status}")
  end

  def deliver = ShowcaseSlackEvents.deliver!(showcase.salesforce_connection, ctx["run_id"], self)

  def record_updated
    commitment = CapitalCommitment.find_by!(id: ctx["commitment_id"], entity_id: entity.id)
    record = showcase.salesforce_connection.integration_simulated_records.live.of_type("CapHive_Commitment__c")
                     .find { |r| r.fields["CapHive_Id__c"] == "CH-#{commitment.id}" }
    paid = (commitment.collected_amount_cents.to_d / 100).round(2)
    check!(record && BigDecimal(record.fields["Paid__c"].to_s) == paid, expected: "Paid__c #{paid.to_s('F')}", got: record ? record.fields["Paid__c"].to_s : "no record")
    Result.of(vendor: "CapHive commitment CH-#{commitment.id}: Paid #{record.fields['Paid__c']} · Unfunded #{record.fields['Unfunded__c']} (#{record.fields['Currency__c']})",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(showcase.salesforce_connection, tab: "CapHive_Commitment__c") }])
  end
end
