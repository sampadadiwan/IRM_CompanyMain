# Base for "Deal won → draft LP" on HubSpot and Dynamics 365 (crm-connectors-hubspot-dynamics ⑦, H17, H19):
# fundraising wins a deal for a new LP in the simulated CRM; CapHive's fetch puts it in Review; an admin accepts it
# into Showcase Fund I; the new investor and commitment exist, linked to the deal and the account. A subclass names
# the connector and how its CRM records a won deal (#won_records).
class ShowcaseCrmDealWon < IntegrationShowcaseScenario
  class << self
    attr_reader :crm_key

    def crm(key, _vendor, deal_word)
      @crm_key = key
      step "Fundraising wins #{deal_word == 'deal' ? 'a deal' : 'an opportunity'} for a new LP", side: "vendor", method_name: :win
      step "Sync now: CapHive fetches it into Review", side: "caphive", method_name: :fetch
      step "Accept it into Showcase Fund I", side: "caphive", method_name: :accept
      step "The investor and commitment exist, linked", side: "caphive", method_name: :linked
    end
  end

  def connection = showcase&.crm_connection(self.class.crm_key)

  def ready_checks
    super + [{ ok: connection&.deliverable?, label: "Simulated #{self.class.vendor} connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  # [account record type, account fields, deal record type, deal fields given the account id]
  def won_records(_name) = raise(NotImplementedError)

  def win
    tag = ShowcaseSlackCapture.tag
    ctx["tag"] = tag
    account_type, account_fields, deal_type, deal_fields = won_records("Prospect LP #{tag}")
    account = IntegrationSimulatedRecord.write!(connection, account_type, account_fields, origin: "console", user:)
    deal = IntegrationSimulatedRecord.write!(connection, deal_type, deal_fields.call(account.external_id), origin: "console", user:)
    ctx["deal"] = deal.external_id
    Result.of(vendor: "#{connection.deal_word.capitalize} “Prospect LP #{tag} — Fund I” · 2,00,00,000 · won")
  end

  def fetch
    IntegrationPassJob.perform_now(connection.id, "manual", user&.id)
    type = IntegrationFieldMapping.effective(connection, :inbound).object
    item = connection.integration_review_items.find_by(external_type: type, external_id: ctx["deal"])
    pass = connection.integration_sync_runs.where(kind: "pass").last
    check!(item&.pending?, expected: "the #{connection.deal_word} in Review", got: item ? item.status : "#{pass&.display_status}: #{pass&.error_message}")
    ctx["item_id"] = item.id
    Result.of(caphive: "Review: #{item.fields['name']} · #{pass.display_status} (read #{pass.read_count})",
              links: [{ "label" => "Review tab", "path" => url_helpers.integration_connection_path(connection, tab: "review") }])
  end

  def accept
    item = connection.integration_review_items.find(ctx["item_id"])
    params = { investor_name: "Prospect LP #{ctx['tag']}", primary_email: "prospect+#{ctx['tag'].downcase}@example.com",
               fund_id: showcase.fund.id, amount: "20000000", folio_id: "PROS-#{ctx['tag']}" }
    result = IntegrationReviewAccept.call(item, user, ActionController::Parameters.new(params).permit!)
    check!(result.ok, expected: "accepted", got: result.message)
    ctx["commitment_id"] = result.record.id
    Result.of(caphive: "Accepted: #{result.record.investor.investor_name} · #{result.record.folio_id} · onboarding not completed",
              links: [{ "label" => "Open commitment", "path" => url_helpers.capital_commitment_path(result.record) }])
  end

  def linked
    commitment = CapitalCommitment.find_by!(id: ctx["commitment_id"], entity_id: entity.id)
    deal = IntegrationRecordLink.find_for_local(connection, commitment, IntegrationFieldMapping.effective(connection, :inbound).object)
    account = IntegrationRecordLink.find_for_local(connection, commitment.investor, "Account")
    check!(deal && account && !commitment.onboarding_completed, expected: "commitment ↔ #{connection.deal_word}, investor ↔ account, onboarding open",
                                                                got: "#{connection.deal_word} #{deal ? 'linked' : 'missing'}, account #{account ? 'linked' : 'missing'}")
    Result.of(caphive: "#{commitment.investor.investor_name} matched to its #{connection.connector.account_word}; commitment linked to the #{connection.deal_word}",
              links: [{ "label" => "Open investor", "path" => url_helpers.investor_path(commitment.investor) }])
  end
end
