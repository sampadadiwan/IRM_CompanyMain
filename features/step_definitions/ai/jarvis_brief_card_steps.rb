# frozen_string_literal: true

# Steps for the Brief me card (docs/modules/ai/jarvis/jarvis_brief_me_design.md): JarvisBrief.for is stubbed to a realistic contract-shaped
# hash, so these scenarios test the view and the wiring (read_briefing, card, marker, PDF), not the data queries. Helpers are prefixed `jbm_`.

module JarvisBriefMeSteps
  # What JarvisBrief.for returns for a busy firm; `through` is "now" so the marker can be checked against the frozen clock
  def jbm_fixture(window)
    words = window == "last_brief" ? "since your last brief, 18 Dec 2026 18:20" : "this week"
    { "since" => "18 Dec 2026 18:20", "through" => Time.zone.now.iso8601, "firm" => "Demo Capital", "window" => window, "window_words" => words,
      "layout" => {
        "verdict" => { "tone" => "bad", "text" => "2 things need you today: Call 5 is overdue. ₹4.25 cr came in." },
        "tiles" => [{ "label" => "Overdue", "value" => "1", "sub" => "Call 5", "tone" => "bad" }, { "label" => "Money in", "value" => "₹4.25 cr" }],
        "tables" => [
          { "title" => "Coming up — next 7 days", "columns" => [{ "label" => "Date" }, { "label" => "What" }, { "label" => "Amount", "num" => true }],
            "rows" => [{ "cells" => ["22 Dec 2026", "KYC expires: Anil Kulkarni", "—"] }], "total" => 1 },
          { "title" => "Money moved since your last brief", "columns" => [{ "label" => "Who" }, { "label" => "Amount", "num" => true }],
            "rows" => [{ "cells" => ["Gita Nair", "₹1.10 cr"] }], "total" => 1 }
        ], "trends" => []
      },
      "flags" => [
        { "id" => "f1", "severity" => "high", "text" => "Call 5 is overdue; Gita Nair has not paid.", "kind" => "issue", "who" => "investor",
          "actions" => [{ "label" => "Open Call 5", "path" => "/capital_calls" }], "key" => "call5", "new" => true },
        { "id" => "f2", "severity" => "low", "text" => "Call 3 is fully collected.", "kind" => "good", "who" => "fund", "actions" => [], "key" => "call3" }
      ],
      "ask_next" => ["Who hasn't paid Call 5?", "What's due next week?", "Tom & <b>Jerry</b>?"],
      "spoken" => { "verdict" => "Two things need you today.", "needs" => ["Call 5 is overdue."], "good" => ["Call 3 is fully collected."],
                    "money_in" => "4.25 crore rupees", "more_on_screen" => 3 },
      "empty" => false }
  end

  def jbm_empty(window)
    jbm_fixture(window).merge("layout" => { "verdict" => nil, "tiles" => [], "tables" => [], "trends" => [] }, "flags" => [], "ask_next" => [],
                              "spoken" => { "verdict" => "All clear." }, "empty" => true)
  end

  def jbm_stub(kind)
    @jbm_windows = []
    allow(JarvisBrief).to receive(:for) do |_user, window: "week", **|
      @jbm_windows << window
      kind == :empty ? jbm_empty(window) : jbm_fixture(window)
    end
  end

  def jbm_html = Nokogiri::HTML(@jbm_html)
end

World(JarvisBriefMeSteps)

Given("the brief of Demo Capital is busy") { jbm_stub(:busy) }
Given("the brief of Demo Capital is empty") { jbm_stub(:empty) }

When("Jarvis calls read_briefing with window {string} as {string}") do |window, ref|
  jarvis_sign_in_as(@jbc_session.user)
  jarvis_tool_call(@jbc_session, ref, "read_briefing", { window: })
  @jbm_html = @jarvis_json["screen_html"]
end

When("Jarvis calls read_briefing as {string} and the card is kept") do |ref|
  jarvis_sign_in_as(@jbc_session.user)
  jarvis_tool_call(@jbc_session, ref, "read_briefing", {})
  @jbm_html = @jarvis_json["screen_html"]
end

