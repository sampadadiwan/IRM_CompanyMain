# Grant Access / Edit Access as a popup. features/core/access_right_form_popup.feature
# The popup steps themselves are shared: frame_popup_steps.rb; toggles: ios_toggle_helpers.rb

def fund_access_right_for(email)
  AccessRight.find_by!(owner: @fund, user_id: User.find_by!(email: email).id)
end

When("I open the fund's access rights") do
  # The same list the fund page's Access Rights tab loads (funds/_owner_fund_details)
  visit access_rights_path(owner_id: @fund.id, owner_type: "Fund", entity_id: @user.entity_id)
end

When('I grant {string} {string} access from the popup') do |full_name, perms|
  within(FRAME_POPUP) do
    select "Employee", from: "access_right_email_or_cat"
    # H1 — the select2 picker opens inside the popup (access_controller.js
    # dropdownParent), so its search box takes typing and its list is on top
    within("#employee_form_group") do
      find(".select2-selection--multiple").click
      find(".select2-search__field").set(full_name)
    end
    find("li.select2-results__option", text: full_name).click
    wanted = perms.split(",").map(&:strip)
    %w[create read update destroy].each { |perm| set_toggle("permissions_#{perm}", wanted.include?(perm)) }
    click_on "Save"
  end
end

Then('only the {string} permission should be switched on in the popup') do |perm|
  within(FRAME_POPUP) do
    %w[create read update destroy].each do |key|
      expect(find("#permissions_#{key}", visible: :all).checked?).to eq(key == perm)
    end
  end
end

Then('{string} should have {string} access to the fund') do |email, perms|
  expected = perms.split(",").map { |perm| perm.strip.to_sym }.sort
  ar = nil
  wait_up_to(10) { (ar = AccessRight.find_by(owner: @fund, user_id: User.find_by!(email: email).id)) && ar.permissions.to_a.sort == expected }
  expect(ar.permissions.to_a.sort).to eq(expected)
end

When('I edit the access for {string}') do |email|
  within("##{ActionView::RecordIdentifier.dom_id(fund_access_right_for(email))}") { click_on "Edit" }
end

When('I set the popup permissions to {string} and save') do |perms|
  wanted = perms.split(",").map(&:strip)
  within(FRAME_POPUP) do
    %w[create read update destroy].each { |perm| set_toggle("permissions_#{perm}", wanted.include?(perm)) }
    click_on "Save"
  end
end

Then('the access row for {string} should show {string}') do |email, text|
  within("##{ActionView::RecordIdentifier.dom_id(fund_access_right_for(email))}") do
    expect(page).to have_content(text, wait: 10)
  end
end

Given('the investor has access to the fund') do
  @stakeholder_access = AccessRight.create!(owner: @fund, entity: @fund.entity, access_to_investor_id: @investor.id,
                                            access_type: "Fund")
end

Then("the stakeholder's access row should offer no Edit") do
  within("##{ActionView::RecordIdentifier.dom_id(@stakeholder_access)}") do
    expect(page).to have_button("Delete")
    expect(page).to have_no_link("Edit")
  end
end

# X1 — a request the form never sends: same session (and its CSRF token when there is one), posting
# fields the Edit form does not have. Only the permissions may change.
When('a forged update moves the access for {string} to {string} with {string} permission') do |email, other_email, perm|
  @forged = fund_access_right_for(email)
  other = User.find_by!(email: other_email)
  page.execute_script(<<~JS, access_right_path(@forged), other.id, perm)
    const [url, otherId, perm] = arguments;
    const body = new URLSearchParams();
    body.append("_method", "patch");
    body.append("access_right[user_id]", otherId);
    body.append("access_right[owner_type]", "Entity");
    body.append("access_right[owner_id]", otherId);
    body.append("access_right[permissions][]", perm);
    // Test env runs without forgery protection, so there may be no token meta
    const token = document.querySelector("meta[name=csrf-token]")?.content;
    const headers = { "Accept": "text/html" };
    if (token) headers["X-CSRF-Token"] = token;
    fetch(url, { method: "POST", body: body, headers: headers });
  JS
end

Then('the access for {string} should still be on the fund with {string} access') do |email, perm|
  wait_up_to(10) { @forged.reload.permissions.to_a == [perm.to_sym] }
  expect(@forged.reload.user_id).to eq(User.find_by!(email: email).id)
  expect([@forged.owner_type, @forged.owner_id]).to eq(["Fund", @fund.id])
  expect(@forged.permissions.to_a).to eq([perm.to_sym])
end

When('I visit the standalone edit page for the access') do
  visit edit_access_right_path(@access_right)
end

When('I switch on the {string} permission and save the page form') do |perm|
  toggle_on("permissions_#{perm}")
  click_on "Save"
end

Then("I should be on the access right's page") do
  expect(page).to have_current_path(access_right_path(@access_right), wait: 10)
end
