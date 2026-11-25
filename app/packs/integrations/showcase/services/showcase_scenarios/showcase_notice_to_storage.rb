# Base for "Call notice → document storage" on SharePoint, Google Drive and Box (document-storage-sync ⑨, H11): a
# capital call notice is generated for Showcase LP 01 and approved; it lands in the firm's simulated storage under
# <folder>/Showcase Fund I/Showcase LP 01/Capital call notices; replacing it makes version 2 of the same file.
# The document event, delivery job, connector and client run for real; only the storage system is simulated.
# The simulated connection is made by the first step when the showcase doesn't have one yet (no Prepare again).
class ShowcaseNoticeToStorage < IntegrationShowcaseScenario
  SAMPLE = Rails.public_path.join("sample_uploads/SignedDoc.pdf")
  REPLACEMENT = Rails.public_path.join("sample_uploads/rta_statement_fund11_demo.pdf")
  LP = "Showcase LP 01".freeze

  class << self
    attr_reader :storage_key

    def storage(key, vendor)
      @storage_key = key
      step "Connect a simulated #{vendor} and choose its investor folder", side: "caphive", method_name: :connect
      step "Generate a capital call notice for #{LP}", side: "caphive", method_name: :generate_notice
      step "Approve the notice", side: "caphive", method_name: :approve_notice
      step "The delivery job copies it", side: "caphive", method_name: :deliver
      step "#{vendor} holds it under the fund and the investor", side: "vendor", method_name: :file_arrives
      step "Replace the notice in CapHive", side: "caphive", method_name: :replace_notice
      step "#{vendor} keeps one file, now version 2", side: "vendor", method_name: :new_version
    end
  end

  def connect
    connection = storage_connection || create_connection
    ensure_root(connection)
    Result.of(caphive: "#{connection.name} · copies into #{DocumentStorageSettings.root_path(connection)}",
              links: [{ "label" => "Storage tab", "path" => url_helpers.integration_connection_path(connection, tab: "storage") }])
  end

  def generate_notice
    call = ShowcaseSlackEvents.create_call!(showcase, user, approved: true)
    ShowcaseSlackEvents.create_remittances!(call)
    remittance = CapitalRemittance.where(capital_call_id: call.id).find_by!(investor_name: LP)
    remittance.update_columns(folio_id: remittance.capital_commitment.folio_id) if remittance.folio_id.blank?
    document = Document.create!(entity:, owner: remittance, name: "#{call.name} notice - #{LP}", file: File.open(SAMPLE), user:,
                                owner_tag: "Generated", approved: false)
    ctx["document_id"] = document.id
    queued = storage_connection.integration_sync_runs.exists?(subject: document)
    check!(!queued, expected: "nothing copied before approval", got: "an Activity entry")
    Result.of(caphive: "#{document.name} · waiting for approval · nothing copied yet",
              links: [{ "label" => "Open call", "path" => url_helpers.capital_call_path(call) }])
  end

  def approve_notice
    document.update!(approved: true, approved_by: user)
    run = storage_connection.integration_sync_runs.where(subject: document, event_name: IntegrationDocumentEvents::READY).last
    check!(run.present?, expected: "one Activity entry for Document ready", got: "none")
    ctx["run_id"] = run.id
    Result.of(caphive: "Approved · Activity: Document ready, #{run.display_status}",
              links: [{ "label" => "Activity", "path" => url_helpers.integration_connection_path(storage_connection, tab: "activity") }])
  end

  def deliver = ShowcaseSlackEvents.deliver!(storage_connection, ctx["run_id"], self)

  def file_arrives
    file = copied_file
    path = DocumentStorageSimulatedDrive.new(storage_connection).path(file&.fields&.dig("parent_id"))
    check!(file.present? && path.end_with?("Showcase Fund I / #{LP} / Capital call notices"),
           expected: "the notice in … / Showcase Fund I / #{LP} / Capital call notices", got: file ? path : "no file")
    Result.of(vendor: "#{path} / #{file.fields['name']} · #{ActiveSupport::NumberHelper.number_to_human_size(file.fields['size'].to_i)}",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(storage_connection, tab: "folders") }])
  end

  def replace_notice
    document.update!(file: File.open(REPLACEMENT))
    run = storage_connection.integration_sync_runs.where(subject: document, event_name: IntegrationDocumentEvents::REPLACED).last
    check!(run.present?, expected: "one Activity entry for Document replaced", got: "none")
    ShowcaseSlackEvents.deliver!(storage_connection, run.id, self)
    Result.of(caphive: "File replaced · Activity: Document replaced, Delivered")
  end

  def new_version
    file = copied_file
    named = storage_connection.integration_simulated_records.live.of_type("files").count { |f| f.fields["name"] == file&.fields&.dig("name") }
    check!(file && file.fields["version"].to_i == 2 && named == 1, expected: "one file at version 2",
                                                                   got: file ? "#{named} file(s), version #{file.fields['version']}" : "no file")
    Result.of(vendor: "#{file.fields['name']} · version 2 · #{ActiveSupport::NumberHelper.number_to_human_size(file.fields['size'].to_i)}")
  end

  private

  def storage_connection
    IntegrationConnection.find_by(id: showcase.data["#{self.class.storage_key}_connection_id"], entity_id: entity.id, status: IntegrationConnection::DELIVERABLE)
  end

  def create_connection
    connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: user).connect(self.class.storage_key, entity.id).connection
    showcase.update!(data: showcase.data.merge("#{self.class.storage_key}_connection_id" => connection.id))
    connection
  end

  # The simulated system's own investor folder (its starting data): the first folder of the first location
  # whose name starts with "Investor"
  def ensure_root(connection)
    return if DocumentStorageSettings.root(connection)

    client = connection.connector.storage_client(connection)
    client.locations.reverse_each do |location|
      top = connection.provider == "sharepoint" ? "root" : location["id"]
      folder = client.folders(location["id"], top).find { |f| f["name"].start_with?("Investor") }
      next unless folder

      return DocumentStorageSettings.set_root!(connection, location_id: location["id"], location_name: location["name"], folder_id: folder["id"],
                                                           path: "#{location['name']} / #{folder['name']}")
    end
    check!(false, expected: "an investor folder in the simulated system", got: "none (Reset it in the console)")
  end

  def document = Document.find_by!(id: ctx["document_id"], entity_id: entity.id)

  def copied_file
    link = DocumentStorageSync.link_for(storage_connection, document)
    link && storage_connection.integration_simulated_records.live.of_type("files").find_by(external_id: link.external_id)
  end
end
