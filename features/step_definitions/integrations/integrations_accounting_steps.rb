# frozen_string_literal: true

# Accounting connectors: QuickBooks Online, Zoho Books, Tally (openspec/changes/accounting-connectors/business-rules.md).
# The system is always named in quotes ("QuickBooks", "Zoho Books", "Tally"), so these never clash with the Xero steps.
# Reused: integrations_xero_steps.rb (portfolio_company, make_portfolio_company, founder, connect_link_token, kpis_for,
# month_of, "today is Nov 20, 2026", "{string} has KPIs {string}", KPI checks), integrations_pass_steps.rb (passes).

module IntegrationsAccountingSteps
  # label → connector key, the simulator's amount record and the field naming its account
  BOOKS = {
    "QuickBooks" => { key: "quickbooks", amount_field: "AcctNum", sales: "4000" },
    "Zoho Books" => { key: "zoho_books", amount_field: "account_code", sales: "4000" },
    "Tally" => { key: "tally", amount_field: "Ledger", sales: "Sales" }
  }.freeze

  def books(label) = BOOKS.fetch(label) { raise "unknown accounting system #{label}" }
  def books_provider(label) = IntegrationProviders.fetch(books(label)[:key])
  def books_conn = (@books_connection || raise("no accounting connection")).reload

  def books_connection_for(company_name, label)
    IntegrationConnection.where(provider: books(label)[:key], owner: portfolio_company(company_name)).not_disconnected.first
  end

  def connect_simulated_books(label, company)
    connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @user)
                                      .connect(books(label)[:key], company.entity_id, owner_id: company.id).connection
    @books_label = label
    @books_connection = @connection = connection
  end

  def books_records(type) = books_conn.integration_simulated_records.live.of_type(type)

  def books_account_row(code)
    rows = IntegrationAccountMapping.where(integration_connection_id: books_conn.id)
    rows.find_by(code:) || rows.find_by!(name: code)
  end

  def books_imports(label) = ImportUpload.where(import_type: "Kpi").where("name LIKE ?", "#{books_provider(label).label} · %").order(:id)

  def books_token_calls = books_conn.integration_simulated_api_calls.where("url LIKE ? OR url LIKE ?", "%oauth2/v1/tokens%", "%oauth/v2/token%")

  # The pass, and the KPI import it hands to ImportUploadJob (not run automatically in test), as Sidekiq would
  def run_books_fetch
    books_conn.update_columns(sync_started_at: nil)
    IntegrationPassJob.perform_now(books_conn.id, "manual", @user&.id)
    run = IntegrationSyncRun.where(integration_connection_id: books_conn.id, kind: "pass").order(:id).last
    ImportUploadJob.perform_now(run.subject_id) if run&.subject_type == "ImportUpload"
  end

  # Every simulated monthly amount set to the account's base (the shared amounts of business-rules.md)
  def share_amounts!(label)
    spec = books(label)
    base = books_provider(label).class::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }
    books_records(simulated_amount_type(label)).each do |record|
      amount = base.fetch(record.fields[spec[:amount_field]])
      record.update!(fields: record.fields.merge("Amount" => amount.to_s))
    end
  end

  def simulated_amount_type(_label) = "MonthlyAmount"
end
World(IntegrationsAccountingSteps)

# ── Connections ───────────────────────────────────────────────────────────────────────────────────

Given("{string} has a simulated {string} connection") do |company, label|
  connect_simulated_books(label, portfolio_company(company))
end

Given("{string} has a simulated {string} connection with the shared amounts") do |company, label|
  connect_simulated_books(label, portfolio_company(company))
  share_amounts!(label)
end

When("I send a simulated {string} connect link for {string} to {string}") do |label, company, email|
  key = books(label)[:key]
  ActionMailer::Base.deliveries.clear
  visit investor_path(portfolio_company(company))
  within("#connect_#{key}_link_form") do
    fill_in "connect_#{key}_email", with: email
    check "connect_#{key}_simulated" if page.has_field?("connect_#{key}_simulated", visible: :all)
    click_button "connect_#{key}_send"
  end
  # Regions with the app's credentials (as in test) send a real link; a simulated one is what these scenarios use
  IntegrationConnectLink.where(investor: portfolio_company(company)).order(:id).last&.update_columns(simulated: true)
end

