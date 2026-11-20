# The fixed list of showcase scenarios, in display order (integration-showcase, card ②, D2). Keys are
# looked up here, never constantized. Scenarios for later milestones are listed as "coming".
module IntegrationShowcaseCatalogue
  class Unknown < StandardError; end

  Coming = Data.define(:key, :title, :milestone, :description)

  SCENARIOS = {
    "slack_test_message" => "ShowcaseSlackTestMessage"
  }.freeze

  COMING = [
    Coming.new(key: "call_approved_to_slack", title: "Call approved → Slack", milestone: "M1",
               description: "Approve a capital call; the team's Slack channel is told."),
    Coming.new(key: "lp_pays_to_slack", title: "LP pays → Slack", milestone: "M1",
               description: "Record an LP's full payment; Slack says how many have paid (with names if switched on)."),
    Coming.new(key: "slack_message_to_note", title: "Slack message → note", milestone: "M1",
               description: "A Slack user saves a message to CapHive; it becomes a note on the LP."),
    Coming.new(key: "slack_command_to_task", title: "Slack command → task", milestone: "M1",
               description: "/caphive task … creates a task for the right person."),
    Coming.new(key: "slack_command_to_event", title: "Slack command → event", milestone: "M1",
               description: "/caphive event … puts a meeting on the LP's calendar."),
    Coming.new(key: "access_removed_reconnect", title: "Access removed → reconnect", milestone: "M1",
               description: "Slack refuses CapHive; one alert; reconnect; messages flow again."),
    Coming.new(key: "lp_pays_to_crm", title: "LP pays → CRM updated", milestone: "M2",
               description: "Record a payment; the LP's CRM account shows paid to date."),
    Coming.new(key: "won_opportunity_to_draft_lp", title: "Opportunity won → draft LP", milestone: "M2",
               description: "Mark an opportunity Closed Won; a draft investor and commitment appear to review."),
    Coming.new(key: "portco_books_to_kpis", title: "Portco books → KPIs", milestone: "M3",
               description: "A portfolio company's P&L arrives as KPIs to approve.")
  ].freeze

  module_function

  def classes
    { "ShowcaseSlackTestMessage" => ShowcaseSlackTestMessage }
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
