# frozen_string_literal: true

# Document storage sync — SharePoint / OneDrive, Google Drive, Box (openspec/changes/document-storage-sync/
# business-rules.md). One set of steps for the three: {storage} is the connector's label, STORAGE_SPECS says where
# each simulated system's "investor folder" is. Reused: integrations_steps.rb (integration_entity, rack_browser,
# alerts_for, set_entity_flag), integrations_showcase_steps.rb ("the showcase is prepared"),
# integrations_salesforce_steps.rb / ShowcaseSlackEvents (a call with a remittance per LP),
# integrations_crm_steps.rb (crm_post, crm_other_session).

ParameterType(name: "storage", regexp: /SharePoint|Google Drive|Box/, transformer: ->(label) { label })

module IntegrationsDocumentStorageSteps
  STORAGE_SPECS = {
    "SharePoint" => { key: "sharepoint", location: "b!SIMfundops00000000000000000000000", location_name: "Fund Operations / Documents",
                      folder: "01SIMINVESTORDOCS000000000000000AA", folder_name: "Investor Documents", client: "SharepointClient",
                      readme: "Read me.docx", session_url: "%simulated.sharepoint.com%" },
    "Google Drive" => { key: "google_drive", location: "0ASIMfundops0000000000Uk9PVA", location_name: "Fund Operations (shared drive)",
                        folder: "1SIMinvestordocs000000000000000000", folder_name: "Investor Documents", client: "GoogleDriveClient",
                        readme: "Read me", session_url: "%upload_id=%" },
    "Box" => { key: "box", location: "0", location_name: "All Files", folder: "190000000001", folder_name: "Investor Relations",
               client: "BoxClient", readme: "Read me.txt", session_url: "%/files/upload_sessions/%" }
  }.freeze
  SAMPLE = Rails.public_path.join('sample_uploads/SignedDoc.pdf')
  OTHER_SAMPLE = Rails.public_path.join('sample_uploads/rta_statement_fund11_demo.pdf')

  def storage_spec(label) = STORAGE_SPECS.fetch(label)

  def storage_connection(label)
    @storage_connections ||= {}
    @storage_connections.fetch(label).reload
  end

  def storage_records(label, type) = storage_connection(label).integration_simulated_records.live.of_type(type)
  def storage_drive(label) = DocumentStorageSimulatedDrive.new(storage_connection(label))
  def storage_files(label, name) = storage_records(label, "files").select { |f| f.fields["name"] == name }
  def storage_deliveries(label) = storage_connection(label).integration_sync_runs.where(kind: "event_delivery").order(:id)
  def storage_passes(label) = storage_connection(label).integration_sync_runs.where(kind: "pass").order(:id)

  def storage_file!(label, name)
    files = storage_files(label, name)
    expect(files.size).to eq(1), "expected one #{name} in #{label}, found #{files.size}: #{storage_records(label, 'files').map { |f| f.fields['name'] }}"
    files.first
  end

  def showcase_commitment(investor_name)
    fund = IntegrationShowcase.find_by!(entity_id: integration_entity.id).fund
    CapitalCommitment.joins(:investor).find_by!(fund_id: fund.id, investors: { investor_name: })
  end

  def upload_document(owner, name, path: SAMPLE, **attrs)
    Document.create!(entity: integration_entity, owner:, name:, file: File.open(path), user: @user, **attrs)
  end

  def connect_storage(label)
    @storage_connections ||= {}
    @storage_connections[label] = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @user)
                                                       .connect(storage_spec(label)[:key], integration_entity.id).connection
  end

  def storage_root!(label)
    spec = storage_spec(label)
    DocumentStorageSettings.set_root!(storage_connection(label), location_id: spec[:location], location_name: spec[:location_name],
                                                                 folder_id: spec[:folder], path: "#{spec[:location_name]} / #{spec[:folder_name]}")
  end
