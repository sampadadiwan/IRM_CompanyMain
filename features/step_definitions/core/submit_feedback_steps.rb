# Steps for features/core/submit_feedback.feature
#
# A save is held back in the browser (a Playwright route that does not answer yet), so the clicked
# button's busy state can be checked before the server sees the request; "goes through" lets it continue.

When('I open the capital commitment edit page') do
  visit(edit_capital_commitment_path(@capital_commitment))
end

# Hold the next non-GET request to the record's own path; the page it redirects to (a GET) loads as usual
def hold_next_save_to(path)
  @held_saves = Queue.new
  @held_route_pattern = "**#{path}"
  page.driver.with_playwright_page do |pw|
    pw.route(@held_route_pattern, lambda { |route, request|
      if request.method == "GET"
        route.continue
      else
        @held_saves << route
      end
    })
  end
end

When('the next save to the investor is held back') do
  hold_next_save_to(investor_path(@investor || Investor.last))
end

When('the next save to the capital commitment is held back') do
  hold_next_save_to(capital_commitment_path(@capital_commitment))
end

When('I click the Save button') do
  click_on("Save")
end

When('I clear the stakeholder name') do
  fill_in("investor_investor_name", with: "")
end

Then('the {string} button shows it is saving') do |label|
  # Spinner class + aria-busy are set by custom/submit_feedback.js; disabled by Turbo or by the script
  expect(page).to have_css("input[type=submit][value=#{label.to_json}].is-submitting[aria-busy=true]:disabled", wait: 5)
end

Then('the page loading tile is showing') do
  expect(page).to have_css(".turbo-progress-bar", wait: 5)
end

When('the held save goes through') do
  route = @held_saves.pop(timeout: 15)
  raise "no save request was sent" unless route

  route.continue
  page.driver.with_playwright_page { |pw| pw.unroute(@held_route_pattern) }
end

Then('the {string} button is not saving') do |label|
  # The script marks a submit one tick after it, once every listener has had the chance to stop it:
  # give that tick time to pass before checking nothing was marked
  sleep 0.5
  expect(page).to have_no_css("input.is-submitting, [aria-busy=true].btn")
  expect(page).to have_css("input[type=submit][value=#{label.to_json}]:not(:disabled)")
end
