Given("there is a document {string} in the entity's root folder") do |args|
  @entity = @user.entity
  @document = Document.new(entity: @entity, folder: @entity.root_folder, user: @user)
  @document.file = File.open("public/sample_uploads/GrantLetter.docx")
  key_values(@document, args)
  @document.save!
end

When('I visit the document page') do
  visit(document_path(@document))
  wait_for_page_to_settle
end

When('I visit the approval response page') do
  @approval.reload.generate_responses if @approval.approval_responses.empty?
  @approval_response = @approval.approval_responses.first!
  visit(approval_response_path(@approval_response))
  wait_for_page_to_settle
end

def dropdown_toggle_button(label)
  find("button.dropdown-toggle[data-bs-toggle='dropdown']", text: label)
end

When('I open the {string} dropdown') do |label|
  dropdown_toggle_button(label).click
end

Then('the {string} dropdown should be open') do |label|
  expect(page).to have_css("button.dropdown-toggle.show[aria-expanded='true']", text: label)
  expect(dropdown_toggle_button(label)).to have_sibling(".dropdown-menu.show")
end

Then('the {string} dropdown should be closed') do |label|
  expect(page).to have_css("button.dropdown-toggle[aria-expanded='false']", text: label)
  expect(dropdown_toggle_button(label)).to have_no_sibling(".dropdown-menu.show")
end

When('I hover the {string} dropdown button') do |label|
  dropdown_toggle_button(label).hover
end

Then('I should see the tooltip {string}') do |text|
  expect(page).to have_css(".tooltip.show .tooltip-inner", exact_text: text)
end

Then('I should not see the tooltip {string}') do |text|
  expect(page).to have_no_css(".tooltip.show .tooltip-inner", exact_text: text)
end

# X1: static scan. ERB is blanked first (keeping its newlines, so line numbers stay right) because a `%>`
# inside an attribute would otherwise end the tag early; ERB tags are then checked on their own for
# helper-built markup (`data: { bs_toggle: "dropdown", bs_title: ... }`).
Then('no view template has a tag with both a dropdown toggle and a tooltip') do
  dropdown_attr = /data-bs-toggle\s*=\s*["']dropdown["']/
  tooltip_attr = /data-bs-title\s*=/
  dropdown_helper = /bs_toggle:\s*["']dropdown["']|["']bs-toggle["']\s*=>\s*["']dropdown["']/
  tooltip_helper = /bs_title:|["']bs-title["']\s*=>/
  offenders = []

  Rails.root.glob("app/**/*.erb").each do |path|
    source = File.read(path)
    line_of = ->(offset) { source[0...offset].count("\n") + 1 }
    relative = path.relative_path_from(Rails.root)

    source.to_enum(:scan, /<%.*?%>/m).each do
      erb = Regexp.last_match
      offenders << "#{relative}:#{line_of.call(erb.begin(0))}" if erb[0].match?(dropdown_helper) && erb[0].match?(tooltip_helper)
    end

    html = source.gsub(/<%.*?%>/m) { |erb| erb.gsub(/[^\n]/, " ") }
    html.to_enum(:scan, /<[a-zA-Z][^<>]*>/m).each do
      tag = Regexp.last_match
      offenders << "#{relative}:#{line_of.call(tag.begin(0))}" if tag[0].match?(dropdown_attr) && tag[0].match?(tooltip_attr)
    end
  end

  expect(offenders).to be_empty,
                       "A dropdown toggle also carries a tooltip; Bootstrap keeps one component per element, so the " \
                       "menu will not close when another opens. Put data-bs-title on an inner <span> instead:\n" \
                       "#{offenders.join("\n")}"
end

# X2: fixed test markup, added the way a Turbo frame or a JS-built row would add it, then the tooltip controller is
# asked to rescan (its tooltip:reinit hook on <body>)
When('a dropdown toggle with a tooltip is added to the page') do
  wait_for_page_to_settle
  page.execute_script(<<~JS)
    const wrapper = document.createElement("div")
    wrapper.className = "dropdown d-inline-block mt-3"
    wrapper.innerHTML =
      '<button type="button" id="x2_toggle" class="btn btn-outline-primary dropdown-toggle" ' +
      'data-bs-toggle="dropdown" aria-expanded="false" data-bs-title="X2 tooltip">X2 menu</button>' +
      '<ul class="dropdown-menu" aria-labelledby="x2_toggle"><li><span class="dropdown-item">X2 item</span></li></ul>'
    document.querySelector("main").prepend(wrapper)
    document.body.dispatchEvent(new CustomEvent("tooltip:reinit"))
  JS
end

Then('the added dropdown toggle has no tooltip') do
  expect(page.evaluate_script("window.bootstrap.Tooltip.getInstance(document.getElementById('x2_toggle')) === null")).to be(true)
end

When('I open the added dropdown') do
  find("#x2_toggle").click
end

Then('the added dropdown should be open') do
  expect(page).to have_css("#x2_toggle.show[aria-expanded='true']")
  expect(page).to have_css(".dropdown-menu.show[aria-labelledby='x2_toggle']")
end

Then('the added dropdown should be closed') do
  expect(page).to have_css("#x2_toggle[aria-expanded='false']")
  expect(page).to have_no_css(".dropdown-menu.show[aria-labelledby='x2_toggle']")
end

# E6: no tooltip:reinit, so the tooltip controller first meets this toggle's tooltip in its shown.bs.dropdown scan
When('a dropdown toggle whose tooltip is not set up yet is added to the page') do
  wait_for_page_to_settle
  page.execute_script(<<~JS)
    const wrapper = document.createElement("div")
    wrapper.className = "dropdown d-inline-block mt-3"
    wrapper.innerHTML =
      '<button type="button" id="late_toggle" class="btn btn-outline-primary dropdown-toggle" ' +
      'data-bs-toggle="dropdown" aria-expanded="false"><span id="late_label" data-bs-title="Late tooltip">Late menu</span></button>' +
      '<ul class="dropdown-menu" aria-labelledby="late_toggle"><li><span class="dropdown-item">Late item</span></li></ul>'
    document.querySelector("main").prepend(wrapper)
  JS
  expect(page.evaluate_script("window.bootstrap.Tooltip.getInstance(document.getElementById('late_label')) === null")).to be(true)
end

When('I open the late dropdown') do
  find("#late_toggle").click
  expect(page).to have_css(".dropdown-menu.show[aria-labelledby='late_toggle']")
  # The shown.bs.dropdown scan has run once the tooltip exists
  page.document.synchronize do
    created = page.evaluate_script("window.bootstrap.Tooltip.getInstance(document.getElementById('late_label')) !== null")
    raise Capybara::ExpectationNotMet, "late_label's tooltip was not set up when its menu opened" unless created
  end
end

When("I hover the late dropdown's label") do
  find("main", match: :first).hover
  find("#late_label").hover
end

Then('the late dropdown should be open') do
  expect(page).to have_css("#late_toggle.show[aria-expanded='true']")
  expect(page).to have_css(".dropdown-menu.show[aria-labelledby='late_toggle']")
end
