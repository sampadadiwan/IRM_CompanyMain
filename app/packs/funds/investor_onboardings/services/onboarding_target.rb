# What an outside advisor can be given Onboard on: a fund, an investment opportunity, a deal or a secondary sale. The one
# list behind OnboardingAuthority, the Onboarding Partners and Onboard LPs screens, the wizard and InvestorOnboard, so a
# new kind is added here and no door is forgotten.
#
# A fund takes a commitment. The others take a prospect's interest, which the firm then decides on:
#   opportunity     -> an unapproved expression of interest (approved or declined by the firm)
#   deal            -> a deal investor with the status "Pending" (the firm moves it on)
#   secondary sale  -> a buyer's interest waiting to be short-listed. Never a seller: a seller is someone who already
#                      holds the shares, so they are the firm's own stakeholder, not a prospect
class OnboardingTarget
  # key          - names it in a security event's details and picks its partials
  # id_attribute - the InvestorOnboarding attribute (and request parameter) that names it
  # name_column  - what lists are sorted by
  Kind = Struct.new(:key, :class_name, :id_attribute, :name_column, :noun, :list_title, keyword_init: true) do
    # Looked up each time: a class kept here would go stale when Rails reloads code in development
    def model = class_name.constantize

    # Snapshot funds are reporting copies and are never onboarded into
    def candidates = key == :fund ? model.where(snapshot: false) : model.all

    def fund? = key == :fund

    # The list and the page of its records
    def list_path = routes.public_send(:"#{model.model_name.route_key}_path")
    def record_path(id) = routes.public_send(:"#{model.model_name.singular_route_key}_path", id)

    def routes = Rails.application.routes.url_helpers
  end

  FUND = Kind.new(key: :fund, class_name: "Fund", id_attribute: :fund_id, name_column: :name, noun: "fund", list_title: "Funds")
  # Those where the prospect comes in with an interest, not a commitment
  PROSPECT_KINDS = [
    Kind.new(key: :opportunity, class_name: "InvestmentOpportunity", id_attribute: :investment_opportunity_id, name_column: :company_name,
             noun: "opportunity", list_title: "Investment Opportunities"),
    Kind.new(key: :deal, class_name: "Deal", id_attribute: :deal_id, name_column: :name, noun: "deal", list_title: "Deals"),
    Kind.new(key: :secondary_sale, class_name: "SecondarySale", id_attribute: :secondary_sale_id, name_column: :name,
             noun: "secondary sale", list_title: "Secondary Sales")
  ].freeze
  KINDS = [FUND, *PROSPECT_KINDS].freeze
  ID_ATTRIBUTES = KINDS.map(&:id_attribute).freeze

  def self.kind_of(record)
    KINDS.find { |kind| kind.class_name == record.class.name }
  end

  # Does it still take interests? The same rules its own investors meet: an opportunity's last date, "Lock EOIs" and an
  # SPV made from it; a deal that is closed or archived; a sale outside its dates.
  # converted: known by a caller that looked up a whole list at once
  def self.open?(record, converted: nil)
    case record
    when InvestmentOpportunity then record.accepting_eois? && !(converted.nil? ? record.spv_converted? : converted)
    when Deal then record.status == "Open" && !record.archived
    when SecondarySale then record.active?
    else false
    end
  end
end
