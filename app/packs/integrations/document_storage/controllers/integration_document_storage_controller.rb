# The Storage tab of a document storage connection (document-storage-sync ②): the folder CapHive copies into
# (browsed in the firm's own storage after sign-in), the document kinds it copies, and how far copying has got.
# The firm's company admins only (IntegrationConnectionPolicy#storage? / #configure_storage?); every lookup is
# within the admin's own firm (policy_scope). Worked examples H2, H3, E1, X1, X2, X5.
class IntegrationDocumentStorageController < ApplicationController
  include IntegrationStreamAlerts

  FRAME = "integration_connection_storage".freeze
  BROWSER = "integration_document_storage_browser".freeze
  TRAIL_MAX = 12

  before_action :set_connection
  after_action :verify_authorized

  # GET …/storage — the tab (lazy frame)
  def show
    authorize @connection, :storage?
    render_tab
  end

  # GET …/storage/browse?location_id=&folder_id=&trail= — the locations, or one folder's subfolders (frame).
  # Reads the firm's storage, and a renewed session is saved, so it runs on the primary (a GET is read-only).
  def browse
    authorize @connection, :configure_storage?
    @trail = trail_param
    @location_id = params[:location_id].to_s.first(255).presence
    @location_name = params[:location_name].to_s.first(255)
    ActiveRecord::Base.connected_to(role: :writing) do
      client = @connection.connector.storage_client(@connection, { "location_id" => @location_id })
      if @location_id
        @folder_id = params[:folder_id].to_s.first(255).presence || top_of(@location_id)
        @folders = client.folders(@location_id, @folder_id)
      else
        @locations = client.locations
      end
    end
    render partial: "integration_document_storage/browser", locals: browser_locals
  rescue IntegrationProvider::Error => e
    handle_vendor_error(e)
    render partial: "integration_document_storage/browser", locals: browser_locals.merge(error: e.plain || "#{@connection.provider_label} didn't answer")
  end

  # POST …/storage/root — H2: use the folder; it is looked up again so only a real folder is kept
  def root
    authorize @connection, :configure_storage?
    location_id = params[:location_id].to_s.first(255)
    folder_id = params[:folder_id].to_s.first(255)
    client = @connection.connector.storage_client(@connection, { "location_id" => location_id })
    name = client.folder_name(location_id, folder_id) if location_id.present? && folder_id.present?
    return respond_tab("That folder no longer exists in #{@connection.provider_label}. Choose another.", level: :alert) if name.nil?

    path = ([params[:location_name].to_s.first(120)] + trail_param.pluck("name")).compact_blank.join(" / ")
    DocumentStorageSettings.set_root!(@connection, location_id:, location_name: params[:location_name], folder_id:, path:)
    respond_tab("CapHive copies documents into #{path}. Click #{@connection.connector.sync_now_label} to copy the documents you already have.")
  rescue IntegrationProvider::Error => e
    handle_vendor_error(e)
    respond_tab(e.plain || "#{@connection.provider_label} didn't answer. Try again.", level: :alert)
  end

  # PATCH …/storage/kinds — H3, E1: which kinds are copied from now on (already copied ones stay)
  def kinds
    authorize @connection, :configure_storage?
    keys = Array(params[:kinds]).map(&:to_s) & DocumentStorageKinds.keys
    DocumentStorageSettings.set_kinds!(@connection, keys)
    labels = DocumentStorageKinds::ALL.select { |k| keys.include?(k.key) }.map { |k| k.label.downcase }
    respond_tab(labels.any? ? "CapHive copies #{labels.to_sentence}." : "Nothing is copied until you switch a kind on.")
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  # A location's top folder: SharePoint's library root, a Drive's own id, Box's All Files
  def top_of(location_id)
    case @connection.provider
    when "sharepoint" then "root"
    else location_id
    end
  end

  # [{ "id", "name" }] — the folders opened on the way down, for the path shown and saved
  def trail_param
    raw = JSON.parse(params[:trail].to_s.presence || "[]")
    Array(raw).first(TRAIL_MAX).filter_map do |step|
      next unless step.is_a?(Hash)

      { "id" => step["id"].to_s.first(255), "name" => step["name"].to_s.first(120) }
    end
  rescue JSON::ParserError
    []
  end

  def browser_locals
    { connection: @connection, locations: @locations, folders: @folders, location_id: @location_id, location_name: @location_name,
      folder_id: @folder_id, trail: @trail || [], error: nil }
  end

  # A refusal while browsing means the same as in a delivery: the connection needs reconnecting (X2)
  def handle_vendor_error(error)
    return unless error.is_a?(IntegrationProvider::Refused)

    ActiveRecord::Base.connected_to(role: :writing) { @connection.mark_needs_reconnect!("#{@connection.provider_label} refused CapHive's access") }
  end

  def tab_locals
    { connection: @connection.reload, conn_policy: policy(@connection), progress: DocumentStorageProgress.new(@connection) }
  end

  def render_tab
    render partial: "integration_document_storage/storage", locals: tab_locals
  end

  def respond_tab(message, level: :notice)
    respond_to do |format|
      format.turbo_stream { render_streams(turbo_stream.replace(FRAME, partial: "integration_document_storage/storage", locals: tab_locals), message, level) }
      format.html { redirect_to integration_connection_path(@connection, tab: "storage"), level => message }
    end
  end
end
