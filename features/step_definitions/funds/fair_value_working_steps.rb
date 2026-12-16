# Steps for the fair value working (PF-G1, PF-G2, PF-G3) of
# docs/modules/ai/support_assistant_engine_fixes.md, section 5:
#   features/funds/portfolio/portfolio_investments_and_valuations.feature  (stored working, price used, nightly job)
#   features/funds/portfolio/aggregate_portfolio_investments.feature       (holding page, Recompute fair value)
# Setup reuses market_data_steps.rb ("these funds exist with rate sources:", "these exchange rates exist:",
# "... holds N ... bought at ...", "... has a valuation of ... per share on ..."), whose md_* helpers are used here.

def fv_buy(instrument_name, fund_name)
  md_fund(fund_name).portfolio_investments.joins(:investment_instrument)
                    .where(investment_instruments: { name: instrument_name }).buys.order(:id).first.reload
end

def fv_buys(instrument_name, fund_name)
  md_fund(fund_name).portfolio_investments.joins(:investment_instrument)
                    .where(investment_instruments: { name: instrument_name }).buys.order(:id).map(&:reload)
end

def fv_holding(instrument_name, fund_name)
  md_api(fund_name, instrument_name)
end

# "today" stands for the day the scenario runs, so a scenario never goes stale as the calendar moves
def fv_date(text)
  text == "today" ? Time.zone.today : md_date(text)
end

# PF-G1: the stored date, price date and rate reproduce fmv_cents
Then('the stored fair value of {string} in {string} should be {string} as of {string} using a rate of {string} dated {string}') do |instrument, fund, amount, as_of, rate, rate_date|
  pi = fv_buy(instrument, fund)
  expect(pi.fmv_cents.to_d.round(2)).to eq(md_money_cents(amount).round(2))
  expect(pi.fmv_as_of).to eq(fv_date(as_of))
  expect(pi.fmv_exchange_rate.to_d).to eq(BigDecimal(rate))
  # The rate id points at the very row the rate came from
  row = ExchangeRate.find(pi.fmv_exchange_rate_id)
  expect([row.rate.to_d, row.as_of]).to eq([BigDecimal(rate), md_date(rate_date)])
  # The three stored fields reproduce the number
  expect((pi.net_quantity * pi.valuation.per_share_value_cents * pi.fmv_exchange_rate).round(2)).to eq(pi.fmv_cents.to_d.round(2))
end

# Nothing recomputed it yet: the number is still the old one
Then('the stored fair value of {string} in {string} should still be {string}') do |instrument, fund, amount|
  expect(fv_buy(instrument, fund).fmv_cents.to_d.round(2)).to eq(md_money_cents(amount).round(2))
end

Then('the stored fair value of {string} in {string} should use no rate row and a rate of 1') do |instrument, fund|
  pi = fv_buy(instrument, fund)
  expect(pi.fmv_exchange_rate_id).to be_nil
  expect(pi.fmv_exchange_rate.to_d).to eq(1)
  expect(pi.fmv_as_of).to eq(Time.zone.today)
end

Then('the stored fair value date and rate of {string} in {string} should be empty') do |instrument, fund|
  pi = fv_buy(instrument, fund)
  expect([pi.fmv_as_of, pi.fmv_exchange_rate_id, pi.fmv_exchange_rate]).to eq([nil, nil, nil])
end

# PF-G1: recomputing writes no audit row for the three new columns
Then('recomputing the buys of {string} in {string} should write no audit') do |instrument, fund|
  pi = fv_buy(instrument, fund)
  before = Audit.where(auditable_type: "PortfolioInvestment", auditable_id: pi.id).count
  PortfolioInvestmentUpdate.call(portfolio_investment: pi)
  expect(Audit.where(auditable_type: "PortfolioInvestment", auditable_id: pi.id).count).to eq(before)
end

# PF-G2: valuation_id is the price the fair value used
Then('the buy of {string} in {string} on {string} should be priced by the {word} price dated {string}') do |instrument, fund, buy_date, source, price_date|
  pi = fv_buys(instrument, fund).find { |b| b.investment_date == md_date(buy_date) }
  expect(pi).not_to be_nil
  expect(pi.valuation).not_to be_nil
  expect([pi.valuation.source, pi.valuation.valuation_date]).to eq([source, md_date(price_date)])
  expect(pi.fmv_cents.to_d).to eq(pi.net_quantity * pi.valuation.per_share_value_cents * pi.fmv_exchange_rate.to_d)
