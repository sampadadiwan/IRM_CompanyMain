Then('the folder should have no owner') do
  expect(@folder.owner).to eq(nil)
end

Then('the folder should have no access_rights') do
  expect(@folder.access_rights).to eq([])
end

Then('the deal document folder should be created') do
  expect(@deal.document_folder).not_to eq(nil)
  expect(@deal.document_folder_id).to eq(@deal.document_folder.id)
  expect(@deal.document_folder.owner).to eq(@deal)
end

Then('the deal data room should be created') do
  @data_room = @deal.data_room_folder
  expect(@data_room).not_to eq(nil)
  expect(@data_room.owner).to eq(@deal)
  expect(@data_room.name).to eq("Overview")
  expect(@data_room.full_path).to eq("/Deals/#{@deal.name}/Overview")
end

Then('the deal data room should have the correct access_rights') do
  @deal.reload
  @data_room.reload
  puts "\n####data_room.access_rights####\n"
  puts @data_room.access_rights.to_json
  expect(@deal.access_rights.length).to eq(@data_room.access_rights.length)
end

Given('there is a child folder in the data room') do
  @child_folder = Folder.create(name: "Child Folder", parent: @data_room, entity: @data_room.entity)
end

Then('the child folder should have the correct access_rights') do
  expect(@child_folder.owner).to eq(@data_room.owner)
  puts "\n####child_folder.access_rights####\n"
  puts @child_folder.access_rights.to_json
  expect(@child_folder.access_rights.length).to eq(@data_room.access_rights.length)
end

Given('the folder has children {string}') do |string|
  child_folders = string.split("/")
  child_folders.each do |name|
    child = @folder.children.create(name:, entity: @folder.entity)
  end
end

Given('folder {string} has sub-folders {string}') do |parent_folder_name, sub_folders_string|
  parent_folder = Folder.find_by(name: parent_folder_name, entity: @folder.entity)
  sub_folders = sub_folders_string.split("/")
  sub_folders.each do |sub_folder_name|
    parent_folder.children.create!(name: sub_folder_name, entity: @folder.entity)
  end
end

Given('each folder has {string} documents') do |count|
  @folder.reload.descendants.each do |folder|
    count.to_i.times do |i|
      Document.create!(entity: @folder.entity, name: "Doc #{folder.name} #{i}", text: Faker::Company.catch_phrase, user: @user, folder:, file: File.new("public/sample_uploads/GrantLetter.docx", "r"))
    end
  end
end

Given('there is an independent access_right for another user on folder {string}') do |folder_name|
  folder = Folder.find_by!(name: folder_name, entity: @folder.entity)
  @other_user = FactoryBot.create(:user)
  # Use an investor to ensure it doesn't match the root access right's filters
  @independent_investor = FactoryBot.create(:investor, entity: folder.entity)
  @independent_ar = AccessRight.create!(owner: folder, access_to_investor_id: @independent_investor.id, cascade: false, entity_id: folder.entity_id)
end

Given('there is an independent access_right for the same user on folder {string}') do |folder_names|
  # We add independent access rights for the SAME user who will get cascading access later.
  # These should be deleted because the user_id matches.
  folder_names.split("/").each do |name|
    folder = Folder.find_by!(name: name, entity: @folder.entity)
    AccessRight.create!(owner: folder, user_id: @user.id, cascade: false, entity_id: folder.entity_id)
  end
end

When('the root folder is given access rights') do
  @root_folder_ar = AccessRight.create!(owner: @folder, user_id: @user.id, cascade: true, entity_id: @folder.entity_id)
end

Given('I am tracking FolderAccessJob enqueues') do
  # Wrap perform_later so nested enqueues triggered inline (ActiveJob is :inline in Cucumber)
  # are counted too, not just the first top-level call.
  @folder_access_job_count = 0
  allow(FolderAccessJob).to receive(:perform_later).and_wrap_original do |original_method, *args, &block|
    @folder_access_job_count += 1
    original_method.call(*args, &block)
  end
end

Then('FolderAccessJob should have been enqueued {string} times') do |count|
  expect(@folder_access_job_count).to eq(count.to_i)
end

Then('the child folders should have the same access rights') do
  @folder.reload.descendants.each do |folder|
    puts "Checking folder #{folder.name} access rights"
    # Filter by parent_access_right_id to ensure we are checking the CASCADING one
    ar = folder.access_rights.find_by(user_id: @user.id, parent_access_right_id: @root_folder_ar.id)
    ar.should_not be_nil
    # Replicated copies must not carry cascade=true forward, or Folder#access_rights_changed
    # would enqueue another FolderAccessJob for a subtree the original job already covered.
    expect(ar.cascade).to eq(false)
    expect(ar.entity_id).to eq(@folder.entity_id)
  end
