# Showcase scenario (integration-showcase M2, salesforce-connector H16): fundraising marks an opportunity
# for a new LP Closed Won in the simulated Salesforce; CapHive's fetch puts it in the review list; an
# admin accepts it into Showcase Fund I; the new investor and commitment exist, linked.
class ShowcaseWonOpportunityToDraftLp < IntegrationShowcaseScenario
  scenario key: "won_opportunity_to_draft_lp", title: "Opportunity won → draft LP", milestone: "M2",
           description: "Mark an opportunity Closed Won; a draft investor and commitment appear to review.", vendor: "Salesforce"

  step "Fundraising wins an opportunity for a new LP", side: "vendor", method_name: :win
  step "Sync now: CapHive fetches it into Review", side: "caphive", method_name: :fetch
  step "Accept it into Showcase Fund I", side: "caphive", method_name: :accept
  step "The investor and commitment exist, linked", side: "caphive", method_name: :linked

  def ready_checks
    super + [{ ok: showcase&.salesforce_connection&.deliverable?, label: "Simulated Salesforce connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  def win
    connection = showcase.salesforce_connection
    tag = ShowcaseSlackCapture.tag
    ctx["tag"] = tag
    account = IntegrationSimulatedRecord.write!(connection, "Account", { "Name" => "Prospect LP #{tag}", "Type" => "Prospect" }, origin: "console", user:)
    opportunity = IntegrationSimulatedRecord.write!(connection, "Opportunity", {
                                                      "Name" => "Prospect LP #{tag} — Fund I", "AccountId" => account.external_id, "Amount" => "20000000",
                                                      "CloseDate" => Time.zone.today.iso8601, "StageName" => "Closed Won", "IsWon" => "true",
                                                      "OwnerName" => user.full_name
                                                    }, origin: "console", user:)
    ctx["opportunity"] = opportunity.external_id
    Result.of(vendor: "Opportunity “#{opportunity.fields['Name']}” · 2,00,00,000 · Closed Won")
  end

  def fetch
    connection = showcase.salesforce_connection
    IntegrationPassJob.perform_now(connection.id, "manual", user&.id)
    item = connection.integration_review_items.find_by(external_type: "Opportunity", external_id: ctx["opportunity"])
    pass = connection.integration_sync_runs.where(kind: "pass").last
    check!(item&.pending?, expected: "the opportunity in Review", got: item ? item.status : "#{pass&.display_status}: #{pass&.error_message}")
    ctx["item_id"] = item.id
    Result.of(caphive: "Review: #{item.fields['name']} · #{pass.display_status} (read #{pass.read_count})",
              links: [{ "label" => "Review tab", "path" => url_helpers.integration_connection_path(connection, tab: "review") }])
  end

  def accept
    item = showcase.salesforce_connection.integration_review_items.find(ctx["item_id"])
    params = { investor_name: "Prospect LP #{ctx['tag']}", primary_email: "prospect+#{ctx['tag'].downcase}@example.com",
               fund_id: showcase.fund.id, amount: "20000000", folio_id: "PROS-#{ctx['tag']}" }
    result = IntegrationReviewAccept.call(item, user, ActionController::Parameters.new(params).permit!)
    check!(result.ok, expected: "accepted", got: result.message)
    ctx["commitment_id"] = result.record.id
    Result.of(caphive: "Accepted: #{result.record.investor.investor_name} · #{result.record.folio_id} · onboarding not completed",
              links: [{ "label" => "Open commitment", "path" => url_helpers.capital_commitment_path(result.record) }])
  end

  def linked
    connection = showcase.salesforce_connection
    commitment = CapitalCommitment.find_by!(id: ctx["commitment_id"], entity_id: entity.id)
    opp = IntegrationRecordLink.find_for_local(connection, commitment, "Opportunity")
    account = IntegrationRecordLink.find_for_local(connection, commitment.investor, "Account")
    check!(opp && account && !commitment.onboarding_completed, expected: "commitment ↔ opportunity, investor ↔ account, onboarding open",
                                                               got: "opportunity #{opp ? 'linked' : 'missing'}, account #{account ? 'linked' : 'missing'}")
    Result.of(caphive: "#{commitment.investor.investor_name} matched to its Account; commitment linked to the opportunity",
              links: [{ "label" => "Open investor", "path" => url_helpers.investor_path(commitment.investor) }])
  end
end
