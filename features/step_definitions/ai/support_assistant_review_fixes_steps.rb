# frozen_string_literal: true

# Steps for the review fixes of the Support Assistant's security batches B6 and B7 (docs/modules/ai/
# support_assistant_engine_fixes.md §7): link rendering, the answer check run twice, the generated jobs list,
# the signed-link strip in the tool bridge and explain_account_entry for an investor.

# Review finding 1 — no <a> in the answer leads to a host containing this text, in any spelling
Then("no link in the Support Assistant answer points to {string}") do |text|
  hrefs = sa_window_html.css("[data-ai-chat-answer] a").pluck("href").compact
  expect(hrefs.grep(/#{Regexp.escape(text)}/i)).to be_empty, "links to #{text}: #{hrefs.grep(/#{Regexp.escape(text)}/i)}"
end

# Review finding 4 — checking what was saved changes nothing (the check is stable when run again)
Then("the saved Support Assistant answer is unchanged when checked again") do
  saved = sa_last_answer.content.to_s
  expect(saved).not_to be_blank
  again = SupportAssistantAnswerFilter.new(secret_names: SupportAssistantSecretNames.current).call(saved)
  expect(again).to eq(saved)
end

# ---- S-3: the jobs list in the code copy ----------------------------------------------------------------------

Then("the copy {string} file {string} shows {string}") do |rev, path, text|
  expect(SupportAssistantCodeCopy.root(rev).join(path).read).to include(text)
end

Then("the copy {string} file {string} does not show {string}") do |rev, path, text|
  expect(SupportAssistantCodeCopy.root(rev).join(path).read).not_to include(text)
end

# Every listed job has a plain time ("every 15 minutes", "every day at 00:45"), nothing else on the line
Then("the copy {string} lists {int} scheduled jobs, each with its timing") do |rev, count|
  lines = SupportAssistantCodeCopy.root(rev).join(SupportAssistantCodeCopy::SCHEDULE_FILE).read.lines.grep(/\A- /)
  expect(lines.size).to eq(count)
  # Each line on its own: inside the Cucumber World `all` is Capybara's finder, not RSpec's `all` matcher
  lines.each { |line| expect(line).to match(%r{\A- \w+ — (?:every .+|cron [\d*/, -]+ \(UTC\))\n\z}) }
  expect(@sa_build.jobs).to eq(count)
end

# ---- S-1b: signed links stay on /mcp, never reach the Support Assistant ---------------------------------------

Given("Golden Angels has the portfolio company {string} with the document {string}") do |company, name|
  @cov_company = FactoryBot.create(:investor, entity: @entity, investor_name: company, category: "Portfolio Company",
                                              investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: company))
  FactoryBot.create(:document, entity: @entity, owner: @cov_company, user: @user, name:)
end

When("the MCP client lists the documents of the portfolio company") do
  mcp_call_tool("list_documents", { "portfolio_company_id" => @cov_company.id })
end

# The same call, as the Support Assistant makes it (McpToolBridge runs the tool in-process as the user)
Then("the Support Assistant's tools return the same documents without {string} and with {string}") do |dropped, kept|
  name, arguments = @mcp_last_call
  bridged = McpToolBridge::Tool.new(McpToolRegistry.find(name), { user: @user, entity: @entity }, nil).execute(**arguments.symbolize_keys).to_s
  expect(bridged).to include(kept)
  expect(bridged).not_to include(dropped)
  expect(bridged).to include("Board Deck")
end

# ---- explain_account_entry for an investor (review finding 2) --------------------------------------------------

Then("{string} can have an entry of folio {int} explained through the Support Assistant's tools") do |name, n|
  user = api_user(name)
  commitment = @fund.capital_commitments.order(:id)[n - 1]
  entry = AccountEntry.where(capital_commitment_id: commitment.id).order(:id).first
  tool = McpToolBridge::Tool.new(ExplainAccountEntryTool, { user:, entity: user.entity }, nil)
  text = tool.execute(id: entry.id, reporting_date: entry.reporting_date.iso8601).to_s
  expect(text).to include(entry.name), "expected the entry #{entry.name.inspect}; it was: #{text.truncate(500)}"
  expect(text).not_to include("MissingAttributeError")
end

Then("{string} cannot have an entry of folio {int} explained through the Support Assistant's tools") do |name, n|
  user = api_user(name)
  commitment = @fund.capital_commitments.order(:id)[n - 1]
  entry = AccountEntry.where(capital_commitment_id: commitment.id).order(:id).first
  tool = McpToolBridge::Tool.new(ExplainAccountEntryTool, { user:, entity: user.entity }, nil)
  expect(tool.execute(id: entry.id, reporting_date: entry.reporting_date.iso8601).to_s).to include("not found")
end

# Round-2 findings 1-3 — answers rendered straight through the two renderers (no browser): the Support Assistant's
# transcript / PDF path (outside links unwrapped) and an in-app assistant's answer (links as before)
When("the answer {string} is rendered for the Support Assistant PDF transcript") do |markdown|
  helpers = ApplicationController.helpers
  helpers.extend(SupportAssistantTranscriptHelper)
  item = Struct.new(:text, :record_names).new(markdown, {})
  @rendered_links = Nokogiri::HTML5.fragment(helpers.transcript_answer_html(item).to_s).css("a")
end

When("the answer {string} is rendered by an in-app assistant") do |markdown|
  @rendered_links = Nokogiri::HTML5.fragment(ApplicationController.helpers.ai_answer_html(markdown, mode: :rich).to_s).css("a")
end

Then("the rendered answer links to {string}") do |href|
  expect(@rendered_links.pluck("href")).to include(href)
end

Then("the rendered answer has no link to {string}") do |text|
  expect(@rendered_links.pluck("href").grep(/#{Regexp.escape(text)}/i)).to be_empty
end

Then("the rendered link to {string} opens in a new tab") do |href|
  link = @rendered_links.find { |a| a["href"] == href }
  expect(link).not_to be_nil
  expect(link["target"]).to eq("_blank")
  expect(link["rel"]).to include("noopener")
end

# Round-2 finding 4 — the jobs-list replay evaluates the revision's own initializer text: it must not reach the real
# Sidekiq (a ::Sidekiq name), run any block but a capsule's, or fail the build on a SyntaxError / NotImplementedError
When("the jobs list is replayed from an initializer that {string}") do |kind|
  body = {
    "names ::Sidekiq" => "::Sidekiq::Cron::Job.create(name: 'X', cron: '* * * * *', class: 'X')",
    "raises a NotImplementedError" => "raise NotImplementedError",
    "runs a block of its own" => "config.on(:startup) { raise 'boom' }\n  Sidekiq::Cron::Job.create(name: 'Y', cron: '* * * * *', class: 'Y')"
  }.fetch(kind)
  text = "Sidekiq.configure_server do |config|\n  #{body}\nend\n"
  @replayed_jobs = SupportAssistantCodeCopy.scheduled_jobs(text:)
end

Then("the replayed jobs list is {string}") do |expected|
  expect(@replayed_jobs.map(&:first).join(",")).to eq(expected)
end
