# Showcase scenario (crm-connectors-hubspot-dynamics H17): a deal for a new LP moves to Closed won in the simulated
# HubSpot; it is fetched into Review and accepted into a draft investor and commitment.
class ShowcaseDealWonToDraftLpHubspot < ShowcaseCrmDealWon
  scenario key: "deal_won_to_draft_lp_hubspot", title: "Deal won → draft LP (HubSpot)", milestone: "M2",
           description: "Move a HubSpot deal to Closed won; a draft investor and commitment appear to review.", vendor: "HubSpot"
  crm "hubspot", "HubSpot", "deal"

  def won_records(name)
    deal = lambda do |company_id|
      { "dealname" => "#{name} — Fund I", "amount" => "20000000", "closedate" => Time.zone.today.iso8601, "dealstage" => "closedwon",
        "associatedcompanyid" => company_id }
    end
    ["companies", { "name" => name }, "deals", deal]
  end
end
