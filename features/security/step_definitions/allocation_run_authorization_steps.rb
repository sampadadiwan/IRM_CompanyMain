# Step definitions for features/security/allocation_run_authorization.feature (coverage review 2026-12-08,
# allocation runs gap C36): Allocate, Lock and Unlock are refused to a read-only employee of the firm and to
# another firm's admin.
#
# Refused users never see the Allocate screen (its Submit, Lock and Unlock buttons live only there), so the
# refused requests are sent from their own signed-in browser: a small form built on the page with the page's
# CSRF token, exactly what a hand-made request from that browser would be. The owner's happy pair uses the
# same mechanism, so a refusal can't be an artefact of how the request is sent.

After("@allocation_run_authorization") do
  next if @fund.nil?

  AccountEntry.where(fund_id: @fund.id).delete_all
  AllocationRun.where(fund_id: @fund.id).delete_all
end

module AllocationRunAuthorizationHelpers
  def arauth_user(who)
    case who
    when "the read-only employee" then @arauth_read_only
    when "the other firm's admin" then @arauth_outsider
    when "the fund's admin" then @user
    else raise "Unknown user #{who}"
    end
  end

  def arauth_run(which)
    which == "locked" ? @arauth_locked_run : @arauth_open_run
  end

  # Submits a form from the signed-in browser and waits for the response page to replace the current one
  def arauth_submit(action, method, fields = {})
    eventually { expect(page.evaluate_script("document.readyState")).to eq("complete") }
    page.execute_script("window.__arauthOld = true")
    inputs = fields.map { |k, v| "add(#{k.to_s.to_json}, #{v.to_s.to_json});" }.join(" ")
    page.execute_script(<<~JS)
      (function () {
        const f = document.createElement('form'); f.method = 'POST'; f.action = #{action.to_json};
        const add = (n, v) => { const i = document.createElement('input'); i.type = 'hidden'; i.name = n; i.value = v; f.appendChild(i); };
        add('authenticity_token', document.querySelector('meta[name="csrf-token"]')?.content || '');
        add('_method', #{method.to_json});
        #{inputs}
        document.body.appendChild(f); f.submit();
      })();
    JS
    # A full navigation drops the marker set on the old page
    # ...and the response page has finished loading before the next step reads or submits from it
    eventually do
      expect(page.evaluate_script("window.__arauthOld === true")).to be(false)
      expect(page.evaluate_script("document.readyState")).to eq("complete")
    end
  end
end
World(AllocationRunAuthorizationHelpers)

Given("the allocation authorization fund has an open run and a locked run") do
  AccountEntry.where(fund_id: @fund.id).delete_all
  AllocationRun.where(fund_id: @fund.id).delete_all
  WithValidationRules.skip do
    @arauth_open_run = AllocationRun.create!(entity_id: @fund.entity_id, fund: @fund, user: @user, run_allocations: true,
                                             start_date: Date.new(2024, 1, 1), end_date: Date.new(2024, 3, 31),
                                             status: "Success", locked: false)
    @arauth_locked_run = AllocationRun.create!(entity_id: @fund.entity_id, fund: @fund, user: @user, run_allocations: true,
                                               start_date: Date.new(2024, 4, 1), end_date: Date.new(2024, 6, 30),
                                               status: "Success", locked: true)
  end
end

Given("the allocation authorization firm has a read-only employee of the fund") do
  @arauth_read_only = FactoryBot.create(:user, entity: @fund.entity)
  @arauth_read_only.add_role(:employee)
  # A grant on the fund with no update permission: the fund opens, its edit actions do not
  AccessRight.create!(owner: @fund, entity_id: @fund.entity_id, user_id: @arauth_read_only.id,
                      access_type: "Fund", notify: false)
end

Given("another firm has an admin for the allocation authorization checks") do
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Outside Partners #{SecureRandom.hex(2)}")
  @arauth_outsider = FactoryBot.create(:user, entity: other)
  @arauth_outsider.add_role(:company_admin)
  FactoryBot.create(:fund, entity: other, name: "Outside Fund I", currency: "INR")
end

When("{string} signs in for the allocation authorization checks") do |who|
  Capybara.reset_sessions!
  log_in(arauth_user(who))
end

When("they open the fund's Allocate screen") do
  visit allocate_form_fund_path(@fund.id, run_allocations: true)
end

When("they open the fund's page") do
  visit fund_path(@fund)
end

When("they send Lock for the {word} run from their browser") do |which|
  arauth_submit(lock_allocation_run_path(arauth_run(which)), "patch")
end

When("they send Unlock for the {word} run from their browser") do |which|
  arauth_submit(unlock_allocation_run_path(arauth_run(which)), "patch")
end

When("they send Allocate for {string} to {string} from their browser") do |start_date, end_date|
  @arauth_runs_before = AllocationRun.where(fund_id: @fund.id).count
  arauth_submit(allocate_fund_path(@fund), "patch", start_date:, end_date:, run_allocations: "true")
end

Then("the allocation request is refused with Access Denied") do
  expect(page).to have_content("Access Denied")
  expect(page).to have_no_content("AllocationRun locked successfully")
  expect(page).to have_no_content(/Unlocked \d+ AllocationRun/)
end

Then("the Allocate screen's Submit, Lock and Unlock are not shown") do
  expect(page).to have_no_button("Submit")
  expect(page).to have_no_css("button[aria-label='Lock']")
  expect(page).to have_no_css("button[aria-label='Unlock']")
end

Then("the Allocate screen shows Submit, Lock and Unlock") do
  expect(page).to have_button("Submit")
  expect(page).to have_css("button[aria-label='Lock']", visible: :all)
  expect(page).to have_css("button[aria-label='Unlock']", visible: :all)
end

Then("they see the fund's name on its page") do
  expect(page).to have_content(@fund.name)
  expect(page).to have_no_content("Access Denied")
end

Then("the {word} run is still {word}") do |which, state|
  expect(arauth_run(which).reload.locked).to be(state == "locked")
end

Then("the {word} run is now {word}") do |which, state|
  eventually { expect(arauth_run(which).reload.locked).to be(state == "locked") }
end

Then("no allocation run was started on the fund") do
  expect(AllocationRun.where(fund_id: @fund.id).count).to eq(@arauth_runs_before)
  expect(AllocationRun.where(fund_id: @fund.id, start_date: Date.new(2024, 7, 1))).to be_none
end
