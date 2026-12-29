# frozen_string_literal: true

# An empty what-if scenario on a fund, as its New Scenario form saves one. Its assumptions are added on its page
class JarvisCreateFundScenario < JarvisAction
  KEY = "create_fund_scenario"
  LABEL = "Create a fund scenario"
  ABOUT = "starts a what-if scenario on a fund. The assumptions themselves are added on its page."
  FIELDS = [
    Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true),
    Field.new(name: "name", type: "line", label: "Name", about: "what the user calls it", required: true),
    Field.new(name: "as_of_date", type: "date", label: "As of", about: "YYYY-MM-DD, only if said. Otherwise it is today")
  ].freeze

  def problem
    return "That fund was not found, or you can't open it." unless fund
    return "#{fund} is a snapshot. Scenarios are made on the live fund." if fund.snapshot
    return "You can't create scenarios in #{fund.name}." unless policy_allows?(scenario, :create?)

    errors_of(scenario)
  end

  def preview
    { "icon" => "chart-dots", "tone" => "blue", "title" => "Create the scenario \"#{scenario.name}\"", "desc" => "#{fund.name}, as of #{day(scenario.as_of_date)}.",
      "notes" => ["It changes none of the fund's figures. Add its assumptions on its page."],
      "sources" => [source("name", HEARD), source(fund.name, LOOKED_UP), source("as of", inputs["as_of_date"] ? HEARD : "today")] }
  end

  def apply
    save!(scenario)
    scenario.request_run!(user_id: user.id)
    scenario
  end

  private

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))

  def scenario = @scenario ||= FundScenario.new(fund:, entity_id: fund.entity_id, user:, name: inputs["name"], as_of_date: inputs["as_of_date"] || Time.zone.today)
end
