# One verified capture request from another system, already parsed by its connector (slack-capture
# card ①). Nothing in it is trusted beyond the connector's signature check: the connection, the user
# and the owner are all resolved again on every request.
#   action — :help, :usage, :prepare, :search, :switch_kind (the form's "Save as" changed) or :save
#   attrs  — kind fields: text, on (Date), due (Date), assignee_external_id, assignee_name,
#            title, start_time / end_time (Time), all_day
#   source — the source item's id ("C0FUND/1732086000.123456"); context — poster, place, permalink
#   entity_id, app_account_key — slack-firm-owned-app ④: the firm whose own app's address and secret the request
#            came through, and the workspace that app is fixed to (nil for a request without an address)
InboundRequest = Data.define(:provider_key, :account_key, :simulated, :external_user_id, :action, :kind, :query,
                             :owner_id, :owner_name, :attrs, :source, :context, :raw, :entity_id, :app_account_key) do
  def self.build(**fields)
    defaults = { simulated: false, kind: "note", query: nil, owner_id: nil, owner_name: nil, attrs: {}, source: nil,
                 context: {}, raw: {}, entity_id: nil, app_account_key: nil }
    new(**defaults, **fields)
  end

  def with_attrs(more) = with(attrs: attrs.merge(more))
end