Given("a simulated {string} connect link was sent for {string} to {string}") do |label, company, email|
  link, token = IntegrationConnectLink.issue!(entity: integration_entity, investor: portfolio_company(company), provider: books(label)[:key],
                                              email:, user: @user)
  link.update_columns(simulated: true)
  @connect_link = link
  @connect_link_token = token
end

When(/^the founder (?:opens|opened) the link and allow(?:s|ed) "([^"]*)" with "([^"]*)"$/) do |_label, choice|
  founder do
    visit connect_link_path(connect_link_token)
    click_button "connect_link_start"
    select choice, from: "simulated_consent_channel"
    click_button "simulated_consent_allow"
  end
  @connect_link ||= IntegrationConnectLink.order(:id).last
end

When("the founder opens the link and cancels at {string}") do |_label|
  founder do
    visit connect_link_path(connect_link_token)
    click_button "connect_link_start"
    click_button "simulated_consent_cancel"
  end
end

Then("{string} has a {string} connection to {string}, connected via the link") do |company, label, name|
  connection = books_connection_for(company, label)
  expect(connection.external_account_name).to eq(name)
  expect(connection.settings_hash["connected_via_link"]).to eq(@connect_link.id)
end

Then("{string} has a {string} connection to {string}, connected by Meera") do |company, label, name|
  connection = books_connection_for(company, label)
  expect([connection.external_account_name, connection.connected_by]).to eq([name, @user])
  @books_connection = @connection = connection
end

Then("{string} has no {string} connection") do |company, label|
  expect(books_connection_for(company, label)).to be_nil
end

# QuickBooks QB2 — Intuit's real hosts stubbed
When("I connect QuickBooks for {string} myself and Intuit grants realm {string} named {string}") do |company, realm, name|
  stub_request(:post, QuickbooksProvider::TOKEN_URL).to_return(
    status: 200, headers: { "Content-Type" => "application/json" },
    body: { token_type: "bearer", expires_in: 3600, refresh_token: "qb-refresh", x_refresh_token_expires_in: 8_726_400, access_token: "qb-access" }.to_json
  )
  @companyinfo = stub_request(:get, %r{\Ahttps://quickbooks\.api\.intuit\.com/v3/company/#{realm}/companyinfo/#{realm}})
                 .with(headers: { "Authorization" => "Bearer qb-access" })
                 .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                            body: { CompanyInfo: { CompanyName: name, Id: "1" }, time: Time.current.iso8601 }.to_json)
  rack_browser.post integration_connect_path("quickbooks", owner_id: portfolio_company(company).id)
  location = rack_browser.last_response.headers["Location"].to_s
  expect(location).to start_with("https://appcenter.intuit.com/connect/oauth2")
  @sign_in_state = Rack::Utils.parse_query(URI(location).query.to_s)["state"]
  visit "/integrations/oauth/quickbooks/callback?#{URI.encode_www_form(code: 'qb-code', state: @sign_in_state, realmId: realm)}"
end

Then("the {string} connection reads from {string}") do |label, host|
  expect(@books_connection.settings_hash["api_host"]).to eq(host) if books(label)[:key] == "quickbooks"
  expect(@books_connection.settings_hash["api_domain"]).to eq(host) if books(label)[:key] == "zoho_books"
end

# ── Fetch and mapping ─────────────────────────────────────────────────────────────────────────────

When(/^a "([^"]*)" fetch (?:runs|ran)$/) do |_label|
  run_books_fetch
end

Given("the {string} accounts are mapped by suggestion") do |_label|
  suggestions = IntegrationAccountMapping.suggest(books_conn)
  IntegrationAccountMapping.confirm!(books_conn, suggestions.to_h { |s| [s.mapping_id, s.kpi_mapping_id] })
end

When("I open the Mapping tab of the {string} connection") do |_label|
  visit integration_connection_account_mappings_path(books_conn)
end

Then("{int} {string} accounts are suggested") do |count, _label|
  expect(page).to have_css("#integration_mapping_suggestions input[type=checkbox][checked]", count:)
  expect(IntegrationAccountMapping.where(integration_connection_id: books_conn.id, status: "mapped")).to be_none
end

Then("the {string} accounts are mapped:") do |_label, table|
  table.raw.each do |code, kpi|
    row = books_account_row(code)
    expect([row.status, row.target&.standard_kpi_name]).to eq(["mapped", kpi]), "#{code}: #{row.status}"
  end
end

Then("the newest {string} KPI import is {string} with {int} row(s)") do |label, name, rows|
  upload = books_imports(label).last
  expect([upload&.name, upload&.status, upload&.processed_row_count, upload&.user]).to eq([name, "Completed", rows, @user])
end

Then(/^there (?:is|are) (\d+) "([^"]*)" KPI imports?$/) do |count, label|
  expect(books_imports(label).count).to eq(count.to_i)
