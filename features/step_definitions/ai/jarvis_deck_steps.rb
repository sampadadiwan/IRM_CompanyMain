# frozen_string_literal: true

# Steps for add-jarvis-wow phase 3 (IC deck): the builder is driven directly (the spoken `build_deck` tool is wired after Outbox
# phase 6, see design.md › Changed during the build), the deck page is used as a person would. Helpers are prefixed `jdk_`.
# Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 3 (H409, H410, E418–E422, X405–X408).
module JarvisDeckSteps
  # The user's open session, started straight in the database (the browser feature has no JSON driver to start one)
  def jdk_session(user = @user)
    JarvisSession.where(user_id: user.id, status: "open").order(:id).last ||
      JarvisSession.create!(entity_id: user.entity_id, user_id: user.id, status: "open", expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                            lookup_limit: 150, minute_limit: 30)
  end

  def jdk_write(session, call_ref, rows, tool: "list_capital_remittances")
    JarvisResultCache.write(session, call_ref, { tool:, args: {}, columns: rows.first.keys, rows:, total: rows.size, fetched_at: Time.current.iso8601 })
  end

  # Three answers of the sitting: who is late on Call 4, called vs paid by call, Revenue by company across two quarters
  def jdk_three_answers(session)
    jdk_write(session, "fc_1", [{ "investor" => "Bhavna Shah", "capital_call" => "Call 4", "call_amount" => "₹85,00,000.00" },
                                { "investor" => "Anil Kulkarni", "capital_call" => "Call 4", "call_amount" => "₹1,10,00,000.00" }])
    jdk_write(session, "fc_2", [{ "capital_call" => "Call 1", "called" => "₹10,00,00,000.00" }, { "capital_call" => "Call 2", "called" => "₹12,00,00,000.00" },
                                { "capital_call" => "Call 3", "called" => "₹15,00,00,000.00" }])
    quarters = ["31/03/2026", "30/06/2026"]
    figures = { "Saffron Foods" => [42.0, 47.5], "Kestrel Labs" => [18.2, 16.9] }
    jdk_write(session, "fc_3", figures.flat_map { |company, values| quarters.zip(values).map { |quarter, value| jarvis_kpi_row(company, quarter, value) } },
              tool: "list_portfolio_kpis")
  end

  JDK_SPECS = [{ "call_ref" => "fc_1", "show" => "table", "args" => { "columns" => %w[investor call_amount], "title" => "Late on Call 4" } },
               { "call_ref" => "fc_2", "show" => "chart", "args" => { "x" => "capital_call", "y" => "called", "kind" => "bar" } },
               { "call_ref" => "fc_3", "show" => "table",
                 "args" => { "pivot" => { "rows" => ["portfolio_company"], "across" => "as_of", "value" => "value" } } }].freeze

  def jdk_build(specs, caption: nil)
    @jdk_result = JarvisDeckBuilder.call(session: jdk_session, slides: specs, caption:)
    @jdk_deck = @jdk_result[:deck]
  end

  # The "deck ready" line the spoken tool puts on the panel
  def jdk_ready_html(deck) = ApplicationController.render(partial: "jarvis_decks/ready_link", formats: [:html], locals: { deck: })

  def jdk_deck = JarvisDeck.find(@jdk_deck.id)
  def jdk_open = visit(jarvis_deck_path(@jdk_deck))
  def jdk_slide_text(index) = find("#jarvis_deck_slide_card_#{index}").text
end

World(JarvisDeckSteps)

# ── Setup ──

Given("Meera has three answers in this sitting") do
  jdk_three_answers(jdk_session)
end

Given("Meera has an IC deck built from those answers") do
  jdk_three_answers(jdk_session)
  jdk_build(JarvisDeckSteps::JDK_SPECS)
  expect(@jdk_deck).to be_present, @jdk_result.inspect
end

Given("Meera's deck was reviewed") do
  @jdk_deck.review!(@user)
