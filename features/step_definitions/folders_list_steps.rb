# Steps for features/documents/folders_list.feature - folders#index paged with pagy. IDs FL1-FL5 are the
# scenario comments.

# Regular folders under the firm's root folder, named with a two-digit number so path order = number order
Given('the entity has {int} folders named {string} to {string}') do |_count, first, last|
  prefix = first.sub(/\d+\z/, "")
  (first[/\d+\z/].to_i..last[/\d+\z/].to_i).each do |n|
    Folder.create!(name: format("%s%02d", prefix, n), parent: @user.entity.root_folder, entity: @user.entity)
  end
end

When('I open the folders list') do
  visit(folders_path)
  expect(page).to have_css("table#folders", wait: 15)
end

When('I go to the next page of the folders list') do
  current = page.find("nav.pagy-bootstrap li.active").text
  within("nav.pagy-bootstrap") { find("a[aria-label='Next']").click }
  # Wait for the next page to be the active one before reading the rows
  expect(page).to have_css("nav.pagy-bootstrap li.active", text: (current.to_i + 1).to_s, wait: 15)
end

When('I search the folders list for {string}') do |term|
  within("#folders_search") do
    fill_in("q[full_path_cont]", with: term)
    click_on("Search")
  end
  expect(page).to have_field("q[full_path_cont]", with: term, wait: 15)
end

When('I sort the folders list by {string} descending') do |column|
  # The first click sorts ascending, the second descending
  find("table#folders th a.sort_link", text: column).click
  expect(page).to have_css("table#folders th a.sort_link.asc", text: column, wait: 15)
  find("table#folders th a.sort_link", text: column).click
  expect(page).to have_css("table#folders th a.sort_link.desc", text: column, wait: 15)
end

Then('the folders list should show {int} folders') do |count|
  expect(page).to have_css("table#folders tbody tr[id^='folder_']", count:, wait: 15)
end

Then('the folders list should show {string} but not {string}') do |shown, hidden|
  within("table#folders tbody") do
    expect(page).to have_link(shown, exact: true, wait: 15)
    expect(page).to have_no_link(hidden, exact: true)
  end
end

Then('the first folder in the folders list should be {string}') do |name|
  expect(page).to have_css("table#folders tbody tr[id^='folder_']:first-child td:first-child a", text: name, wait: 15)
end

Then('the folders list should be on page {int}') do |number|
  expect(page).to have_css("nav.pagy-bootstrap li.active", text: number.to_s, wait: 15)
end

Then('the folders list should still show all folders and the search {string}') do |term|
  # "Hide System Folders" is offered only while all=true is on the URL
  expect(page).to have_link("Hide System Folders")
  expect(page).to have_field("q[full_path_cont]", with: term)
end

Then('the folders list should say no folders match {string}') do |term|
  expect(page).to have_css("#folders_empty", text: %(No folders match "#{term}"))
end

# FL6 - typed as a URL, the way a stale bookmark reaches the page
When('I open page {int} of the folders list') do |number|
  visit(folders_path(page: number))
  expect(page).to have_css("table#folders", wait: 15)
end
