# frozen_string_literal: true

# A new deal with the firm's usual steps, as the New Deal form saves one (CreateDeal)
class JarvisCreateDeal < JarvisAction
  KEY = "create_deal"
  LABEL = "Create a deal"
  ABOUT = "a new deal with the firm's usual steps. Investors are added with add_deal_investor."
  FIELDS = [
    Field.new(name: "name", type: "line", label: "Name", about: "as the user said it", required: true),
    Field.new(name: "amount", type: "number", label: "Deal amount", about: "in full (2 crore is 20000000)", required: true),
    Field.new(name: "currency", type: "line", label: "Currency", about: "three letters, only if said. Otherwise the firm's own"),
    Field.new(name: "start_date", type: "date", label: "Start date", about: "YYYY-MM-DD, only if said")
  ].freeze
  def self.creates = "Deal"
  def self.offered_to?(user) = user.enable_deals

  def problem
    return "Deals are not available to you." unless policy_allows?(deal, :create?)
    return "The amount must be more than 0." unless inputs["amount"].to_d.positive?
    return "#{deal.currency} is not one of the currencies deals use." unless ENV.fetch("CURRENCY", "").split(",").include?(deal.currency)
    return "There is already an open deal called #{same.name}." if same

    errors_of(deal)
  end

  def preview
    { "icon" => "target", "tone" => "blue", "title" => "Create the deal #{deal.name}", "desc" => [money(deal.amount_cents, deal.currency), ("starting #{day(deal.start_date)}" if deal.start_date)].compact.join(", "),
      "notes" => ["It gets your firm's usual steps. No investor is added and nobody is emailed."],
      "sources" => [source("Name and amount", HEARD), (source(deal.currency, "your firm's currency") unless inputs["currency"])].compact }
  end

  def apply
    result = CreateDeal.call(deal:, current_user: user)
    raise Failed, "#{result[:errors].presence || deal.errors.full_messages.to_sentence}." unless result.success?

    deal
  end

  def draft_record = deal

  private

  # What the New Deal form opens with. The form type brings the fields the firm says are needed
  def deal
    @deal ||= Deal.new(entity: user.entity, name: inputs["name"], amount_cents: inputs["amount"].to_d * 100, status: "Open", start_date: inputs["start_date"],
                       currency: (inputs["currency"] || user.entity.currency).to_s.upcase,
                       form_type: FormType.where(entity_id: user.entity_id, name: "Deal").last)
  end

  def same = defined?(@same) ? @same : (@same = Pundit.policy_scope!(user, Deal).find_by(name: inputs["name"], archived: false))
end
