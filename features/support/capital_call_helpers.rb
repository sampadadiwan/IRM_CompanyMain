# Asserts a capital-call create form submitted and landed on the new call's show page.
#
# Why not the "Capital call was successfully created." flash: a flash is consumed by the
# first request after the redirect, and the show page is not always that request — when
# another request from the browser reaches the server first, the call is saved and the
# show page renders with no flash. That made the create steps flaky (12 failures in two
# days, call created every time). The path and the call's name only appear once the save
# succeeded: a failed save re-renders the form at /capital_calls, which does not match.
module CapitalCallHelpers
  def expect_capital_call_created(name)
    expect(page).to have_current_path(%r{\A/capital_calls/\d+\z})
    expect(page).to have_content(name)
  end
end

World(CapitalCallHelpers)
