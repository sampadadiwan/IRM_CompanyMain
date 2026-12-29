# frozen_string_literal: true

# Steps for features/ai/jarvis/deleted_documents.feature. Documents are really soft-deleted inside Audited's as_user, so the
# "destroy" audit row (user, IP) is the one production writes; nothing is faked in the audits table.
module JarvisDeletedDocumentsSteps
  DELETED_IP = "10.1.2.3"
  STAFF = { "Arjun" => "Rao", "Priya" => "Nair" }.freeze

  def dd_staff(first)
    @dd_staff ||= {}
    @dd_staff[first] ||= FactoryBot.create(:user, entity: @entity, first_name: first, last_name: STAFF.fetch(first)).tap { |u| u.add_role(:employee) }
  end

  # Folders by path under the firm: "Fund 1 Data Room/Investors"
  def dd_folder(entity, path, private: false)
    @dd_folders ||= {}
    root = entity.root_folder || Folder.create!(entity:, name: "/", folder_type: :system).tap { |r| entity.update_columns(root_folder_id: r.id) }
    path.split("/").each_with_index.inject(root) do |parent, (name, i)|
      key = [entity.id, path.split("/").first(i + 1).join("/")]
      @dd_folders[key] ||= Folder.find_by(entity:, name:, ancestry: parent.child_ancestry) ||
                           Folder.create!(entity:, name:, parent:, folder_type: :regular, private: i == path.split("/").size - 1 && private)
    end
  end

  def dd_document(entity, name, folder, owner)
    doc = Document.new(entity:, name:, folder:, owner:, user: @user)
    doc.file = File.open("public/sample_uploads/GrantLetter.docx")
    doc.save!
    doc
  end

  def dd_delete(record, user, on: nil, ip: DELETED_IP)
    Audited.store[:current_remote_address] = ip
    Audited.audit_class.as_user(user) { record.destroy }
    record.update_columns(deleted_at: Time.zone.parse(on.to_s) + 10.hours) if on
  ensure
    Audited.store.delete(:current_remote_address)
  end

  def dd_call(args)
    JSON.parse(args.gsub("{call}", @dd_call.id.to_s))
  end

  def dd_ask(user, args)
    response = ListDeletedDocumentsTool.call(server_context: { user:, entity: user.entity }, **dd_call(args).symbolize_keys)
    @dd_payload = JSON.parse(response.content.first[:text])
    @dd_rows = @dd_payload.is_a?(Array) ? @dd_payload : []
  end
end

World(JarvisDeletedDocumentsSteps)

Given("Demo Capital has deleted documents:") do |table|
  @fund_one = jarvis_fund("Fund 1")
  @dd_call = jarvis_call(@fund_one, "Call 4")
  @dd_remittance = jarvis_remittance(@fund_one, @dd_call, "Anil Kulkarni", 1000)
  table.hashes.each do |row|
    owner = row["owner"] == "remittance" ? @dd_remittance : @fund_one
    private_folder = row["folder"].include?("Private")
    folder = dd_folder(@entity, row["folder"], private: private_folder)
    doc = dd_document(@entity, row["name"], folder, owner)
    dd_delete(doc, dd_staff(row["deleted by"]), on: row["on"])
  end
  FactoryBot.create(:document, name: "Still Here.pdf", entity: @entity, folder: dd_folder(@entity, "Fund 1 Data Room"), owner: @fund_one, user: @user)
end

Given("{string} has a deleted document {string} deleted by {string}") do |firm, name, person|
  other = jarvis_firm(firm)
  first, last = person.split(" ", 2)
  user = FactoryBot.create(:user, entity: other, first_name: first, last_name: last)
  folder = Folder.create!(entity: other, name: "Their Room", folder_type: :regular)
  doc = Document.new(entity: other, name:, folder:, user:)
  doc.file = File.open("public/sample_uploads/GrantLetter.docx")
  doc.save!
  dd_delete(doc, user)
end

Given("{string} can open the fund's documents but is not a company admin") do |full_name|
  first, last = full_name.split(" ", 2)
  @dd_rahul = FactoryBot.create(:user, entity: @entity, first_name: first, last_name: last)
  @dd_rahul.add_role(:employee)
  # Read access to the fund, which is what makes its documents visible to a non-admin
  AccessRight.create!(owner: @fund_one, entity_id: @entity.id, user_id: @dd_rahul.id, cascade: false)
end

Given("the folder {string} in Demo Capital was deleted by {string}") do |name, first|
  folder = Folder.create!(entity: @entity, name:, folder_type: :regular)
  dd_delete(folder, dd_staff(first))
end

Given("the document {string} in Demo Capital was deleted by a background job") do |name|
  doc = dd_document(@entity, name, dd_folder(@entity, "Fund 1 Data Room"), @fund_one)
  doc.destroy
end

When("I ask for deleted documents with {string}") do |json|
  dd_ask(@user, json)
