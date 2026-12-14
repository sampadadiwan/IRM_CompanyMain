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

# While a held save is pending the page cannot be asked anything: on a Turbo-off form the browser has
# started a full-page navigation, and Playwright answers no query on the frame (Capybara finders, even
# page.evaluate) until it commits - which the hold prevents. So the page reports instead: before the click
# a MutationObserver is put on it that sends what the user sees (busy submit buttons, the loading tile) to
# a function exposed by Playwright, which collects it here. Page-to-test calls still arrive mid-navigation.
def watch_save_feedback
  @save_feedback = Queue.new
  # One name per scenario: a function exposed on the page cannot be exposed again under the same name
  name = "__saveFeedback#{SecureRandom.hex(4)}"
  page.driver.with_playwright_page do |pw|
    # Each report is {"busy" => [values of busy submit buttons], "tile" => true/false}
    pw.expose_function(name, ->(state) { @save_feedback << state })
    pw.evaluate(<<~JS, arg: name)
      (name) => {
        // What the user sees, sent whenever the page changes
        const report = () => window[name]({
          busy: Array.from(document.querySelectorAll("input[type=submit].is-submitting[aria-busy=true]:disabled")).map((b) => b.value),
          tile: !!document.querySelector(".turbo-progress-bar")
        })
        // The busy marks are attributes on the button; the tile is an element Turbo inserts
        new MutationObserver(report).observe(document.documentElement, { subtree: true, childList: true, attributes: true })
      }
    JS
  end
end

# Waits up to `wait` seconds for a report from watch_save_feedback that satisfies the block
def save_feedback_seen?(wait: 5)
  # The monotonic clock: travel_to freezes Time.now, which would make this deadline never pass
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait
  loop do
    remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
    # Out of time: never seen
    return false if remaining <= 0

    state = @save_feedback.pop(timeout: remaining)
    # Queue timed out: never seen
    return false unless state
    # This report shows it: done
    return true if yield(state)
  end
end

When('I click the Save button') do
  # No save held back: an ordinary click
  next click_on("Save") unless @held_route_pattern

  # Watch the page before it becomes unreachable (see watch_save_feedback)
  watch_save_feedback
  # A held save on a Turbo-off form starts a full-page navigation that cannot finish until "the held
  # save goes through", and Playwright's click waits for the navigations it schedules - so it would time
  # out first. Still a real click on the button, just without that wait.
  find_button("Save").native.click(noWaitAfter: true)
end

When('I clear the stakeholder name') do
  fill_in("investor_investor_name", with: "")
end

Then('the {string} button shows it is saving') do |label|
  # Spinner class + aria-busy are set by custom/submit_feedback.js; disabled by Turbo or by the script.
  # A held save: read the page's own reports (it cannot be queried, see watch_save_feedback)
  if @save_feedback
    expect(save_feedback_seen? { |state| state["busy"].include?(label) }).to be(true), "the #{label} button was never shown busy while the save was held"
  else
    expect(page).to have_css("input[type=submit][value=#{label.to_json}].is-submitting[aria-busy=true]:disabled", wait: 5)
  end
end

Then('the page loading tile is showing') do
  # A held save: read the page's own reports, as above
  if @save_feedback
    expect(save_feedback_seen? { |state| state["tile"] }).to be(true), "the loading tile never showed while the save was held"
  else
    expect(page).to have_css(".turbo-progress-bar", wait: 5)
  end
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