end

# ── Building ──

When("Jarvis builds a deck from {string}, {string} and {string}") do |_first, _second, _third|
  jdk_build(JarvisDeckSteps::JDK_SPECS)
end

When("Jarvis builds a deck from {int} slides naming the answers") do |count|
  refs = %w[fc_1 fc_2 fc_3]
  specs = Array.new(count) { |i| JarvisDeckSteps::JDK_SPECS[i % 3].merge("call_ref" => refs[i % 3]) }
  jdk_build(specs)
end

When("Jarvis builds a deck from {string} and {string}") do |_first, _second|
  jdk_build(JarvisDeckSteps::JDK_SPECS.first(2))
end

When("Jarvis builds a deck with no slides") do
  jdk_build([])
end

When("the lookup {string} leaves the session's cache") do |call_ref|
  JarvisLimits.redis.del(JarvisResultCache.key(jdk_session, call_ref))
end

When("Bhavna Shah pays after the deck was built and the lookup is refreshed") do
  jdk_write(jdk_session, "fc_1", [{ "investor" => "Bhavna Shah", "capital_call" => "Call 4", "call_amount" => "₹0.00" }])
end

# ── The page ──

When("Meera opens her deck") { jdk_open }

When("Meera saves slide {int}'s title as {string}") do |number, title|
  jdk_open unless page.has_css?("#jarvis_deck")
  fill_in("jarvis_deck_slide_title_#{number - 1}", with: title)
  click_button("jarvis_deck_slide_save_#{number - 1}")
end

# Posted directly: the field's maxlength would cut the text in the browser, but the server must refuse it all the same
When("Meera posts slide {int}'s title with {int} characters") do |number, length|
  jdk_open
  page.driver.header("Accept", "text/html")
  page.driver.submit(:patch, jarvis_deck_path(@jdk_deck), { slide_titles: { (number - 1).to_s => "x" * length } })
end

When("Meera confirms Mark reviewed") do
  click_button("confirm_review_jarvis_deck")
end

# ── Outcomes ──

Then("the deck is built with {int} slides") do |count|
  expect(@jdk_deck).to be_present, @jdk_result.inspect
  expect(jdk_deck.slides.size).to eq(count)
end

Then("the deck is a draft titled {string}") do |title|
  expect(jdk_deck.status).to eq("draft")
  expect(jdk_deck.title).to eq(title)
end

Then("the deck notes say {string}") do |text|
  expect(@jdk_result[:notes].join("; ")).to include(text)
end

Then("no deck is built and Jarvis is told {string}") do |text|
  expect(@jdk_deck).to be_nil
  expect(@jdk_result[:refusal]).to include(text)
  expect(JarvisDeck.where(user_id: @user.id)).to be_empty
end

Then("slide {int} of the deck has the columns {string}") do |number, columns|
  expect(jdk_slide_text(number - 1)).to include(*columns.split(", "))
end

Then("slide {int} reads {string}") do |number, text|
  expect(jdk_slide_text(number - 1)).to include(text)
end

Then("slide {int} does not read {string}") do |number, text|
  expect(jdk_slide_text(number - 1)).not_to include(text)
end

Then("the deck page shows the status {string}") do |status|
  expect(page).to have_css("#jarvis_deck_status", text: status)
end

Then("the deck page says {string}") do |text|
  expect(page).to have_content(text)
end

Then("the deck page shows {string} reviewed by Meera") do |_status|
  expect(page).to have_css("#jarvis_deck_reviewed_by", text: /Reviewed by Meera Iyer · /)
end

# Owner, Dec 19, 2026: downloads never wait for the review
Then("the deck's downloads are available") do
  expect(page).to have_css("#jarvis_deck_download_btn:not([disabled])")
  expect(page).to have_css("#jarvis_deck_print_btn:not([disabled])")
end

