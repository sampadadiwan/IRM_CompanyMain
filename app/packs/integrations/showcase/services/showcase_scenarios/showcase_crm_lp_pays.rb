# Base for "LP pays → CRM updated" on HubSpot and Dynamics 365 (crm-connectors-hubspot-dynamics ⑦, H16, H18): the
# showcase LPs are matched to their CRM accounts; an LP's verified full payment updates that commitment's record in
# the simulated CRM. CapHive's event, delivery job and the connector's client run for real. Which object and fields
# hold the figures comes from the connection's effective mapping, so the base needs only the connector key.
class ShowcaseCrmLpPays < IntegrationShowcaseScenario
  class << self
    attr_reader :crm_key

    def crm(key, vendor)
      @crm_key = key
      step "Match the showcase LPs to their #{vendor} accounts", side: "caphive", method_name: :match
      step "An approved call with a remittance per LP", side: "caphive", method_name: :create_call
      step "Record Showcase LP 01's verified full payment", side: "caphive", method_name: :record_payment
      step "The delivery job sends it", side: "caphive", method_name: :deliver
      step "#{vendor} shows Showcase LP 01 paid", side: "vendor", method_name: :record_updated
    end
  end

  def connection = showcase&.crm_connection(self.class.crm_key)

  def ready_checks
    super + [{ ok: connection&.deliverable?, label: "Simulated #{self.class.vendor} connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  def match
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
    run = connection.integration_sync_runs.where(event_name: "capital_remittance.paid", subject: remittance).last
    check!(run.present?, expected: "one Activity entry for the payment", got: "none")
    ctx["run_id"] = run.id
    Result.of(caphive: "#{remittance.investor_name}: Paid (verified) · Activity: #{run.display_status}")
  end

  def deliver = ShowcaseSlackEvents.deliver!(connection, ctx["run_id"], self)

  def record_updated
    commitment = CapitalCommitment.find_by!(id: ctx["commitment_id"], entity_id: entity.id)
    mapping = IntegrationFieldMapping.effective(connection, :outbound)
    paid_field = mapping.field_for("paid")
    record = connection.integration_simulated_records.live.of_type(mapping.object).find { |r| r.fields[mapping.external_id_field] == "CH-#{commitment.id}" }
    paid = (commitment.collected_amount_cents.to_d / 100).round(2)
    check!(record && BigDecimal(record.fields[paid_field].to_s) == paid, expected: "#{paid_field} #{paid.to_s('F')}",
                                                                         got: record ? record.fields[paid_field].to_s : "no record")
    Result.of(vendor: "#{mapping.object} CH-#{commitment.id}: #{paid_field} #{record.fields[paid_field]}",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(connection, tab: mapping.object) }])
  end
end
