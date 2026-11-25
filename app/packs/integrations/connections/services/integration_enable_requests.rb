# "Ask to enable" for a connector that is off for the firm (openspec/changes/integration-entitlements D3): the
# request is kept on the firm's settings — { key => { "at", "by", "by_name" } } — and emailed to CapHive support,
# who switch it on at /admin/entities. At most one email per connector per week.
module IntegrationEnableRequests
  AGAIN_AFTER = 7.days

  module_function

  # @return [Hash, nil] { at: Time, by_name: String } when asked within the week
  def recent(entity, key)
    request = all(entity)[key.to_s]
    return nil unless request.is_a?(Hash) && request["at"].present?

    at = Time.zone.parse(request["at"].to_s)
    at && at > AGAIN_AFTER.ago ? { at:, by_name: request["by_name"].to_s } : nil
  end

  def all(entity)
    value = entity.entity_setting&.integration_enable_requests
    value.is_a?(Hash) ? value : {}
  end

  def record!(entity, provider, user)
    setting = entity.entity_setting
    setting.update_columns(integration_enable_requests: all(entity).merge(provider.key => { "at" => Time.current.iso8601, "by" => user.id,
                                                                                            "by_name" => user.full_name }))
    IntegrationMailer.with(entity_id: entity.id, user_id: user.id, provider_key: provider.key).enable_request.deliver_later
  end
end
