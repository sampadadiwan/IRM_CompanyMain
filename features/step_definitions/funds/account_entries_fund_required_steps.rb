# Step definitions for features/funds/ledger/account_entries_fund_required.feature (Playwright).
# Fixtures (funds, entries) come from account_entries_index_query_steps.rb; "the page should say it
# shows fund" from account_entries_default_fund_steps.rb (it reads @aedf_notice, set here too).

# The incident's condition: reporting_date greater than a date, in the filter builder's advanced shape
def aef_reporting_date_after(date)
  { c: { "0" => { a: { "0" => { name: "reporting_date" } }, p: "gt", v: { "0" => { value: date } } } } }
end

# Opens a bookmarked URL in the browser and waits for the page the server ends on (after any redirect)
def aef_open(path)
  visit path
  expect(page).to have_css("body", wait: 20)
  @aedf_notice = page.all(".alert-info", visible: :all).map(&:text)
end

# Sends a request from the signed-in browser page (same session cookies) and keeps its status and body.
# Used for answers a page cannot show: a JSON error, or an Excel export answered 204 No Content.
def aef_browser_fetch(path)
  visit "/" unless page.has_css?("meta[name='csrf-token']", visible: :all, wait: 0)
  @aef_response = page.evaluate_async_script(<<~JS, path)
    const [url, done] = arguments;
    fetch(url, { credentials: "same-origin" })
      .then(r => r.text().then(body => done({ status: r.status, body: body })))
      .catch(e => done({ status: 0, body: String(e) }));
  JS
end

# A relation that MySQL "stopped": loading it raises what Rails raises for MAX_EXECUTION_TIME
module AefTimedOutRelation
  private

  def exec_queries(&)
    raise ActiveRecord::StatementTimeout, "Mysql2::Error: Query execution was interrupted, maximum statement execution time exceeded"
  end
end

# The timeout stub is on a class the server thread shares; undo it after every scenario of this feature
After('@account_entries_fund_required') do
  RSpec::Mocks.space.proxy_for(AccountEntryReport).reset
  ActiveJob::Base.queue_adapter = :inline if ActiveJob::Base.queue_adapter.is_a?(ActiveJob::QueueAdapters::TestAdapter)
end

### Screens ####################################################################

When('I open the account entries filter') do
  aef_open(account_entries_path(filter: true))
end

When('I open the bookmarked All Funds account entries list with reporting date after {string}') do |date|
  aef_open(account_entries_path(fund_id: "", pivot: "false", q: aef_reporting_date_after(date)))
end

When('I open the bookmarked All Funds account entries pivot') do
  aef_open(account_entries_path(fund_id: "", pivot: "true", filter: true))
end

# A bookmarked URL with no fund_id key; q is the ransack hash as JSON
When('I open the account entries list with no fund and the filter {string}') do |q_json|
  aef_open(account_entries_path(q: JSON.parse(q_json)))
end

Then('the account entries fund filter should offer only {string}') do |fund_names|
  select = page.find("select#fund_id", visible: :all, wait: 20)
  # Only options the user can pick: a disabled placeholder is never submitted
  pickable = select.all("option:not([disabled])", visible: :all)
  expect(pickable.map(&:text)).to match_array(fund_names.split(",").map(&:strip))
  # (not RSpec's `all` matcher: inside a Capybara step `all` is Capybara's finder)
  expect(pickable.map(&:value)).not_to include("")
  expect(select.all("option", visible: :all).map(&:text)).not_to include("All Funds")
end

Then('the account entries page should list {string} but not {string}') do |shown, hidden|
  expect(page).to have_content(shown, wait: 20)
  expect(page).to have_no_content(hidden)
end

Then('the account entries filter should still hold the date {string}') do |date|
  # The date widget shows the locale format; its hidden input carries the ISO value that is submitted
  values = page.all("input[name$='[value]']", visible: :all).map(&:value)
  expect(values).to include(date)
end

Then('I should be on the page of fund {string}') do |fund_name|
  expect(page).to have_current_path(fund_path(aeiq_fund!(fund_name)), wait: 20)
end

### Browser requests without a page ############################################

When('my browser requests the account entries JSON feed with a blank fund') do
  aef_browser_fetch(account_entries_path(fund_id: "", format: :json, all: true))
end