end

Given("the {string} accountant changes {string} Sales to {int}") do |label, month, amount|
  spec = books(label)
  record = books_records("MonthlyAmount").find { |r| r.fields[spec[:amount_field]] == spec[:sales] && r.fields["Month"] == month_of(month).strftime("%Y-%m") }
  record.update!(fields: record.fields.merge("Amount" => amount.to_s))
end

# ── Sessions and faults ───────────────────────────────────────────────────────────────────────────

Given("the {string} session has expired") do |_label|
  @token_calls_before = books_token_calls.count
  @refresh_before = books_conn.credentials_hash["refresh_token"]
  books_conn.update!(settings: books_conn.settings_hash.merge("simulated_expired_token" => books_conn.credentials_hash["access_token"]))
end

Given("the {string} renewal token has been revoked") do |_label|
  books_conn.update!(settings: books_conn.settings_hash.merge("simulated_refresh_revoked" => true))
end

Then("the {string} token endpoint was called {int} time(s) since then") do |_label, count|
  expect(books_token_calls.count - @token_calls_before).to eq(count)
end

Then("the {string} renewal token was rotated") do |_label|
  expect(books_conn.credentials_hash["refresh_token"]).to be_present
  expect(books_conn.credentials_hash["refresh_token"]).not_to eq(@refresh_before)
end

Then("the {string} renewal token was kept") do |_label|
  expect(books_conn.credentials_hash["refresh_token"]).to eq(@refresh_before)
end

Given("the simulated {string} answers {string} on every call") do |_label, kind|
  IntegrationSimulatorFault.set!(books_conn, kind:, scope: "every")
end

Given("the simulated {string} answers {string} on the next call") do |_label, kind|
  IntegrationSimulatorFault.set!(books_conn, kind:, scope: "next")
end

Then("no request left CapHive for {string}") do |_label|
  expect(a_request(:any, //)).not_to have_been_made
end

# ── QuickBooks report parsing (QB6) ───────────────────────────────────────────────────────────────

When("a QuickBooks profit and loss with a parent account, a sub-account and section totals is parsed") do
  month = { "ColTitle" => "Oct 2026", "ColType" => "Money", "MetaData" => [{ "Name" => "StartDate", "Value" => "2026-10-01" }] }
  report = {
    "Columns" => { "Column" => [{ "ColTitle" => "", "ColType" => "Account" }, month, { "ColTitle" => "Total", "ColType" => "Money" }] },
    "Rows" => { "Row" => [{
      "type" => "Section", "Header" => { "ColData" => [{ "value" => "Income" }, { "value" => "" }, { "value" => "" }] },
      "Rows" => { "Row" => [{
        "type" => "Section", "Header" => { "ColData" => [{ "value" => "Services", "id" => "10" }, { "value" => "" }, { "value" => "" }] },
        "Rows" => { "Row" => [
          { "type" => "Data", "ColData" => [{ "value" => "Services", "id" => "10" }, { "value" => "700.00" }, { "value" => "700.00" }] },
          { "type" => "Data", "ColData" => [{ "value" => "Consulting", "id" => "11" }, { "value" => "300.00" }, { "value" => "300.00" }] }
        ] },
        "Summary" => { "ColData" => [{ "value" => "Total Services" }, { "value" => "1,000.00" }, { "value" => "1,000.00" }] }
      }] },
      "Summary" => { "ColData" => [{ "value" => "Total Income" }, { "value" => "1,000.00" }, { "value" => "1,000.00" }] }
    }] }
  }
  @parsed = QuickbooksReportParser.totals(report)
end

Then("account {string} has {int} and account {string} has {int} for {string} and nothing else is counted") do |a, amount_a, b, amount_b, month|
  m = month_of(month)
  expect(@parsed).to eq(a => { m => BigDecimal(amount_a) }, b => { m => BigDecimal(amount_b) })
end

# ── Zoho Books (ZB2, ZB9) ─────────────────────────────────────────────────────────────────────────

module IntegrationsZohoSteps
  # Zoho's real hosts in one data centre, stubbed: the token (Zoho names the API domain) and the organisations
  def stub_zoho(server, api_domain:, organisations:)
    @zoho_token = stub_request(:post, "#{server}/oauth/v2/token").to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { access_token: "1000.zoho-access", refresh_token: "1000.zoho-refresh", api_domain:, token_type: "Bearer", expires_in: 3600 }.to_json
    )
    stub_request(:get, "#{api_domain}/books/v3/organizations").with(headers: { "Authorization" => "Zoho-oauthtoken 1000.zoho-access" })
                                                              .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                                                                         body: { code: 0, message: "success", organizations: organisations }.to_json)
  end

  def zoho_callback(company, server)
    rack_browser.post integration_connect_path("zoho_books", owner_id: portfolio_company(company).id)
    location = rack_browser.last_response.headers["Location"].to_s
    expect(location).to start_with("https://accounts.zoho.in/oauth/v2/auth")
    state = Rack::Utils.parse_query(URI(location).query.to_s)["state"]
    visit "/integrations/oauth/zoho_books/callback?#{URI.encode_www_form(code: 'zoho-code', state:, location: 'us', 'accounts-server' => server)}"
  end