end

When("I ask for deleted documents in the folder {string}") do |name|
  dd_ask(@user, { folder_id: dd_folder(@entity, name).id }.to_json)
end

When("Rahul asks for deleted documents with {string}") do |json|
  dd_ask(@dd_rahul, json)
end

def dd_names = @dd_rows.pluck("name")

Then("the deleted answer has {int} row(s)") { |count| expect(@dd_rows.size).to eq(count), @dd_payload.inspect }

Then("the deleted answer names {string}") do |names|
  expect(dd_names).to include(*names.split(", ")), @dd_payload.inspect
end

Then("the deleted answer does not name {string}") do |names|
  expect(dd_names).not_to include(*names.split(", "))
end

Then("the deleted row {int} says name {string} and deleted_by {string} and ip_address {string}") do |n, name, by, ip|
  row = @dd_rows[n - 1]
  expect([row["name"], row["deleted_by"], row["ip_address"].to_s]).to eq([name, by, ip])
end

Then("the deleted row {int} is owned by the remittance of {string}") do |n, investor|
  row = @dd_rows[n - 1]
  expect(row["belongs_to"]).to eq("CapitalRemittance")
  expect(row["owner"]).to be_present
  expect(@dd_remittance.investor.investor_name).to eq(investor)
end

Then("the deleted row {int} is in folder {string}") { |n, path| expect(@dd_rows[n - 1]["folder"]).to eq(path) }

Then("the deleted row {int} has deleted_at on {string}") { |n, day| expect(@dd_rows[n - 1]["deleted_at"]).to start_with(day) }

Then("the deleted answer is an error mentioning {string}") { |text| expect(@dd_payload["error"]).to include(text) }

Then("the deleted answer says none match") do
  expect(@dd_payload["total_matching"]).to eq(0)
  expect(@dd_payload["message"]).to include("No deleted")
end

def dd_link = @dd_rows.first&.dig("deleted_list_link") || @dd_payload["deleted_list_link"]

Then("the deleted list link opens the documents screen") { expect(dd_link).to start_with("/documents/show_deleted") }
Then("the deleted list link opens the folders screen") { expect(dd_link).to start_with("/folders/show_deleted") }

Then("the deleted list link carries {string} and {string} and {string}") do |a, b, c|
  decoded = CGI.unescape(dd_link)
  [a, b, c].each { |part| expect(decoded).to include(part) }
end

# The Jarvis steps leave the driver asking for JSON; a screen is HTML
When("I open the deleted list link") do
  page.driver.header("Accept", "text/html")
  visit(dd_link)
end
When("I open the deleted documents screen") do
  page.driver.header("Accept", "text/html")
  visit("/documents/show_deleted")
end

Then("the deleted screen lists {string}") { |name| expect(page).to have_content(name) }
Then("the deleted screen does not list {string}") { |name| expect(page).to have_no_content(name) }
Then("the deleted screen shows {string} as who deleted it") { |who| expect(page).to have_content(who) }

Then("the screen has a Restore link to the documents screen") do
  hrefs = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("a").pluck("href")
  expect(hrefs.grep(%r{\A/documents/show_deleted})).not_to be_empty
end

Then("Jarvis may call {string}") do |name|
  expect(YAML.load_file(Rails.root.join("app/packs/ai/jarvis/config/jarvis_tools.yml"))["tools"]).to include(name)
end

Then("no MCP tool or Jarvis tool restores a deleted document") do
  names = McpToolRegistry.all.map(&:name)
  expect(names.grep(/restore/)).to be_empty
end

Given("Arjun deleted {int} more documents one a day from {string}") do |count, from|
  count.times do |i|
    doc = dd_document(@entity, "Old #{i + 1}.pdf", dd_folder(@entity, "Fund 1 Data Room"), @fund_one)
    dd_delete(doc, dd_staff("Arjun"), on: Date.iso8601(from) + i)
  end
end

Given("the deleted-by search looks at only the latest {int} deletions") do |cap|
  stub_const("DeletionAudit::MAX_FILTER_CANDIDATES", cap)
end

Then("the deleted answer says it searched only the latest {int} and suggests a date range") do |cap|
  row = @dd_rows.first
  expect(row["searched_latest"]).to eq(cap)
  expect(row["note"]).to include("latest #{cap}").and include("deleted_from")
end

Then("the deleted answer has no cap note") { expect(@dd_rows.first).not_to have_key("searched_latest") }

Given("the access check looks at only the latest {int} deleted documents") do |cap|
  stub_const("DeletedDocumentAccess::MAX_CHECKED", cap)
end

Then("the deleted answer says access was checked for the latest {int} and suggests narrowing") do |cap|
  row = @dd_rows.first
  expect(row["access_checked_latest"]).to eq(cap)
  expect(row["note"]).to include("latest #{cap}").and include("narrow by folder or dates")
end
