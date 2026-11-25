# The fixed list of showcase scenarios, in display order (integration-showcase, card ②, D2). Keys are
# looked up here, never constantized. Scenarios for later milestones are listed as "coming".
module IntegrationShowcaseCatalogue
  class Unknown < StandardError; end

  Coming = Data.define(:key, :title, :milestone, :description)

  SCENARIOS = {
    "slack_test_message" => "ShowcaseSlackTestMessage",
    "access_removed_reconnect" => "ShowcaseAccessRemovedReconnect",
    "call_approved_to_slack" => "ShowcaseCallApprovedToSlack",
    "lp_pays_to_slack" => "ShowcaseLpPaysToSlack",
    "slack_message_to_note" => "ShowcaseSlackMessageToNote",
    "slack_command_to_task" => "ShowcaseSlackCommandToTask",
    "slack_command_to_event" => "ShowcaseSlackCommandToEvent",
    "lp_pays_to_crm" => "ShowcaseLpPaysToCrm",
    "won_opportunity_to_draft_lp" => "ShowcaseWonOpportunityToDraftLp",
    "portco_books_to_kpis" => "ShowcasePortcoBooksToKpis",
    "call_approved_to_webhook" => "ShowcaseCallApprovedToWebhook",
    "fund_books_both_ways" => "ShowcaseFundBooksBothWays",
    # crm-connectors-hubspot-dynamics ⑦
    "lp_pays_to_hubspot" => "ShowcaseLpPaysToHubspot",
    "deal_won_to_draft_lp_hubspot" => "ShowcaseDealWonToDraftLpHubspot",
    "lp_pays_to_dynamics" => "ShowcaseLpPaysToDynamics",
    "opportunity_won_to_draft_lp_dynamics" => "ShowcaseOpportunityWonToDraftLpDynamics",
    # document-storage-sync ⑨
    "notice_to_sharepoint" => "ShowcaseNoticeToSharepoint", "notice_to_google_drive" => "ShowcaseNoticeToGoogleDrive",
    "notice_to_box" => "ShowcaseNoticeToBox",
    # accounting-connectors ⑥
    "portco_books_to_kpis_quickbooks" => "ShowcasePortcoBooksToKpisQuickbooks",
    "portco_books_to_kpis_zoho_books" => "ShowcasePortcoBooksToKpisZohoBooks",
    "portco_books_to_kpis_tally" => "ShowcasePortcoBooksToKpisTally"
  }.freeze

  COMING = [].freeze

  module_function

  def classes
    { "ShowcaseSlackTestMessage" => ShowcaseSlackTestMessage, "ShowcaseAccessRemovedReconnect" => ShowcaseAccessRemovedReconnect,
      "ShowcaseCallApprovedToSlack" => ShowcaseCallApprovedToSlack, "ShowcaseLpPaysToSlack" => ShowcaseLpPaysToSlack,
      "ShowcaseSlackMessageToNote" => ShowcaseSlackMessageToNote, "ShowcaseSlackCommandToTask" => ShowcaseSlackCommandToTask,
      "ShowcaseSlackCommandToEvent" => ShowcaseSlackCommandToEvent, "ShowcaseLpPaysToCrm" => ShowcaseLpPaysToCrm,
      "ShowcaseWonOpportunityToDraftLp" => ShowcaseWonOpportunityToDraftLp, "ShowcasePortcoBooksToKpis" => ShowcasePortcoBooksToKpis,
      "ShowcaseCallApprovedToWebhook" => ShowcaseCallApprovedToWebhook,
      "ShowcaseLpPaysToHubspot" => ShowcaseLpPaysToHubspot, "ShowcaseDealWonToDraftLpHubspot" => ShowcaseDealWonToDraftLpHubspot,
      "ShowcaseLpPaysToDynamics" => ShowcaseLpPaysToDynamics,
      "ShowcaseOpportunityWonToDraftLpDynamics" => ShowcaseOpportunityWonToDraftLpDynamics,
      "ShowcaseFundBooksBothWays" => ShowcaseFundBooksBothWays,
      "ShowcaseNoticeToSharepoint" => ShowcaseNoticeToSharepoint, "ShowcaseNoticeToGoogleDrive" => ShowcaseNoticeToGoogleDrive,
      "ShowcaseNoticeToBox" => ShowcaseNoticeToBox,
      "ShowcasePortcoBooksToKpisQuickbooks" => ShowcasePortcoBooksToKpisQuickbooks,
      "ShowcasePortcoBooksToKpisZohoBooks" => ShowcasePortcoBooksToKpisZohoBooks, "ShowcasePortcoBooksToKpisTally" => ShowcasePortcoBooksToKpisTally }
  end

  def fetch(key)
    name = SCENARIOS[key.to_s] || raise(Unknown, "Unknown scenario #{key.to_s.truncate(40)}")
    classes.fetch(name)
  end

  # Built scenarios, then the ones still coming (a key moves from COMING to SCENARIOS as it is built)
  def entries
    SCENARIOS.keys.map { |key| fetch(key) } + COMING.reject { |c| SCENARIOS.key?(c.key) }
  end
end