end
World(IntegrationsZohoSteps)

When("I connect Zoho Books for {string} myself through {string} and Zoho grants the organisation {string}") do |company, server, name|
  stub_zoho(server, api_domain: server.sub("accounts.zoho", "www.zohoapis"),
                    organisations: [{ organization_id: "771234567", name:, currency_code: "USD" }])
  zoho_callback(company, server)
end

When("I connect Zoho Books for {string} myself and the callback names the sign-in server {string}") do |company, server|
  @zoho_token = stub_request(:post, %r{/oauth/v2/token})
  zoho_callback(company, server)
end

When("I connect Zoho Books for {string} myself and Zoho's token answer names the API domain {string}") do |company, api_domain|
  stub_zoho("https://accounts.zoho.in", api_domain:, organisations: [])
  @zoho_orgs = a_request(:get, /organizations/)
  zoho_callback(company, "https://accounts.zoho.in")
end

Then("no request went to {string}") do |host|
  expect(a_request(:any, /#{Regexp.escape(host)}/)).not_to have_been_made
end

Then("Zoho's token endpoint was not called") do
  expect(a_request(:post, %r{/oauth/v2/token})).not_to have_been_made
end

When("a Zoho Books profit and loss with groups {string} holding accounts of {int} and {int} is parsed") do |path, a, b|
  top, group = path.split("›").map(&:strip)
  body = { "code" => 0, "profit_and_loss" => [{ "name" => top, "total" => a + b, "account_transactions" => [
    { "name" => group, "total" => "#{(a + b).to_s.reverse.scan(/\d{1,3}/).join(',').reverse}.00",
      "account_transactions" => [{ "account_id" => "460000000000361", "name" => "Sales", "total" => a },
                                 { "account_id" => "460000000000362", "name" => "Services", "total" => "#{b}.00" }] }
  ] }] }
  @parsed = ZohoBooksReportParser.totals(body, "profit_and_loss")
end

Then("the parser finds {int} accounts totalling {int}") do |count, total|
  expect([@parsed.size, @parsed.values.sum.to_i]).to eq([count, total])
end

# ── Tally (business-rules § 4) ────────────────────────────────────────────────────────────────────

module IntegrationsTallySteps
  def tally = TallyProvider.new

  # The simulated Tally company's export as Tally writes it, from a simulated connection (a throwaway one when the
  # scenario's connection isn't simulated; disconnected again so the company name stays free)
  def tally_sample_files(connection = nil)
    return tally.sample_export(connection) if connection&.simulated?

    source = make_portfolio_company(integration_entity, "Sample Source #{SecureRandom.hex(3)}")
    temp = IntegrationSimulation.new(execute: true, out: StringIO.new).connect("tally", integration_entity.id, owner_id: source.id).connection
    files = tally.sample_export(temp)
    temp.disconnect!(nil)
    files
  end

  def tally_tmp_files(files)
    dir = Rails.root.join("tmp", "tally_upload_#{SecureRandom.hex(4)}")
    FileUtils.mkdir_p(dir)
    files.map do |name, bytes|
      path = dir.join(name)
      File.binwrite(path, bytes)
      path.to_s
    end
  end

  # The pass ran inline with the upload; its KPI import runs in its own job (not automatically in test), as Sidekiq would
  def run_tally_imports(connection)
    connection.integration_sync_runs.where(kind: "pass", subject_type: "ImportUpload").pluck(:subject_id).each do |id|
      upload = ImportUpload.find(id)
      ImportUploadJob.perform_now(id) unless upload.status == "Completed"
    end
  end

  def upload_on_connection_page(paths)
    visit integration_connection_path(books_conn)
    attach_file "integration_export_files", paths
    click_button "integration_export_upload_submit"
    run_tally_imports(books_conn)
  end
end
World(IntegrationsTallySteps)

When("I connect Tally for {string} naming the company {string}") do |company, name|
  visit investor_path(portfolio_company(company))
  within("#connect_tally_direct_form") do
    fill_in "connect_tally_company_name", with: name
    click_button "connect_tally_direct"
  end
end

Given("{string} has a Tally connection to {string}") do |company, name|
  @books_connection = @connection = tally.connect!(owner: portfolio_company(company), company_name: name, user: @user)
end

Then("the connection page offers the export upload") do
  visit integration_connection_path(@books_connection)
  expect(page).to have_css("#integration_export_upload_form")
  expect(page).to have_no_css("#integration_export_samples") # a real connection has no sample export
end

When("the founder opens the link and uploads the simulated Tally company's export") do
  paths = tally_tmp_files(tally_sample_files)
  founder do
    visit connect_link_path(connect_link_token)
    attach_file "connect_link_files", paths
    click_button "connect_link_upload"
  end
  @connect_link ||= IntegrationConnectLink.order(:id).last
end

Then("the connection's upload pass is {string} with read {int}") do |status, read|
  connection = IntegrationConnection.find(@connect_link.reload.integration_connection_id)
  run = connection.integration_sync_runs.where(kind: "pass").order(:id).last
  expect([run.display_status, run.read_count, run.created_by]).to eq([status, read, @user])
end

When("I upload the simulated Tally company's sample export on the connection page") do
  upload_on_connection_page(tally_tmp_files(tally_sample_files(books_conn)))
end

When("I upload only the simulated Tally company's Master.xml on the connection page") do
  upload_on_connection_page(tally_tmp_files(tally_sample_files(books_conn).slice("Master.xml")))
end

When("I upload a file containing {string} on the connection page") do |content|
  upload_on_connection_page(tally_tmp_files("export.xml" => content.gsub('\n', "\n")))
end

When("the simulated Tally company's export was uploaded") do
  tally.upload!(books_conn, tally_sample_files(books_conn).values, user: @user)
  run_tally_imports(books_conn)
end

Then("the {string} account {string} is {string}") do |_label, name, status|
  expect(books_account_row(name).status).to eq(status)
end

Given("the Tally connection's last pass was {int} days ago") do |days|
  books_conn.update_columns(last_pass_started_at: days.days.ago)
end

# TA7 — a hand-written export with Tally's own details (UTF-16 with a byte-order mark, as Tally writes it)
When("a Tally export with a cancelled voucher, an optional voucher, an invoice-mode sale, a foreign-currency entry and a nested group is read") do
  msg = ->(inner) { %(<TALLYMESSAGE xmlns:UDF="TallyUDF">#{inner}</TALLYMESSAGE>) }
  entry = ->(list, ledger, amount) { "<#{list}><LEDGERNAME>#{ledger}</LEDGERNAME><AMOUNT>#{amount}</AMOUNT></#{list}>" }
  voucher = lambda do |extra, *entries|
    msg.call(%(<VOUCHER VCHTYPE="Journal" ACTION="Create"><DATE>20261015</DATE>#{extra}#{entries.join}</VOUCHER>))
  end
  masters = [
    msg.call(%(<GROUP NAME="Logistics"><PARENT>Indirect Expenses</PARENT></GROUP>)),
    msg.call(%(<LEDGER NAME="Sales"><GUID>g-sales</GUID><PARENT>Sales Accounts</PARENT></LEDGER>)),
    msg.call(%(<LEDGER NAME="Freight"><GUID>g-freight</GUID><PARENT>Logistics</PARENT></LEDGER>)),
    msg.call(%(<LEDGER NAME="ICICI Bank"><GUID>g-icici</GUID><PARENT>Bank Accounts</PARENT><OPENINGBALANCE>-200000.00</OPENINGBALANCE></LEDGER>)),
    msg.call(%(<LEDGER NAME="Acme Traders"><GUID>g-acme</GUID><PARENT>Sundry Debtors</PARENT></LEDGER>))
  ]
  party = entry.call("LEDGERENTRIES.LIST", "Acme Traders", "-100000.00")
  allocation = entry.call("ACCOUNTINGALLOCATIONS.LIST", "Sales", "100000.00")
  invoice = msg.call([%(<VOUCHER VCHTYPE="Sales" ACTION="Create" OBJVIEW="Invoice Voucher View"><DATE>20261012</DATE>), party,
                      "<ALLINVENTORYENTRIES.LIST><STOCKITEMNAME>Widget</STOCKITEMNAME>", allocation, "</ALLINVENTORYENTRIES.LIST></VOUCHER>"].join)
  vouchers = [
    invoice,
    voucher.call("", entry.call("ALLLEDGERENTRIES.LIST", "Sales", "50,000.00"), entry.call("ALLLEDGERENTRIES.LIST", "Acme Traders", "-50000.00")),
    voucher.call("<ISCANCELLED>Yes</ISCANCELLED>", entry.call("ALLLEDGERENTRIES.LIST", "Sales", "999999.00")),
    voucher.call("<ISOPTIONAL>Yes</ISOPTIONAL>", entry.call("ALLLEDGERENTRIES.LIST", "Sales", "777.00")),
    voucher.call("", entry.call("ALLLEDGERENTRIES.LIST", "Freight", "-100.00 USD @ &#8377; 83.00/USD = -8300.00"),
                 entry.call("ALLLEDGERENTRIES.LIST", "ICICI Bank", "8300.00"))
  ]
  xml = %(<?xml version="1.0" encoding="UTF-16"?><ENVELOPE><HEADER><TALLYREQUEST>Import Data</TALLYREQUEST></HEADER><BODY><IMPORTDATA>) +
        %(<REQUESTDESC><REPORTNAME>All Masters</REPORTNAME><STATICVARIABLES><SVCURRENTCOMPANY>Rhea Tech Pvt Ltd</SVCURRENTCOMPANY></STATICVARIABLES></REQUESTDESC>) +
        %(<REQUESTDATA>#{masters.join}#{vouchers.join}&#4; </REQUESTDATA></IMPORTDATA></BODY></ENVELOPE>)
  @tally_result = TallyExportParser.new(["\xFF\xFE".b + xml.encode(Encoding::UTF_16LE).b]).call
end

Then("ledger {string} has {int} for {string}") do |name, amount, month|
  account = @tally_result.accounts.find { |a| a["Name"] == name }
  expect(@tally_result.totals.dig(account["AccountID"], month_of(month))).to eq(BigDecimal(amount))
end

Then("ledger {string} of type {string} has {int} for {string}") do |name, type, amount, month|
  account = @tally_result.accounts.find { |a| a["Name"] == name }
  expect([account["Type"], @tally_result.totals.dig(account["AccountID"], month_of(month))]).to eq([type, BigDecimal(amount)])
end

Then("ledger {string} has a month-end balance of {int} for {string}") do |name, amount, month|
  account = @tally_result.accounts.find { |a| a["Name"] == name }
  expect([account["Class"], @tally_result.totals.dig(account["AccountID"], month_of(month))]).to eq(["Balance sheet", BigDecimal(amount)])
end

Then("the export covers only {string}") do |month|
  expect([@tally_result.months, @tally_result.company]).to eq([[month_of(month)], "Rhea Tech Pvt Ltd"])
end

# ── Showcase (business-rules § 6) ─────────────────────────────────────────────────────────────────

Then("Alpha's showcase has {string} with the standard KPIs and a simulated {string} connection") do |name, label|
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  connection = showcase.books_connection(books(label)[:key])
  expect([connection.owner.investor_name, connection.simulated?, connection.status]).to eq([name, true, "connected"])
  expect(InvestorKpiMapping.unscope(:order).where(investor: connection.owner).pluck(:standard_kpi_name))
    .to match_array(IntegrationAccountMapping::STANDARD_KPIS.map(&:first))
end

Given("the showcase was prepared before the accounting connectors") do
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  IntegrationShowcase::BOOKS_KEYS.each { |key| showcase.books_connection(key)&.update_columns(status: "disconnected") }
  @xero_before = showcase.data["xero_connection_id"]
  showcase.update!(data: showcase.data.except(*IntegrationShowcase::BOOKS_KEYS.map { |key| "#{key}_connection_id" }))
end

Then("Alpha's showcase has its three accounting connections and kept its Xero connection") do
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  expect(showcase).to be_complete
  expect(IntegrationShowcase::BOOKS_KEYS.map { |key| [showcase.books_connection(key)&.status, showcase.books_connection(key)&.simulated?] })
    .to eq([["connected", true]] * 3)
  expect(showcase.data["xero_connection_id"]).to eq(@xero_before)
end

# ── Security (business-rules § 5) ─────────────────────────────────────────────────────────────────

module IntegrationsAccountingSecuritySteps
  def start_quickbooks_sign_in(company)
    rack_browser.post integration_connect_path("quickbooks", owner_id: portfolio_company(company).id)
    Rack::Utils.parse_query(URI(rack_browser.last_response.headers["Location"].to_s).query.to_s)["state"]
  end

  def stub_quickbooks_token
    @qb_token = stub_request(:post, QuickbooksProvider::TOKEN_URL).to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { token_type: "bearer", expires_in: 3600, refresh_token: "qb-refresh", access_token: "qb-access" }.to_json
    )
  end
end
World(IntegrationsAccountingSecuritySteps)

When("I connect QuickBooks for {string} myself and the callback says realm {string}") do |company, realm|
  stub_quickbooks_token
  state = start_quickbooks_sign_in(company)
  visit "/integrations/oauth/quickbooks/callback?#{URI.encode_www_form(code: 'qb-code', state:, realmId: realm)}"
end

When("I connect QuickBooks for {string} myself and the callback names realm {string} that Intuit refuses") do |company, realm|
  stub_quickbooks_token
  stub_request(:get, %r{\Ahttps://quickbooks\.api\.intuit\.com/v3/company/#{realm}/companyinfo/}).to_return(
    status: 403, headers: { "Content-Type" => "application/json" },
    body: { Fault: { Error: [{ Message: "message=ApplicationAuthorizationFailed; errorCode=003100; statusCode=403", code: "3100" }],
                     type: "AUTHORIZATION" } }.to_json
  )
  state = start_quickbooks_sign_in(company)
  visit "/integrations/oauth/quickbooks/callback?#{URI.encode_www_form(code: 'qb-code', state:, realmId: realm)}"
end

Then("Intuit's token endpoint was not called") do
  expect(@qb_token).not_to have_been_requested
end

module IntegrationsTallySecuritySteps
  def post_tally_export_as(user)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    integration_sign_in(session, user)
    files = tally_tmp_files(tally_sample_files(books_conn)).map { |path| Rack::Test::UploadedFile.new(path, "application/xml") }
    session.post upload_tally_connection_path(books_conn), params: { files: }
    session
  end
end
World(IntegrationsTallySecuritySteps)

When("an employee of my firm posts the simulated Tally company's export to the connection directly") do
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  post_tally_export_as(employee)
end

When("an admin of {string} posts the simulated Tally company's export to the connection directly") do |tenant|
  entity = Entity.find_by!(name: tenant)
  set_entity_flag(entity, :enable_integrations)
  admin = FactoryBot.create(:user, entity:)
  admin.add_role :company_admin
  post_tally_export_as(admin)
end

When("the founder posts the export to the link again") do
  paths = tally_tmp_files(tally_sample_files)
  founder do
    page.driver.browser.post connect_link_upload_path(connect_link_token),
                             files: paths.map { |path| Rack::Test::UploadedFile.new(path, "application/xml") }
    visit connect_link_path(connect_link_token) if page.driver.browser.last_response.redirect?
  end
end

Then("{string} has {int} {string} connection(s)") do |company, count, label|
  expect(IntegrationConnection.where(provider: books(label)[:key], owner: portfolio_company(company)).not_disconnected.count).to eq(count)
end

When("an employee of my firm posts a {string} connect link for {string} directly") do |label, company|
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  session.post integration_connect_links_path, params: { investor_id: portfolio_company(company).id, email: "x@y.example",
                                                         provider: books(label)[:key] }
end
