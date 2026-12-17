# Saves a PNG of the page, or of one element, under tmp/screens/ so a built screen can be set beside its
# approved mock (docs/modules/ai/support_assistant_fixes_mocks.html). Only meaningful in a browser
# scenario (not @rack_test). Used by features/funds/evergreen/gate_working_screens.feature.
When('I save a screenshot as {string}') do |name|
  raise "A screenshot needs a browser scenario (not @rack_test)" if Capybara.current_driver == :rack_test

  dir = Rails.root.join("tmp/screens")
  FileUtils.mkdir_p(dir)
  page.save_screenshot(dir.join("#{name}.png").to_s, full: true) # rubocop:disable Lint/Debugger -- a PNG for the mock comparison, not a debugger stop
end

# B3 review 9: the picture is of the changed element itself, scrolled into view — a full-page shot of a long
# page can leave the KYC-hold row or the "At the gate" cell off the visible area.
# selector: a CSS selector in which %d stands for the id of the latest order of the investor
# (e.g. "#unready_order_%d" on the dealing-day page, "#order_%d" on the order book).
When('I save a screenshot of {string} for the order of {string} as {string}') do |selector, name, shot|
  raise "A screenshot needs a browser scenario (not @rack_test)" if Capybara.current_driver == :rack_test

  order = DealingOrder.joins(:investor).where(fund_id: @fund.id, investors: { investor_name: name }).order(:id).last
  el = find(format(selector, order.id))
  el.native.scroll_into_view_if_needed
  dir = Rails.root.join("tmp/screens")
  FileUtils.mkdir_p(dir)
  el.native.screenshot(path: dir.join("#{shot}.png").to_s)
end

# The "At the gate" badge of the order's fill: its tooltip is the working stored at Confirm
Then('the gate working of the latest fill of {string} should say {string}') do |name, text|
  order = DealingOrder.joins(:investor).where(fund_id: @fund.id, investors: { investor_name: name }).order(:id).last
  badge = find("#fill_gate_#{order.dealing_fills.order(:id).last.id} .badge")
  tip = badge[:title].presence || badge["data-bs-original-title"]
  expect(tip).to include(text)
end

# Pricing rows of ONE investor with several orders, in queue order (the plain "should fill" table finds
# only the investor's first row)
Then('the pricing of {string} should fill the orders of {string} in queue order:') do |date, name, table|
  pricing = DealingPricer.preview(evergreen_dealing_date(date))
  rows = pricing.redemptions.select { |x| x.order.investor.investor_name == name }.sort_by { |x| [x.order.received_at, x.order.id] }
  expect(rows.size).to eq(table.hashes.size)
  table.hashes.zip(rows).each do |exp, r|
    expect((r.value_cents / 100).round(2)).to eq(exp["filled"].delete(",").to_d)
    expect(((r.requested_value_cents - r.value_cents) / 100).round(2)).to eq(exp["carried"].delete(",").to_d)
  end
end

# The pricing preview and the confirm both reach the gate; neither may raise
Then('the pricing of {string} should be produced without error') do |date|
  expect { DealingPricer.preview(evergreen_dealing_date(date)) }.not_to raise_error
end