end

Then('the documents should have the same access rights') do
  Document.where(folder_id: @folder.reload.descendant_ids).each do |doc|
    puts "Checking document #{doc.name} access rights"
    ar = doc.access_rights.find_by(user_id: @user.id)
    ar.should_not be_nil
    expect(ar.entity_id).to eq(@folder.entity_id)
    expect(ar.parent_access_right_id).to eq(@root_folder_ar.id)
  end
end

Then('the user should have the access_rights in their cache') do
  # Verify at the DB level that cascaded document access rights exist for this user.
  # (Cache was removed; documents inherit their folder's AR via replicate_to.)
  Document.where(folder_id: @folder.reload.descendant_ids).each do |doc|
    expect(doc.access_rights.where(user_id: @user.id).exists?).to be_truthy,
      "expected user to have an access right for document #{doc.name} but none found"
  end
end

Then('folder {string} should still have the independent access_right') do |folder_name|
  folder = Folder.find_by!(name: folder_name, entity: @folder.entity)
  folder.access_rights.where(id: @independent_ar.id).should be_present
end

Then('folder {string} should not have the same user independent access_right') do |folder_names|
  folder_names.split("/").each do |name|
    folder = Folder.find_by!(name: name, entity: @folder.entity)
    # The cascading one is deleted by destroyer, but the independent one should also be deleted by the Job
    # because user_id matches.
    folder.access_rights.where(user_id: @user.id).should_not be_present
  end
end

When('the root folder access right is deleted') do
  @folder.access_rights.destroy_all
end

Then('the child folders access_rights should be deleted') do
  @folder.reload.descendants.each do |folder|
    puts "Checking post delete folder #{folder.name} access rights"
    expect(folder.access_rights.where(user_id: @user.id).length).to eq(0)
  end

  # Trigger the background job manually to simulate cascading deletion
  AccessRightsDeletedJob.perform_now(@folder.id, @folder.class.name, @root_folder_ar.id)
end

Then('the documents access_rights should be deleted') do
  Document.where(folder_id: @folder.reload.descendant_ids).each do |doc|
    puts "Checking post delete document #{doc.name} access rights"
    expect(doc.access_rights.where(user_id: @user.id).length).to eq(0)
  end

  # Ensure that when the parent is deleted, no access rights remain with parent_id set
  expect(AccessRight.where(parent_access_right_id: @root_folder_ar.id).length).to eq(0)
end

Then('the user should have no cascading access_rights in their cache') do
  # Verify at the DB level that no cascaded document access rights remain for this user.
  # (Cache was removed; AccessRightsDeletedJob handles cascade deletion.)
  Document.where(folder_id: @folder.reload.descendant_ids).each do |doc|
    expect(doc.access_rights.where(user_id: @user.id).exists?).to be_falsey,
      "expected user to have no access right for document #{doc.name} but one was found"
  end
end

Then("I update the folder's name") do
  folder_to_update = Folder.find_by_name("B")
  visit edit_folder_path(folder_to_update)
  #sleep(0.2)
  # field should be disabled
  expect(page).to have_field('folder_name', disabled: true)
  expect(page).to have_field('folder_parent_id', disabled: true)
  #sleep(2)
end

Then('I children folder path should be updated') do
  folder = Folder.find_by_name("B - Updated")
  folder.descendants.each do |descendant|
    expect(descendant.full_path).to include(folder.full_path)
  end
end

Then('an document folder should be present') do
  expect(@deal.document_folder).to(be_present)
end

Then('I edit the name of the deal') do
  visit edit_deal_path(@deal)
  #sleep(0.2)
  fill_in 'deal_name', with: 'Series B'
  click_on 'Save'
  expect(page).to have_content("successfull")
  #sleep(0.1)
end

Then('Path of folder and children should change') do
  expect(@deal.reload.document_folder.full_path).to(eq("/Deals/#{@deal.name}"))
  expect(@deal.document_folder.children.first.full_path).to(eq("/Deals/#{@deal.name}/Overview"))
end

Then('I mock the folder path to be wrong') do
  @deal.document_folder.update_columns(name: "Wrong name")
  @deal.document_folder.update_columns(full_path: "Wrong path")
end

Then('UpdateDocumentFolderPathJob job is triggered') do
  UpdateDocumentFolderPathJob.perform_now(@deal.class.name, @deal.id)
end