When('my browser requests the account entries JSON feed of fund {string}') do |fund_name|
  aef_browser_fetch(account_entries_path(fund_id: aeiq_fund!(fund_name).id, format: :json, all: true))
end

Then('the browser should get status {int} with the error {string}') do |status, message|
  expect(@aef_response["status"]).to eq(status), "got #{@aef_response['status']}: #{@aef_response['body'][0, 300]}"
  expect(JSON.parse(@aef_response["body"])).to eq("error" => message)
end

# The Download link is a plain GET of the .xlsx URL, answered 204 with an in-app alert
When('my browser requests the {word} account entries Excel export with a blank fund') do |export|
  ActiveJob::Base.queue_adapter = :test
  aef_browser_fetch(account_entries_path(fund_id: "", pivot: (export == "pivot").to_s, format: :xlsx))
  expect(@aef_response["status"]).to eq(204)
end

Then('I should get the {string} alert {string}') do |level, message|
  sent = UserAlertSpy.sent.select { |alert| alert[:user_id] == @user.id }
  expect(sent).to include(a_hash_including(level: level, message: message)), "alerts sent: #{sent.inspect}"
end

Then('no account entries export job should be queued') do
  queued = ActiveJob::Base.queue_adapter.enqueued_jobs.select { |job| job[:job] == ModelDownloadJob }
  expect(queued).to be_empty
end

### Background jobs ############################################################

# As the controller queued it before the refusal existed: params straight from an All Funds page
Given('an account entries Excel export with a blank fund is already queued') do
  @docs_count = Document.count
  @aef_stale_job_args = { model_class: "AccountEntry", params: { "fund_id" => "", "pivot" => "false" },
                          user_id: @user.id, template: "account_entries/index", filename: "account_entries.xlsx", url: nil }
end

When('the queued account entries export runs') do
  # The job tells the user, then re-raises so Sidekiq records the failure
  expect { ModelDownloadJob.new.perform(**@aef_stale_job_args) }.to raise_error(StandardError, /Choose a fund/)
end

Then('no export file should have been generated') do
  expect(Document.count).to eq(@docs_count)
end

### Timeouts ###################################################################

# SQLite has no MAX_EXECUTION_TIME, so make the list's relation fail the way MySQL does when the
# hint fires: the hint is applied in AccountEntryList via AccountEntryReport.with_statement_timeout
Given('the database stops every account entries list query at its time limit') do
  allow(AccountEntryReport).to receive(:with_statement_timeout).and_wrap_original do |original, relation|
    original.call(relation).extending(AefTimedOutRelation)
  end
end

### Feed columns and grouped view ##############################################

# AEF-F1 — the feed's SELECT leaves out explanation; give the entry one so its absence is real
Given('entry {string} has notes {string}, custom field {string} {string} and a formula explanation') do |name, notes, key, value|
  entry = AccountEntry.find_by!(name: name)
  entry.update_columns(notes: notes, json_fields: (entry.json_fields || {}).merge(key => value), explanation: ["Fee = 1% x Commitment"])
end

Then('the account entries feed row {string} should have notes {string} and custom field {string} {string}') do |name, notes, key, value|
  expect(@aef_response["status"]).to eq(200), "got #{@aef_response['status']}: #{@aef_response['body'][0, 300]}"
  row = JSON.parse(@aef_response["body"]).find { |r| r["name"] == name }
  expect(row).to be_present, "no feed row named #{name}"
  expect(row["notes"]).to eq(notes)
  expect(row["custom_fields"]).to include(key => value)
end

# AEF-G1 — as the group filter (and a saved report) sends it: template index_group, agg_field amount
When('I open the account entries of fund {string} grouped by {string}') do |fund_name, field|
  aef_open(account_entries_path(fund_id: aeiq_fund!(fund_name).id, group_fields: [field], agg_field: "amount",
                                agg_type: "sum", template: "index_group"))
end

# groups: '"Fee" totalling 200.0, "Other" totalling 5.0' — read from the grid's embedded data
Then('the grouped account entries should show {}') do |groups|
  data = JSON.parse(page.find("#adhoc_grid", visible: :all, wait: 20)["data-grid-data"])
  expected = groups.scan(/"([^"]+)" totalling ([\d.]+)/).to_h { |label, total| [label, total.to_f] }
  shown = data.to_h { |row| [row.except("amount_total").values.join(" "), row["amount_total"].to_f] }
  expect(shown).to eq(expected)
end
