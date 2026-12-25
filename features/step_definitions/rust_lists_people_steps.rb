# Steps of features/rust_lists/investors_and_advisors.feature: every address the Rust app has a list for, asked for through it and straight from Rails

module RustListsPeople
  # The lists in the menus, then the tabs of a fund and of a stakeholder. With RUST=true rlp_check_addresses compares them with irm-rs' own routes
  ADDRESSES = %w[
    /funds /investors /events /notes /investor_accesses /reports /quick_links /fund_ratio_run_templates /fund_formulas /fund_ratios /fund_ratio_runs
    /exchange_rates /reminders /favorites /investor_notices /investment_instruments /aggregate_portfolio_investments /investments /deals /deal_investors
    /deal_activities /tasks /task_templates /compliance/register /compliance/packs /compliance/duties /compliance/facts /valuations
    /portfolio_investments /investor_kycs /capital_calls /capital_distributions /kpi_reports /kpis /investor_kpi_mappings /capital_remittances
    /capital_remittance_payments /investment_opportunities /account_entries /commitment_adjustments /fund_reports /portfolio_cashflows
    /expression_of_interests /allocations /secondary_sales /offers /interests /approval_responses /capital_commitments /capital_distribution_payments
    /approvals /users /documents /notifications /custom_notifications /incoming_emails /aml_reports /document_page_reads /fund_units
    /fund_unit_settings /access_rights
    /funds?filter=true /investor_kycs?filter=true /capital_commitments?filter=true
    /investor_kycs?support_agent_report=true /investor_kycs?unverified=true
    /funds/{fund}/derivative_contracts /documents/folder?owner_type=Fund&owner_id={fund}&show_root_docs=true
    /aggregate_portfolio_investments?fund_id={fund} /portfolio_investments?fund_id={fund} /capital_commitments?fund_id={fund}
    /capital_calls?fund_id={fund} /capital_remittances?fund_id={fund} /account_entries?fund_id={fund} /fund_units?fund_id={fund}
    /access_rights?owner_type=Fund&owner_id={fund} /tasks?owner_type=Fund&owner_id={fund}
    /investor_kycs?investor_id={investor}&kyc_cards=true /capital_commitments?investor_id={investor} /fund_units?investor_id={investor}&cols=all
    /access_rights?owner_type=Investor&owner_id={investor}&investor_id={investor}
    /deal_investors?investor_id={investor}&turbo_frame=stakeholder_deals_frame
  ].freeze

  # A list irm-rs has gained since: add it above, so it is tested here too
  def rlp_check_addresses
    routes = File.read(File.join(RustBackend::ROOT, "config/routes.rs")).scan(%r{\.mount\("(/[a-z_/]+)", routes!}).flatten
    expect(routes - ADDRESSES).to eq([]), "irm-rs has lists this test does not ask for: #{(routes - ADDRESSES).join(', ')}"
  end

  # The browser's own client: it sends the signed-in cookie, which "localhost" has whatever the port
  def rlp_fetch(base, path)
    page.driver.with_playwright_page do |tab|
      answer = tab.context.request.get("#{base}#{path}", headers: { "Accept" => "text/html" })
      { status: answer.status, by: answer.headers["x-answered-by"], text: rlp_text(answer.text), rows: answer.text.scan(/<tr\b/).size,
        rust: answer.text.include?("rendered-by-rust") }
    ensure
      answer&.dispose
    end
  end

  # What a reader sees; each app's own address reads the same
  def rlp_text(html)
    body = Nokogiri::HTML(html)
    body.css("script, style, noscript").remove
    body.text.squish.gsub(/localhost:\d+/, "localhost")
  end
end
World(RustListsPeople)

When("Harbor Pension's contact signs in") do
  investor = Investor.find_by!(entity: fas_fund.entity, investor_name: "Harbor Pension")
  user = FactoryBot.create(:user, entity: investor.investor_entity, curr_role: "investor")
  InvestorAccess.create!(entity: fas_fund.entity, investor:, user:, email: user.email, first_name: user.first_name, last_name: user.last_name,
                         approved: true, granter: fas_user("Priya"))
  log_in(user)
end

When("{string} signs in to look at the lists") do |name|
  log_in(fas_user(name))
end

Then("every list should come from Rails, the same as without the Rust app") do
  rlp_check_addresses if RustBackend.enabled?
  investor = Investor.find_by!(entity: fas_fund.entity, investor_name: "Harbor Pension")
  rails = "http://localhost:#{Capybara.server_port}"
  # Every address, then one message with all that is wrong
  wrong = RustListsPeople::ADDRESSES.filter_map do |address|
    path = address.gsub("{fund}", fas_fund.id.to_s).gsub("{investor}", investor.id.to_s)
    front = rlp_fetch(Capybara.app_host || rails, path)
    direct = rlp_fetch(rails, path)
    next "#{path}: drawn by Rust" if front[:rust] || front[:by].to_s.include?("rust")
    next "#{path}: #{front[:status]} instead of #{direct[:status]}" if front[:status] != direct[:status]

    "#{path}: another text or number of rows (#{front[:rows]} instead of #{direct[:rows]})" if front.slice(:text, :rows) != direct.slice(:text, :rows)
  end
  # Rails itself fails for some of these people on lists no link shows them (an investor on /commitment_adjustments): the same answer both ways, compared
  # above. Capybara keeps such an error and would raise it at the next page
  page.server.reset_error!
  expect(wrong).to be_empty, wrong.join("\n")
end