end
World(IntegrationsDocumentStorageSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("my entity has a simulated {storage} connection") do |label|
  connect_storage(label)
end

Given("my entity has a simulated {storage} connection copying into its investor folder") do |label|
  connect_storage(label)
  storage_root!(label)
end

Given("the {storage} connection copies {string} too") do |label, kind|
  connection = storage_connection(label)
  DocumentStorageSettings.set_kinds!(connection, DocumentStorageSettings.kinds(connection) + [kind])
end

Given("{storage} accepts at most {int} bytes in one request, then chunks of {int} bytes") do |label, simple, chunk|
  klass = storage_spec(label)[:client].constantize
  klass.simple_upload_max = simple
  klass.chunk_size = chunk
end

Given("the simulated {storage} answers {string} on the next call") do |label, kind|
  IntegrationSimulatorFault.set!(storage_connection(label), kind:, scope: "next")
end

Given("the simulated {storage} answers {string} on every call") do |label, kind|
  IntegrationSimulatorFault.set!(storage_connection(label), kind:, scope: "every")
end

Given("someone already keeps a file {string} in {storage} under {string}") do |name, label, investor|
  # The folder CapHive would use, made by hand in storage, holding a file CapHive didn't put there
  drive = storage_drive(label)
  spec = storage_spec(label)
  parent = spec[:folder]
  fund = IntegrationShowcase.find_by!(entity_id: integration_entity.id).fund.name
  extra = label == "SharePoint" ? { "drive_id" => spec[:location] } : {}
  [fund, investor, "Agreements"].each do |folder|
    parent = (drive.child("folders", parent, folder) || drive.create_folder(parent, folder, extra)).external_id
  end
  drive.create_file(parent, name, "not CapHive's", "application/pdf", extra)
end

Given("the {storage} access token has expired") do |label|
  connection = storage_connection(label)
  connection.update!(settings: connection.settings_hash.merge("simulated_expired_token" => connection.credentials_hash["access_token"]))
end

# ── CapHive documents ─────────────────────────────────────────────────────────────────────────────

When("an agreement {string} is uploaded for {string}") do |name, investor|
  @document = upload_document(showcase_commitment(investor), name)
end

Given("{int} agreements are already uploaded for Showcase LPs") do |count|
  # Before any storage connection, or with the connection not yet set up: nothing is copied by the events
  (1..count).each { |i| upload_document(showcase_commitment(format("Showcase LP %02d", i)), "Agreement #{i}") }
end

When("a call notice for {string} is generated") do |investor|
  showcase = IntegrationShowcase.find_by!(entity_id: integration_entity.id)
  @sf_call ||= ShowcaseSlackEvents.create_call!(showcase, @user, approved: true).tap { |call| ShowcaseSlackEvents.create_remittances!(call) }
  remittance = CapitalRemittance.where(capital_call_id: @sf_call.id).find_by!(investor_name: investor)
  remittance.update_columns(folio_id: remittance.capital_commitment.folio_id) if remittance.folio_id.blank? # the showcase's quick remittances have none
  @document = upload_document(remittance, "Call notice - #{investor}", owner_tag: "Generated", approved: false)
end

When("the call notice is approved") do
  @document.reload.update!(approved: true, approved_by: @user)
end

When("the call notice is approved without callbacks") do
  @document.update_columns(approved: true, updated_at: Time.current)
end

When("a KYC document {string} is uploaded for {string}") do |name, investor|
  kyc = InvestorKyc.where(entity_id: integration_entity.id).joins(:investor).find_by!(investors: { investor_name: investor })
  @document = upload_document(kyc, name)
end

When("its file is replaced in CapHive") do
  @document.reload.update!(file: File.open(IntegrationsDocumentStorageSteps::OTHER_SAMPLE))
end

When("it is deleted in CapHive") do
  @document.reload.destroy
end

When("the {storage} delivery of it is sent again") do |label|
  run = IntegrationSyncRun.create!(entity_id: integration_entity.id, integration_connection: storage_connection(label), kind: "event_delivery",
                                   trigger: "manual", event_name: "document.ready", subject: @document, status: "queued", queued_at: Time.current,
                                   payload: {})
  IntegrationDeliveryJob.perform_now(run.id)
end

When("its copy is deleted in {storage}") do |label|
  link = DocumentStorageSync.link_for(storage_connection(label), @document)
  storage_records(label, "files").find_by!(external_id: link.external_id).update!(deleted_at: Time.current)
end

# ── Connection page ───────────────────────────────────────────────────────────────────────────────

When("I click {string} on the {storage} connection") do |button, label|
  visit integration_connection_path(storage_connection(label))
  click_button button
end

When(/^a (SharePoint|Google Drive|Box) catch-up pass runs$/) do |label|
  IntegrationPassJob.perform_now(storage_connection(label).id, "schedule", nil)
end

When("I open the Storage tab of the {storage} connection") do |label|
  visit integration_connection_storage_path(storage_connection(label))
end

When("I choose {string} in {string} on the {storage} Storage tab") do |folder, location, label|
  visit browse_integration_connection_storage_path(storage_connection(label))
  click_link location
  click_link folder
  click_button "Use #{folder}"
end

When("I switch off every kind but {string} on the {storage} Storage tab") do |kind_label, label|
  visit integration_connection_storage_path(storage_connection(label))
  DocumentStorageKinds::ALL.each { |kind| kind.label == kind_label ? check("document_storage_kind_#{kind.key}") : uncheck("document_storage_kind_#{kind.key}") }
  click_button "Save"
end

When("I try to use a {storage} folder that doesn't exist") do |label|
  rack_browser.post root_integration_connection_storage_path(storage_connection(label)),
                    location_id: storage_spec(label)[:location], location_name: "Anything", folder_id: "999999999990", trail: "[]"
  @response_location = rack_browser.last_response.headers["Location"]
  visit @response_location if @response_location
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("the {storage} Storage tab says {string}") do |label, text|
  visit integration_connection_storage_path(storage_connection(label))
  expect(page).to have_content(text)
end

Then("the {storage} connection copies into {string}") do |label, path|
  expect(DocumentStorageSettings.root_path(storage_connection(label))).to eq(path)
end

Then("the {storage} connection copies only {string}") do |label, kind|
  expect(DocumentStorageSettings.kinds(storage_connection(label))).to eq([kind])
end

Then("{storage} holds {string} in {string}") do |label, name, path|
  file = storage_file!(label, name)
  expect(storage_drive(label).path(file.fields["parent_id"])).to eq(path)
end

Then("{storage} holds {int} file(s) named {string}") do |label, count, name|
  expect(storage_files(label, name).size).to eq(count)
end

Then("{storage} holds no file named {string}") do |label, name|
  expect(storage_files(label, name)).to be_empty
end

Then("{storage}'s {string} is at version {int} with the replaced file's size") do |label, name, version|
  file = storage_file!(label, name)
  expect([file.fields["version"].to_i, file.fields["size"].to_i]).to eq([version, File.size(IntegrationsDocumentStorageSteps::OTHER_SAMPLE)])
end

Then("the copy is named after the document's id in {storage}") do |label|
  base = @document.name
  storage_file!(label, "#{base} (#{@document.id}).pdf")
end

Then("{storage}'s {string} has the uploaded file's size") do |label, name|
  expect(storage_file!(label, name).fields["size"].to_i).to eq(File.size(IntegrationsDocumentStorageSteps::SAMPLE))
end

Then("{storage}'s {string} has the uploaded file's SHA-256") do |label, name|
  expect(storage_file!(label, name).fields["sha256"]).to eq(Digest::SHA256.file(IntegrationsDocumentStorageSteps::SAMPLE).hexdigest)
end

Then("the newest {storage} copy is {string} with detail {string}") do |label, result, detail|
  run = storage_deliveries(label).last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end

Then("the newest {storage} copy is {string} with detail starting {string}") do |label, result, detail|
  run = storage_deliveries(label).last
  expect(run.display_status).to eq(result)
  expect(run.error_message.to_s).to start_with(detail)
end

Then("the newest {storage} copy is {string} after {int} attempts") do |label, result, attempts|
  run = storage_deliveries(label).last
  expect([run.display_status, run.attempts]).to eq([result, attempts])
end

Then("the newest {storage} copy is the event {string}") do |label, event|
  expect(storage_deliveries(label).last.display_event).to eq(event)
end

Then("there is no {storage} copy") do |label|
  expect(storage_deliveries(label)).to be_none
end

Then("the newest {storage} pass is {string} with {int} queued and detail {string}") do |label, result, queued, detail|
  run = storage_passes(label).last
  expect([run.display_status, run.written_count, run.error_message]).to eq([result, queued, detail])
end

Then("{int} {storage} copies are {string}") do |count, label, result|
  expect(storage_deliveries(label).count { |run| run.display_status == result }).to eq(count)
end

Then("{storage} received an upload session in {int} chunks") do |label, chunks|
  calls = storage_connection(label).integration_simulated_api_calls.where(http_method: "PUT").where("url LIKE ?", storage_spec(label)[:session_url])
  expect(calls.count).to eq(chunks)
end

Then("the {storage} connection is {string} with {int} alert to Meera") do |label, status, count|
  connection = storage_connection(label)
  expect(connection.status).to eq(status)
  expect(alerts_for(connection, status).size).to eq(count)
end

Then("the {storage} connection is {string}") do |label, status|
  expect(storage_connection(label).status).to eq(status)
end

Then("the {storage} console's folder tree shows {string}") do |label, name|
  visit integration_simulator_console_records_path(storage_connection(label), record_type: "folders")
  expect(page).to have_css("#document_storage_tree", text: name)
end

Then("the {storage} Storage tab shows {int} copied and {int} waiting") do |label, copied, waiting|
  visit integration_connection_storage_path(storage_connection(label))
  expect(find("#document_storage_copied").text).to eq(copied.to_s)
  expect(find("#document_storage_waiting").text).to eq(waiting.to_s)
end

# ── Sign-in against the vendors' real hosts (stubbed) ───────────────────────────────────────────

module DocumentStorageSignInSteps
  def stub_storage_grant(label, account_id)
    case label
    when "SharePoint"
      stub_request(:post, "https://login.microsoftonline.com/organizations/oauth2/v2.0/token")
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { access_token: "ms-at-#{account_id}", refresh_token: "ms-rt", scope: "Files.ReadWrite.All Sites.ReadWrite.All" }.to_json)
      stub_request(:get, %r{\Ahttps://graph\.microsoft\.com/v1\.0/me}).to_return(
        status: 200, headers: { "Content-Type" => "application/json" },
        body: { id: account_id, displayName: "Meera", userPrincipalName: "meera@alpha.example.com" }.to_json
      )
    when "Google Drive"
      stub_request(:post, "https://oauth2.googleapis.com/token")
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { access_token: "ya29-#{account_id}", refresh_token: "1//rt", scope: GoogleDriveProvider::SCOPES }.to_json)
      stub_request(:get, %r{\Ahttps://www\.googleapis\.com/drive/v3/about}).to_return(
        status: 200, headers: { "Content-Type" => "application/json" },
        body: { user: { displayName: "Meera", emailAddress: "meera@alpha.example.com", permissionId: account_id } }.to_json
      )
    else
      stub_request(:post, "https://api.box.com/oauth2/token")
        .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { access_token: "box-#{account_id}", refresh_token: "box-rt" }.to_json)
      stub_request(:get, %r{\Ahttps://api\.box\.com/2\.0/users/me}).to_return(
        status: 200, headers: { "Content-Type" => "application/json" }, body: { id: account_id, name: "Meera", login: "meera@alpha.example.com" }.to_json
      )
    end
  end

  def storage_sign_in(label, connection: nil)
    key = IntegrationsDocumentStorageSteps::STORAGE_SPECS.fetch(label)[:key]
    path = "/integrations/#{key}/connect"
    path += "?connection_id=#{connection.id}" if connection
    rack_browser.post path
    @storage_authorize_url = rack_browser.last_response.headers["Location"].to_s
    state = Rack::Utils.parse_query(URI(@storage_authorize_url).query.to_s)["state"]
    visit "/integrations/oauth/#{key}/callback?#{URI.encode_www_form(code: 'storage-code', state:)}"
  end
end
World(DocumentStorageSignInSteps)

When("I connect {storage} as account {string}") do |label, account_id|
  stub_storage_grant(label, account_id)
  storage_sign_in(label)
  @storage_connections ||= {}
  @storage_connections[label] = IntegrationConnection.where(entity_id: integration_entity.id, provider: storage_spec(label)[:key]).order(:id).last
end

Then("I was sent to {string} to sign in") do |host|
  expect(URI(@storage_authorize_url).host).to eq(host)
end

When("I reconnect {storage} signing in as account {string}") do |label, account_id|
  WebMock.reset!
  stub_storage_grant(label, account_id)
  storage_sign_in(label, connection: storage_connection(label))
end

Then("the {storage} connection {string} is connected with no folder chosen") do |label, name|
  connection = storage_connection(label)
  expect([connection.name, connection.status, DocumentStorageSettings.root(connection)]).to eq([name, "connected", nil])
  expect(DocumentStorageSettings.kinds(connection)).to eq(DocumentStorageKinds.defaults)
end

# ── Isolation ─────────────────────────────────────────────────────────────────────────────────────

When(/^(an admin of another firm|an employee of my firm) opens and changes my (SharePoint|Google Drive|Box) Storage tab$/) do |who, label|
  session = who.start_with?("an admin") ? crm_other_session(:company_admin, other_firm: true) : crm_other_session(:employee)
  connection = storage_connection(label)
  @settings_before = connection.settings_hash
  @runs_before = connection.integration_sync_runs.count
  @storage_statuses = [
    crm_post(session, :get, integration_connection_storage_path(connection)).first,
    crm_post(session, :get, browse_integration_connection_storage_path(connection)).first,
    crm_post(session, :post, root_integration_connection_storage_path(connection), location_id: "x", folder_id: "y").first,
    crm_post(session, :patch, kinds_integration_connection_storage_path(connection), kinds: ["kyc"]).first,
    crm_post(session, :post, sync_now_integration_connection_path(connection)).first
  ]
end

Then("every one of those storage requests is refused") do
  expect(@storage_statuses - [302, 403, 404]).to be_empty
end

Then("nothing changed on the {storage} connection") do |label|
  connection = storage_connection(label)
  expect(connection.settings_hash).to eq(@settings_before)
  expect(connection.integration_sync_runs.count).to eq(@runs_before)
end

Given("another firm {string} uploads an agreement {string} for its own investor") do |name, document_name|
  other = FactoryBot.create(:entity, name:, entity_type: "Investment Fund")
  set_entity_flag(other, :enable_integrations)
  other_user = FactoryBot.create(:user, entity: other)
  fund = Fund.create!(entity: other, name: "#{name} Fund", currency: "INR", unit_types: "A", category: "Category II",
                      start_date: Date.new(2026, 1, 1), first_close_date: Date.new(2026, 1, 1), details: "isolation")
  @other_document = Document.create!(entity: other, owner: fund, name: document_name, file: File.open(IntegrationsDocumentStorageSteps::SAMPLE),
                                     user: other_user)
end

When("an Activity entry of my {storage} connection names the other firm's document") do |label|
  run = IntegrationSyncRun.create!(entity_id: integration_entity.id, integration_connection: storage_connection(label), kind: "event_delivery",
                                   trigger: "manual", event_name: "document.ready", subject_type: "Document", subject_id: @other_document.id,
                                   status: "queued", queued_at: Time.current, payload: {})
  IntegrationDeliveryJob.perform_now(run.id)
end

Given("the {storage} connection is marked as needing reconnecting") do |label|
  storage_connection(label).mark_needs_reconnect!("refused")
  @storage_credentials_before = storage_connection(label).credentials
end

When("a request with an unknown token reaches each simulated storage system") do
  connection = storage_connection("Box")
  @unknown_token_statuses = {
    "sharepoint" => "https://graph.microsoft.com/v1.0/me", "google_drive" => "https://www.googleapis.com/drive/v3/about",
    "box" => "https://api.box.com/2.0/users/me"
  }.map do |key, url|
    http = IntegrationMockTransport.connection_for(provider_key: key, connection:)
    http.get(url, nil, "Authorization" => "Bearer forged-token").status
  end
end

Then("each answers 401 and no request left CapHive") do
  expect(@unknown_token_statuses).to eq([401, 401, 401])
  expect(a_request(:any, //)).not_to have_been_made
end

Then("my entity has {int} {storage} connection(s)") do |count, label|
  expect(IntegrationConnection.where(entity_id: integration_entity.id, provider: storage_spec(label)[:key]).not_disconnected.count).to eq(count)
end

Then("step {int} of {string} shows {string} in the vendor column") do |number, key, text|
  result = latest_run(key).results[number - 1]
  expect(result["ok"]).to be(true)
  expect(result["vendor"]).to include(text)
  scenarios_page
  within("#showcase_steps_#{key}") { expect(page).to have_text(text) }
end

Given("the {storage} investor folder is deleted in {storage}") do |label, _same|
  storage_records(label, "folders").find_by!(external_id: storage_spec(label)[:folder]).update!(deleted_at: Time.current)
end

Then("the newest {storage} pass is {string} with detail {string}") do |label, result, detail|
  run = storage_passes(label).last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end