When("Meera downloads the brief PDF") do
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  @jbm_marker = jbc_marker(jarvis_user_named("Meera"))
  page.driver.browser.process(:get, "/jarvis_briefing.pdf?window=last_brief", {})
  @jbm_response = page.driver.response
end

Given("the server has no Chrome") do
  allow(FerrumPdf).to receive(:with_browser).and_raise(Ferrum::BinaryNotFoundError, "Could not find an executable for the browser")
  allow(ErrorReport).to receive(:notify)
end

Then("the user is sent back with {string}") do |message|
  expect(@jbm_response.status).to eq(302)
  expect(page.driver.request.env["rack.session"]["flash"]["flashes"]["alert"]).to eq(message)
end

Then("the developers are told about the missing browser") do
  expect(ErrorReport).to have_received(:notify).with(an_instance_of(Ferrum::BinaryNotFoundError), hash_including(source: "JarvisBriefingsController#show"))
end

When("Meera downloads the brief PDF of another window") do
  page.driver.browser.process(:get, "/jarvis_briefing.pdf?window=bogus", {})
  @jbm_response = page.driver.response
end

When("{word} posts a read_briefing for Meera's session") do |poster|
  jarvis_sign_in_as(jarvis_user_named(poster))
  jarvis_tool_call(@jbc_session, "x1", "read_briefing", {})
end

Then("the screen goes to the {string} slot") { |slot| expect(@jarvis_json["slot"]).to eq(slot) }
Then("the screen is not a deep run card") { expect(jbm_html.css("[data-jarvis-run-id], [data-jarvis-live]")).to be_empty }
Then("the model hears the spoken verdict {string}") { |text| expect(jarvis_for_model.dig("data", "verdict")).to eq(text) }
Then("the model hears no card html") { expect(jarvis_for_model.to_json).not_to include("jv-rv") }
Then("the brief was built for the window {string}") { |window| expect(@jbm_windows.last).to eq(window) }
Then("the card header says {string}") { |text| expect(jbm_html.at_css("[data-jarvis-brief] .card-body > div").text.squish).to eq(text) }
Then("the card shows the verdict {string}") { |text| expect(jbm_html.at_css("[data-review-verdict]").text).to include(text) }
Then("the card has a Needs you item {string} marked New") do |text|
  need = jbm_html.css(".jv-rv-need").find { |node| node.text.include?(text) }
  expect(need.at_css("[data-flag-new]").text).to eq("New")
end
Then("the card has a Coming up table with {string}") do |text|
  table = jbm_html.at_css("[data-review-table='Coming up — next 7 days']")
  expect(table.text).to include(text)
end
Then("the card has {int} Ask next chips") { |count| expect(jbm_html.css("[data-action='click->jarvis#askNext']").size).to eq(count) }
Then("the Ask next chip {string} carries its question") do |text|
  expect(jbm_html.css("[data-question]").pluck("data-question")).to include(text)
end
Then("the card has a Download PDF link") { expect(jbm_html.at_css("a[data-brief-pdf]")["href"]).to eq("/jarvis_briefing.pdf?window=#{@jbm_windows.last}") }
Then("the card escapes the chip text") do
  expect(@jbm_html).to include("Tom &amp; &lt;b&gt;Jerry&lt;/b&gt;?")
  expect(@jbm_html).not_to include("<b>Jerry</b>")
end
Then("the card says All clear") do
  expect(jbm_html.at_css("[data-brief-empty]").text).to include("All clear")
  expect(jbm_html.css("[data-review-layout]")).to be_empty
end
Then("the read was refused as {string}") { |text| expect(jarvis_for_model).to include(text) }
Then("the PDF comes back as an attachment") do
  expect(@jbm_response.status).to eq(200)
  expect(@jbm_response.headers["Content-Type"]).to include("application/pdf")
  expect(@jbm_response.headers["Content-Disposition"]).to match(/attachment; filename="brief-\d{8}\.pdf"/)
  expect(@jbm_response.body[0, 4]).to eq("%PDF")
end
Then("the PDF did not move Meera's marker") { expect(jbc_marker(jarvis_user_named("Meera"))).to eq(@jbm_marker) }
Then("the PDF asked for the window {string}") { |window| expect(@jbm_windows.last).to eq(window) }
