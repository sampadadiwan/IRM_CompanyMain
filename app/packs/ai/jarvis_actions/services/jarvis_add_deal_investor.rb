# frozen_string_literal: true

# Puts a stakeholder into a deal, as the New Deal Investor form does (DealInvestorCreate). It gives them no access to the deal
class JarvisAddDealInvestor < JarvisAction
  include JarvisDealValues

  KEY = "add_deal_investor"
  LABEL = "Add an investor to a deal"
  ABOUT = "puts a stakeholder into a deal at its first step. They get no access to it and are not emailed."
  FIELDS = [
    JarvisDealValues::DEAL,
    Field.new(name: "investor_id", type: "id", label: "Investor", about: "the stakeholder's id from a lookup, or \"step 1\" when that step creates them", required: true),
    Field.new(name: "amount", type: "number", label: "Primary amount", about: "what they may invest, in the deal's currency, in full. Only if said"),
    Field.new(name: "source", type: "line", label: "Source", about: "who introduced them, only if said")
  ].freeze

  def problem
    return deal_problem if deal_problem
    return "That investor was not found, or you can't open them." unless investor
    return "#{investor.investor_name} is already in #{deal.name}." if !promised?("deal_id") && !promised?("investor_id") && deal.deal_investors.exists?(investor_id: investor.id)
    # Its policy looks at the records' firm, which an unsaved one has too
    return "You can't add investors to #{deal.name}." unless promised?("deal_id") || promised?("investor_id") || policy_allows?(entry, :create?)

    errors_of(entry)
  end

  def preview
    first = promised?("deal_id") ? nil : DealActivity.templates(deal).first
    { "icon" => "user-plus", "tone" => "blue", "title" => "Add #{investor.investor_name} to #{deal.name}", "desc" => inputs["amount"] ? money(entry.primary_amount_cents, deal.currency) : "No amount yet",
      "notes" => ["They start at #{first ? first.title : 'the first step'}. They get no access to the deal and are not emailed.", *(first ? tasks_note(first) : [])],
      "sources" => [source(deal.name, promised?("deal_id") ? "made by step #{self.class.step_number(inputs['deal_id'])}" : LOOKED_UP),
                    source(investor.investor_name, promised?("investor_id") ? "made by step #{self.class.step_number(inputs['investor_id'])}" : LOOKED_UP)] }
  end

  def apply
    result = DealInvestorCreate.call(deal_investor: entry)
    raise Failed, "#{result[:errors].presence || entry.errors.full_messages.to_sentence}." unless result.success?

    entry
  end

  # Their copies of the deal's steps are made in the background
  def waiting_for(record, _shown = {})
    "Their steps in the deal are being made." if DealActivity.templates(record.deal).exists? && record.deal_activity_id.nil?
  end

  def subject = "DealInvestor:#{inputs.values_at('deal_id', 'investor_id').join(':')}"

  private

  def investor = defined?(@investor) ? @investor : (@investor = find_record("investor_id", Investor))

  # Where the deal asks for a KYC a new investor waits, as on the deal's own form
  def first_status
    return deal.waiting_status if deal.asks_for_kyc?

    Array(deal.deal_investor_status).first.presence || DealInvestor::STATUS.first
  end

  def entry
    @entry ||= DealInvestor.new(deal:, entity_id: deal.entity_id, investor:, status: first_status, source: inputs["source"],
                                primary_amount_cents: inputs["amount"].to_d * 100, secondary_investment_cents: 0, pre_money_valuation_cents: 0, fee_cents: 0, created_by_user_id: user.id,
                                form_type: FormType.where(entity_id: deal.entity_id, name: "DealInvestor").last)
  end
end