Then("the deck still has the title {string} on slide {int}") do |title, number|
  expect(jdk_deck.slides[number - 1]["title"]).to eq(title)
end

Then("Meera's deck is gone") do
  expect(JarvisDeck.exists?(@jdk_deck.id)).to be(false)
end

Given("Meera's deck was built {int} days ago") do |days|
  @jdk_deck.update_columns(created_at: days.days.ago)
  @jdk_deck.jarvis_session.update_columns(created_at: days.days.ago)
end

# ── Browser: the download ──

When("Meera downloads the PowerPoint") do
  path = Rails.root.join("tmp/jarvis_deck_#{ENV.fetch('TEST_ENV_NUMBER', '')}_#{SecureRandom.hex(4)}.pptx")
  page.driver.with_playwright_page do |pw|
    download = pw.expect_download { pw.locator("#jarvis_deck_download_btn").click }
    @jdk_file_name = download.suggested_filename
    download.save_as(path.to_s)
  end
  Zip::File.open(path.to_s) { |zip| @jdk_pptx_slides = zip.glob("ppt/slides/slide*.xml").size }
ensure
  FileUtils.rm_f(path) if path
end

When("Meera clicks Mark reviewed and confirms") do
  find("#jarvis_deck_review_btn").click
  expect(page).to have_css("#jarvisDeckReviewModal.show", wait: 5)
  click_button("confirm_review_jarvis_deck")
  expect(page).to have_css("#jarvis_deck_reviewed_by", wait: 10)
end

When("Meera retitles slide {int} to {string} in the browser") do |number, title|
  find("#jarvis_deck_slide_title_#{number - 1}").set(title)
  find("#jarvis_deck_slide_save_#{number - 1}").click
  expect(page).to have_field("jarvis_deck_slide_title_#{number - 1}", with: title, wait: 10)
end

# ── Isolation (X407, X408) ──

When("{word} opens, updates and deletes Meera's deck by direct requests") do |first|
  jarvis_sign_in_as(jarvis_user_named(first))
  @jdk_responses = []
  [[:get, jarvis_deck_path(@jdk_deck), {}], [:patch, jarvis_deck_path(@jdk_deck), { slide_titles: { "0" => "Hijacked" } }],
   [:post, review_jarvis_deck_path(@jdk_deck), {}], [:delete, jarvis_deck_path(@jdk_deck), {}]].each do |verb, path, params|
    page.driver.header("Accept", "text/html")
    page.driver.submit(verb, path, params)
    # rack_test follows the redirect: what is left is the page the person lands on
    @jdk_responses << [page.has_content?("Access Denied"), page.has_css?("#jarvis_deck"), page.has_content?("Hijacked")]
  end
end

Then("every one of those requests is refused and the deck is untouched") do
  @jdk_responses.each do |denied, deck_page, leaked|
    expect(denied).to be(true)
    expect(deck_page).to be(false)
    expect(leaked).to be(false)
  end
  deck = jdk_deck
  expect(deck.status).to eq("draft")
  expect(deck.slides.pluck("title")).not_to include("Hijacked")
end

When("Meera posts a title update that also names slide figures and a reviewed status") do
  jdk_open
  page.driver.header("Accept", "text/html")
  page.driver.submit(:patch, jarvis_deck_path(@jdk_deck),
                     { slide_titles: { "0" => "Only the title" }, status: "reviewed", slides: [{ title: "x", locals: { rows: [["₹1"]] } }],
                       "jarvis_deck" => { status: "reviewed", user_id: 1 } })
end

Then("only the title of slide {int} changed and the figures and status are as built") do |number|
  deck = jdk_deck
  expect(deck.slides[number - 1]["title"]).to eq("Only the title")
  expect(deck.status).to eq("draft")
  expect(deck.user_id).to eq(@user.id)
  expect(deck.slides.first["locals"].to_json).to include("Bhavna Shah")
  expect(deck.slides.first["locals"].to_json).not_to include("₹1\"")
