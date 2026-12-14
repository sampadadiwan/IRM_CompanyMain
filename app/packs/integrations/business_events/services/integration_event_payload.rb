# The payload stored on every delivery of one event (integration-connections card ④). It has no
# investor fields at all (E30): a connector that needs investor data loads it itself (D14).
module IntegrationEventPayload
  module_function

  def build(key, record, at: Time.current)
    fund = record.fund
    base = { "event" => key, "occurred_at" => at.iso8601, "entity_id" => record.entity_id,
             "fund" => { "id" => fund.id, "name" => fund.name, "currency" => fund.currency },
             "trigger" => { "type" => record.class.name, "id" => record.id } }
    base.merge(send(:"#{key.tr('.', '_')}", record))
  end

  def capital_call_approved(call)
    { "subject" => subject(call, call.name), "url" => url(call.entity, :capital_call_path, call),
      "figures" => { "call_amount_cents" => call.call_amount_cents.to_s, "due_date" => call.due_date&.iso8601 } }
  end

  # The call, not the investor (E30); two counts on the capital_call_id index, once per event
  def capital_remittance_paid(remittance)
    call = remittance.capital_call
    remittances = CapitalRemittance.where(capital_call_id: call.id)
    { "subject" => subject(call, call.name), "url" => url(call.entity, :capital_call_path, call),
      "figures" => { "paid_count" => remittances.where(status: "Paid").count, "total_count" => remittances.count } }
  end

  def capital_distribution_approved(distribution)
    { "subject" => subject(distribution, distribution.title), "url" => url(distribution.entity, :capital_distribution_path, distribution),
      "figures" => { "gross_amount_cents" => distribution.gross_amount_cents.to_s } }
  end

  def subject(record, name)
    { "type" => record.class.name, "id" => record.id, "name" => name.to_s }
  end

  # The firm's own site when it has a safe sub-domain (never a raw value), else the region's base URL
  def url(entity, helper, record)
    base = ENV.fetch("BASE_URL", "http://localhost:3000").chomp("/")
    sub = entity.safe_sub_domain
    domain = ENV.fetch("BASE_DOMAIN", nil) # may carry a port (dev: localhost:3001)
    base = "#{URI.parse(base).scheme}://#{sub}.#{domain}" if sub.present? && domain.present?
    "#{base}#{Rails.application.routes.url_helpers.public_send(helper, record)}"
  end
end
