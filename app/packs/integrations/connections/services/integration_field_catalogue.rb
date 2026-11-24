# The CapHive fields a connection can map, per direction (integration-field-mapping card ①, D2): each field's
# kind (what type of field in the other system can take it) and today's Salesforce field, which the defaults
# reproduce exactly (D3). Transforms: major (amounts in major units), date (ISO), text, fixed (a constant).
module IntegrationFieldCatalogue
  Field = Data.define(:key, :label, :kind, :default)

  OUTBOUND_OBJECT = "CapHive_Commitment__c".freeze
  OUTBOUND_EXTERNAL_ID = "CapHive_Id__c".freeze
  INBOUND_OBJECT = "Opportunity".freeze
  WON_FIELD = "IsWon".freeze
  WON_VALUE = "true".freeze

  # One record per commitment; the defaults are the CapHive commitment object's fields, in today's order
  OUTBOUND = [
    Field.new("account", "Account (matched)", "lookup", "Account__c"),
    Field.new("fund", "Fund", "text", "Fund__c"),
    Field.new("folio", "Folio", "text", "Folio__c"),
    Field.new("currency", "Currency", "text", "Currency__c"),
    Field.new("committed", "Committed", "amount", "Committed__c"),
    Field.new("called", "Called", "amount", "Called__c"),
    Field.new("paid", "Paid", "amount", "Paid__c"),
    Field.new("unfunded", "Unfunded", "amount", "Unfunded__c"),
    Field.new("distributed", "Distributed", "amount", "Distributed__c"),
    Field.new("caphive_url", "Link to CapHive", "text", "CapHive_URL__c"),
    Field.new("investor_name", "Investor name", "text", nil),
    Field.new("commitment_date", "Commitment date", "date", nil),
    Field.new("fixed_1", "Fixed value", "fixed", nil),
    Field.new("fixed_2", "Fixed value (second)", "fixed", nil)
  ].freeze

  # What fills a draft commitment from a won deal; the defaults are today's Opportunity fields. Currency has
  # no default: CurrencyIsoCode only exists in multi-currency orgs, and asking for it elsewhere fails.
  INBOUND = [
    Field.new("name", "Name", "text", "Name"),
    Field.new("account", "Account", "lookup", "AccountId"),
    Field.new("account_name", "Account name", "text", "Account.Name"),
    Field.new("amount", "Amount", "amount", "Amount"),
    Field.new("currency", "Currency", "text", nil),
    Field.new("close_date", "Close date", "date", "CloseDate"),
    Field.new("stage", "Stage", "text", "StageName"),
    Field.new("owner", "Owner", "text", "Owner.Name")
  ].freeze

  TRANSFORMS = { "amount" => "major", "date" => "date", "text" => "text", "lookup" => "text", "fixed" => "fixed" }.freeze

  # A CRM's default mapping (crm-connectors-hubspot-dynamics ②): objects, external id, won rule, and the field each
  # CapHive key goes to / comes from. Each connector supplies its own (IntegrationProvider#crm_defaults).
  Defaults = Data.define(:outbound_object, :external_id_field, :outbound, :inbound_object, :inbound, :won_field, :won_value)

  SALESFORCE_DEFAULTS = Defaults.new(
    outbound_object: OUTBOUND_OBJECT, external_id_field: OUTBOUND_EXTERNAL_ID, outbound: OUTBOUND.to_h { |f| [f.key, f.default] }.compact,
    inbound_object: INBOUND_OBJECT, inbound: INBOUND.to_h { |f| [f.key, f.default] }.compact, won_field: WON_FIELD, won_value: WON_VALUE
  )

  module_function

  # The catalogue's rows; with a connector, each row's default is that connector's field (none when it has none)
  def fields(direction, provider = nil)
    list = direction.to_s == "inbound" ? INBOUND : OUTBOUND
    return list unless provider

    names = direction.to_s == "inbound" ? defaults(provider).inbound : defaults(provider).outbound
    list.map { |f| f.with(default: names[f.key]) }
  end

  def field(direction, key) = fields(direction).find { |f| f.key == key.to_s }
  def defaults(provider) = provider&.crm_defaults || SALESFORCE_DEFAULTS
end
