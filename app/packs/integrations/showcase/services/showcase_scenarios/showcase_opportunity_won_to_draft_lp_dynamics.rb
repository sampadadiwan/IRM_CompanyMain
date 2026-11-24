# Showcase scenario (crm-connectors-hubspot-dynamics H19): an opportunity for a new LP is closed as won in the
# simulated Dynamics 365; it is fetched into Review and accepted into a draft investor and commitment.
class ShowcaseOpportunityWonToDraftLpDynamics < ShowcaseCrmDealWon
  scenario key: "opportunity_won_to_draft_lp_dynamics", title: "Opportunity won → draft LP (Dynamics 365)", milestone: "M2",
           description: "Close a Dynamics 365 opportunity as won; a draft investor and commitment appear to review.", vendor: "Dynamics 365"
  crm "dynamics", "Dynamics 365", "opportunity"

  def won_records(name)
    opportunity = lambda do |account_id|
      { "name" => "#{name} — Fund I", "parentaccountid" => account_id, "estimatedvalue" => "20000000", "actualvalue" => "20000000",
        "actualclosedate" => Time.zone.today.iso8601, "statecode" => "1", "statuscode" => "3" }
    end
    ["account", { "name" => name }, "opportunity", opportunity]
  end
end
