require "administrate/base_dashboard"

# Admin › KRA connections. The password, API key and encryption key are write-only: the form never shows them
# back and a blank value keeps the saved one. Status and the day's token have no form field (E3).
class KraConnectionDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    entity: Field::BelongsTo,
    environment: LabelledSelectField.with_options(collection: KraConnection::ENVIRONMENT_LABELS.invert.to_a),
    username: Field::String,
    pos_code: Field::String,
    password: WriteOnlySecretField.with_options(hint: "The password of the fund's API user at CVL. Stored encrypted and never shown again."),
    api_key: WriteOnlySecretField.with_options(hint: "The API key CVL issued for this user. Stored encrypted and never shown again."),
    aes_key: WriteOnlySecretField.with_options(hint: "Paste the AES key exactly as CVL sent it. Stored encrypted and never shown again."),
    server_ip: ServerIpField.with_options(hint: "The private IP of this client's server, like 10.0.1.111. The same one as on their CKYC connection."),
    status: LabelledSelectField.with_options(collection: KraConnection::STATUS_LABELS.invert.to_a),
    last_tested_at: Field::DateTime,
    last_test_message: Field::String,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[entity environment status last_tested_at pos_code].freeze

  SHOW_PAGE_ATTRIBUTES = %i[
    entity environment server_ip username pos_code password api_key aes_key status last_tested_at last_test_message
    created_at updated_at
  ].freeze

  FORM_ATTRIBUTES = %i[entity environment server_ip username pos_code password api_key aes_key].freeze

  COLLECTION_FILTERS = {}.freeze

  # "KRA connection(s)" in titles, buttons and flashes (the default would be "Kra Connections")
  def resource_name(opts)
    opts[:count] == 1 ? "KRA connection" : "KRA connections"
  end

  def display_resource(connection)
    connection.to_s
  end
end
