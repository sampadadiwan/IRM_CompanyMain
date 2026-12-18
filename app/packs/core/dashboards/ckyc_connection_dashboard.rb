require "administrate/base_dashboard"

# Admin › CKYC connections. The signing key and the API secret are write-only: the form never shows them
# back and a blank value keeps the saved one. CERSAI's consumer secret has no field here at all.
class CkycConnectionDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    entity: Field::BelongsTo,
    environment: LabelledSelectField.with_options(collection: CkycConnection::ENVIRONMENT_LABELS.invert.to_a),
    re_id: Field::String,
    branch_code: Field::String,
    region_code: Field::String,
    service_url: Field::String,
    api_client_id: Field::String,
    api_client_secret: WriteOnlySecretField,
    signing_private_key: WriteOnlyPemField,
    server_ip: ServerIpField.with_options(hint: "The private IP of this client's CKYC server, like 10.0.1.111. Not the Elastic IP the client whitelists."),
    status: LabelledSelectField.with_options(collection: CkycConnection::STATUS_LABELS.invert.to_a),
    last_tested_at: Field::DateTime,
    last_test_message: Field::String,
    encryption_cert_pem: Field::Text,
    signing_cert_pem: Field::Text,
    mtls_cert_pem: Field::Text,
    encryption_cert_expires_on: Field::Date,
    signing_cert_expires_on: Field::Date,
    mtls_cert_expires_on: Field::Date,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[entity environment status last_tested_at service_url].freeze

  SHOW_PAGE_ATTRIBUTES = %i[
    entity environment server_ip signing_private_key re_id branch_code region_code service_url api_client_id api_client_secret
    status last_tested_at last_test_message created_at updated_at
  ].freeze

  FORM_ATTRIBUTES = %i[
    entity environment server_ip signing_private_key signing_cert_pem re_id branch_code region_code service_url
    api_client_id api_client_secret encryption_cert_pem mtls_cert_pem
  ].freeze

  COLLECTION_FILTERS = {}.freeze

  # Nothing reads these, on either CKYC version
  UNUSED_ATTRIBUTES = %i[re_id region_code].freeze
  # The fund's hosted Digio service, which only CKYC 2.0 calls
  V2_ATTRIBUTES = %i[branch_code service_url api_client_id api_client_secret].freeze
  # The fund's own server, which only direct CKYC goes through
  DIRECT_ATTRIBUTES = %i[server_ip].freeze

  # Only the fields and certificates the stack's CKYC version uses (CkycConnection.used_certificates)
  def form_attributes(action = nil)
    unused = (CkycConnection::CERTIFICATES - CkycConnection.used_certificates).map { |name| :"#{name}_cert_pem" }
    super - unused - hidden_attributes
  end

  def show_page_attributes
    super - hidden_attributes
  end

  def collection_attributes
    super - hidden_attributes
  end

  # "CKYC connection(s)" in titles, buttons and flashes (the default would be "Ckyc Connections")
  def resource_name(opts)
    opts[:count] == 1 ? "CKYC connection" : "CKYC connections"
  end

  def display_resource(connection)
    connection.to_s
  end

  private

  def hidden_attributes
    UNUSED_ATTRIBUTES + (Ckyc.v2? ? DIRECT_ATTRIBUTES : V2_ATTRIBUTES)
  end
end