end

# PF-G3: a price whose date has not come yet, and the day it comes without any save
Given('{string} has a valuation of {string} per share dated tomorrow') do |instrument_name, price|
  instrument = InvestmentInstrument.find_by!(entity_id: @user.entity_id, name: instrument_name)
  @fv_future_valuation = FactoryBot.create(:valuation, entity: @user.entity, owner: instrument.portfolio_company, investment_instrument: instrument,
                                                       valuation_date: Time.zone.today + 1, per_share_value_cents: md_money_cents(price))
end

# The clock reaching the date has no save and so no callback: only the column moves
When('the valuation dated tomorrow reaches its date') do
  @fv_future_valuation.update_columns(valuation_date: Time.zone.today)
  PriceResolver.clear_cache
end

# A rate edited in place (ExchangeRate has only an after-create hook), so nothing recomputes
When('the {string} rate dated {string} is edited in place to {string}') do |pair, as_of, rate|
  from, to = pair.split("→")
  row = ExchangeRate.find_by!(entity_id: @user.entity_id, from:, to:, as_of: md_date(as_of), source: "manual")
  row.update_columns(rate: BigDecimal(rate), created_at: 2.days.ago, updated_at: Time.current)
end

When('the fair value due job runs') do
  @fv_updates = []
  allow(PortfolioInvestmentUpdate).to receive(:call).and_wrap_original do |original, **args|
    @fv_updates << args[:portfolio_investment].id
    original.call(**args)
  end
  FairValueDueJob.perform_now
end

Then('the fair value due job should have recomputed only the buys of {string} in {string}') do |instrument, fund|
  expect(@fv_updates.uniq.sort).to eq(fv_buys(instrument, fund).map(&:id).sort)
end

Then('the fair value due job should have recomputed no buy') do
  expect(@fv_updates).to be_empty
end

Then('the fair value due job should run on the low queue') do
  expect(FairValueDueJob.new.queue_name).to eq("low")
end

# PF-G3: cron registered once, before TrackingCurrencyJob, with the same region pattern
Then('the sidekiq schedule registers the fair value due job before the tracking currency job') do
  source = Rails.root.join("config/initializers/sidekiq.rb").read
  expect(source).to include("name: 'FairValueDueJob'")
  expect(source.index("name: 'FairValueDueJob'")).to be < source.index("name: 'TrackingCurrencyJob'")
  expect(source.scan("name: 'FairValueDueJob'").size).to eq(1)
end

# PF-G3: sold-out buys and old rows are not touched
Given('every buy of {string} in {string} is sold out') do |instrument, fund|
  fv_buys(instrument, fund).each { |pi| pi.update_columns(net_quantity: 0) }
end

# --- The holding page (mock 5) -------------------------------------------------------------------

When('I open the holding page of {string} in {string}') do |instrument, fund|
  visit(aggregate_portfolio_investment_path(fv_holding(instrument, fund)))
  expect(page).to have_content("Aggregate Investment:", wait: 30)
end

Then('the fair value working should read {string}') do |text|
  within("#fair_value_working") { expect(page).to have_content(text) }
end

Then('the fair value working should not mention {string}') do |text|
  expect(page).to have_css("#fair_value_working", wait: 10)
  within("#fair_value_working") { expect(page).to have_no_content(text) }
end

Then('there is no fair value working') do
  expect(page).to have_content("Aggregate Investment:", wait: 30)
  expect(page).to have_no_css("#fair_value_working")
end

# Rows computed before PF-G1: a price but no stored date or rate
When('the stored fair value date and rate of {string} in {string} are cleared') do |instrument, fund|
  fv_buys(instrument, fund).each { |pi| pi.update_columns(fmv_as_of: nil, fmv_exchange_rate_id: nil, fmv_exchange_rate: nil) }
end

When('I press Recompute fair value') do
  click_button("Recompute fair value")
  expect(page).to have_css("#confirmModal.show", wait: 10)
end

# The popup is the global confirm modal filled with action-summary cards (admin/application/_destroy_modal.html.erb)
Then('the confirm popup should show the fair value cards for {string}') do |text|
  within("#confirmModal") do
    expect(page).to have_content("Recompute fair value?")
    expect(page).to have_css(".action-summary__item", minimum: 3)
    expect(page).to have_content("still held")
    expect(page).to have_content("As of today")
    expect(page).to have_content("Runs in the background")
    expect(page).to have_content("fund ratios are not recomputed")
    expect(page).to have_content(text)
  end