end

Then("the deck ready line on the panel links to the deck") do
  link = Nokogiri::HTML5.fragment(jdk_ready_html(@jdk_deck)).at_css("a#jarvis_deck_ready_link")
  expect(link["href"]).to eq(jarvis_deck_path(@jdk_deck))
  expect(link.text).to eq(@jdk_deck.title)
end

# Own wording: "the Jarvis retention job runs" is already taken by the spike steps (and, since 2026-12-18, the slow-brain ones)
When("the Jarvis retention clean-up runs for decks") do
  JarvisRetentionJob.perform_now
end

# H410 — the file is the deck's title (its date is the day it was built, so no fixed date here) plus the download date
Then("the downloaded file is named after the deck's title and holds {int} slides") do |slides|
  title = @jdk_deck.reload.title.tr("/", "-").delete("·").squeeze(" ") # the export drops the middle dot
  expect(@jdk_file_name).to match(/\A#{Regexp.escape(title)} \d{4}-\d{2}-\d{2}\.pptx\z/)
  expect(@jdk_pptx_slides).to eq(slides)
end

# H409 spoken — the real path: POST /jarvis_sessions/:id/tool_calls with name build_deck, as the panel forwards Gemini's call
When("Jarvis calls build_deck for {string}, {string} and {string}") do |_first, _second, _third|
  jarvis_tool_call(jdk_session, "deck_1", "build_deck", { slides: JarvisDeckSteps::JDK_SPECS })
  expect(@jarvis_status).to eq(200)
  jarvis_response
  @jdk_deck = JarvisDeck.where(jarvis_session_id: jdk_session.id).order(:id).last
end

Then("the tool call's screen links to the deck") do
  expect(@jarvis_json["screen_html"]).to include(jarvis_deck_path(@jdk_deck))
end

# For E432: the panel drew each answer through the real screen tools, as Gemini's calls arrive
Given("Jarvis drew the three answers on the panel") do
  JarvisDeckSteps::JDK_SPECS.each_with_index do |spec, index|
    tool = spec["show"] == "chart" ? "show_chart" : "show_table"
    jarvis_tool_call(jdk_session, "screen_#{index + 1}", tool, spec["args"].merge("call_ref" => spec["call_ref"]))
    expect(@jarvis_status).to eq(200), @jarvis_json.inspect
  end
end

When("Jarvis calls build_deck naming the lookups with no arguments") do
  slides = JarvisDeckSteps::JDK_SPECS.map { |spec| { "call_ref" => spec["call_ref"], "show" => spec["show"], "args" => {} } }
  jarvis_tool_call(jdk_session, "deck_bare_1", "build_deck", { slides: })
  jarvis_response
  @jdk_deck = JarvisDeck.where(jarvis_session_id: jdk_session.id).order(:id).last
end

When("Jarvis calls build_deck naming the screens with no arguments") do
  slides = %w[screen_1 screen_2 screen_3].map { |ref| { "call_ref" => ref, "show" => "table", "args" => {} } }
  jarvis_tool_call(jdk_session, "deck_bare_2", "build_deck", { slides: })
  jarvis_response
  @jdk_deck = JarvisDeck.where(jarvis_session_id: jdk_session.id).order(:id).last
end

# E433 — "an IC deck": Gemini sends no slides, the builder copies every answer drawn in the sitting
When("Jarvis calls build_deck with no slides") do
  jarvis_tool_call(jdk_session, "deck_whole", "build_deck", {})
  jarvis_response
  @jdk_deck = JarvisDeck.where(jarvis_session_id: jdk_session.id).order(:id).last
end

Then("the deck's slides are {string}, the first titled {string}") do |kinds, title|
  slides = @jdk_deck.reload.slides
  expect(slides.map { |slide| slide["show"] || slide["kind"] }.join(", ")).to eq(kinds)
  expect(slides.first["title"]).to eq(title)
end
