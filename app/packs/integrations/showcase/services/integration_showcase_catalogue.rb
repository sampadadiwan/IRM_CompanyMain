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
    "slack_command_to_event" => "ShowcaseSlackCommandToEvent"
  }.freeze

  COMING = [
    Coming.new(key: "lp_pays_to_crm", title: "LP pays → CRM updated", milestone: "M2",
               description: "Record a payment; the LP's CRM account shows paid to date."),
    Coming.new(key: "won_opportunity_to_draft_lp", title: "Opportunity won → draft LP", milestone: "M2",
               description: "Mark an opportunity Closed Won; a draft investor and commitment appear to review."),
    Coming.new(key: "portco_books_to_kpis", title: "Portco books → KPIs", milestone: "M3",
               description: "A portfolio company's P&L arrives as KPIs to approve.")
  ].freeze

  module_function

  def classes
    { "ShowcaseSlackTestMessage" => ShowcaseSlackTestMessage, "ShowcaseAccessRemovedReconnect" => ShowcaseAccessRemovedReconnect,
      "ShowcaseCallApprovedToSlack" => ShowcaseCallApprovedToSlack, "ShowcaseLpPaysToSlack" => ShowcaseLpPaysToSlack,
      "ShowcaseSlackMessageToNote" => ShowcaseSlackMessageToNote, "ShowcaseSlackCommandToTask" => ShowcaseSlackCommandToTask,
      "ShowcaseSlackCommandToEvent" => ShowcaseSlackCommandToEvent }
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