end

# 'I confirm the popup' is the shared step in investor_fund_ratio_cleanup_steps.rb (B4 review item 11)

Then('I should see the fair value is being recomputed') do
  expect(page).to have_content("Fair value is being recomputed", wait: 30)
end

Then('there is no Recompute fair value button') do
  expect(page).to have_content("Aggregate Investment:", wait: 30)
  expect(page).to have_no_button("Recompute fair value")
end

# Security: a firm member with read access only (the policy needs update rights on the fund, like Add Valuation)
Given('an employee {string} can only read the fund {string}') do |name, fund_name|
  fund = md_fund(fund_name)
  user = FactoryBot.create(:user, entity: @user.entity, first_name: name)
  user.add_role(:employee)
  AccessRight.create!(entity: @user.entity, owner: fund, user_id: user.id, notify: false, permissions: [:read])
  (@fv_users ||= {})[name] = user
end

When('{string} opens the holding page of {string} in {string}') do |name, instrument, fund|
  log_in(@fv_users.fetch(name))
  visit(aggregate_portfolio_investment_path(fv_holding(instrument, fund)))
end

# A request made outside the page, in that user's own session; the buys' stored working must stay empty
When('{string} sends Recompute fair value for {string} in {string} directly') do |name, instrument, fund|
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.host! URI(Capybara.app_host.to_s).host if Capybara.app_host
  session.post("/users/sign_in", params: { user: { email: @fv_users.fetch(name).email, password: "password" } })
  session.patch(recompute_fair_value_aggregate_portfolio_investment_path(fv_holding(instrument, fund)))
  @fv_direct = session
end

Then('the direct request should not have started a recompute') do
  expect(@fv_direct.flash[:notice].to_s).not_to include("Fair value is being recomputed")
end

# A PNG of the built screen to set beside its approved mock (docs/modules/ai/support_assistant_fixes_mocks.html)
Then('I save a screenshot to {string}') do |path|
  raise "A screenshot needs a browser scenario (not @rack_test)" if Capybara.current_driver == :rack_test

  target = Rails.root.join(path)
  FileUtils.mkdir_p(target.dirname)
  # B4 review item 11: the viewport, not the whole page, with the working line scrolled to the top so the shot holds
  # both the line and the open popup (a full-page capture of a fixed modal lands off the line)
  page.execute_script("document.getElementById('fair_value_working')?.scrollIntoView({ block: 'start' })")
  page.save_screenshot(target.to_s) # rubocop:disable Lint/Debugger -- a PNG for the mock comparison
end

# B4 review item 12 (a): a buy that cannot be saved. The category limit is 10 characters, so the recompute's save fails
Given('the buy of {string} in {string} cannot be saved') do |instrument, fund|
  fv_buy(instrument, fund).update_columns(category: "x" * 20)
end

# The notification the job sends is captured as it is built (the Capybara server runs in this process)
Given('the fair value alerts are being recorded') do
  @fv_alerts = []
  allow(UserAlert).to receive(:new).and_wrap_original do |original, *args, **kwargs|
    @fv_alerts << kwargs[:message].to_s
    original.call(*args, **kwargs)
  end
end

Then('the fair value alert should say {string}') do |text|
  expect(@fv_alerts.join("\n")).to include(text)
  expect(@fv_alerts.join("\n")).not_to include("Fair value recomputed for")
end

# B4 review item 12 (b): the derived rows the resolver stored while the buys were made are gone, so a page that
# resolved the rate itself would have to write one
Given('the derived rates stored for {string} in {string} are removed') do |instrument, fund|
  ExchangeRate.where(source: "derived").delete_all
  fv_buys(instrument, fund).each { |pi| pi.update_columns(fmv_exchange_rate_id: nil, fmv_exchange_rate: nil) }
  @fv_derived_rows = ExchangeRate.where(source: "derived").count
end

Then('opening the holding page should not have stored a derived rate') do
  expect(ExchangeRate.where(source: "derived").count).to eq(@fv_derived_rows)
end

# B4 review round 2: the popup resolves today's rate without storing it, and names the rates a derived one is built from
Then('the confirm popup should show the derived rate worked out from the manual rate') do
  within("#confirmModal") do
    expect(page).to have_content("Rate: 1 USD = ₹83.333333 (Derived, worked out from 1 INR = $0.012 (Manual, 30/11/2026))")
  end
end
