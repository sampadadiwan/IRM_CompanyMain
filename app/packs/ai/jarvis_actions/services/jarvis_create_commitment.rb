# frozen_string_literal: true

# A new commitment to a fund, as the New Commitment form saves one (CapitalCommitmentCreate). In the fund's own currency only.
class JarvisCreateCommitment < JarvisAction
  KEY = "create_commitment"
  LABEL = "Create a commitment"
  ABOUT = "an investor's commitment to a fund, in the fund's currency. It gives the investor access to the fund. A commitment in another currency is made on the New Commitment form."
  FIELDS = [
    Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true),
    Field.new(name: "investor_id", type: "id", label: "Investor", about: "the investor's id from a lookup, or \"step 1\" when that step creates them", required: true),
    Field.new(name: "amount", type: "number", label: "Amount", about: "in the fund's currency, in full (2 crore is 20000000)", required: true),
    Field.new(name: "folio_id", type: "line", label: "Folio ID", about: "only if said. Some funds number folios themselves; for the others ask for it"),
    Field.new(name: "fund_close", type: "line", label: "Fund close", about: "the close's name. Ask if the fund has more than one"),
    Field.new(name: "commitment_date", type: "date", label: "Date", about: "YYYY-MM-DD, only if said. Otherwise it is today"),
    Field.new(name: "unit_type", type: "line", label: "Unit type", about: "only if said"),
    Field.new(name: "investor_kyc_id", type: "id", label: "KYC", about: "the id of the investor's KYC from list_investor_kycs, only if the user said which")
  ].freeze
  def self.creates = "CapitalCommitment"

  def problem
    people_problem || values_problem || kyc_problem || errors_of(commitment) || blockers
  end

  def preview
    { "icon" => "file-plus", "tone" => "blue", "title" => "Create #{investor.investor_name}'s commitment to #{fund.name}",
      "desc" => "#{amount}, #{folio}, #{commitment.fund_close}, dated #{day(commitment.commitment_date)}.", "notes" => notes,
      "sources" => [source(amount, HEARD), source(fund.name, LOOKED_UP), source(investor.investor_name, promised?("investor_id") ? "made by step #{step}" : LOOKED_UP),
                    source("close #{commitment.fund_close}", inputs["fund_close"] ? HEARD : "the fund's only one"), source(folio, inputs["folio_id"] ? HEARD : "numbered by the fund")] }
  end

  def apply
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise Failed, "#{result[:errors].presence || commitment.errors.full_messages.to_sentence}." unless result.success?

    commitment
  end

  def figures = { "calls" => calls.map(&:id).sort }

  # An investor can have several commitments to a fund, but not two for the same amount in one request
  def subject = "Commitment:#{inputs.values_at('fund_id', 'investor_id', 'amount').join(':')}"

  private

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))
  def investor = defined?(@investor) ? @investor : (@investor = find_record("investor_id", Investor))
  def step = self.class.step_number(inputs["investor_id"])
  def amount = money(inputs["amount"].to_d * 100, fund.currency)

  def people_problem
    return "That fund was not found, or you can't open it." unless fund
    return "#{fund} is a snapshot. Commitments are made on the live fund." if fund.snapshot
    return "#{fund.name} is open-ended: money comes in through its subscriptions, not commitments." if fund.evergreen?
    return "You can't create commitments in #{fund.name}." unless policy_allows?(CapitalCommitment.new(fund:, entity_id: fund.entity_id), :create?)
    return "That investor was not found, or you can't open it." unless investor

    "#{investor.investor_name} is a #{investor.category.downcase}, not an investor in funds." if ["Portfolio Company", "Investor Advisor"].include?(investor.category)
  end

  def values_problem
    return "The amount must be more than 0." unless inputs["amount"].to_d.positive?
    return plan_problem if plan_problem
    return "Which fund close? #{fund.name} has: #{closes.join(', ')}." if inputs["fund_close"].nil? && closes.many?
    return "#{fund.name} has no close yet. Ask what the first one is called." if inputs["fund_close"].nil? && closes.empty?

    "What is the folio ID? #{fund.name} does not number them itself." if inputs["folio_id"].nil? && !fund.auto_folio_id?
  end

  # What an earlier step of the plan makes, and this card can't know
  def plan_problem
    call = earlier_change("create_capital_call") { |action| action.inputs["fund_id"] == inputs["fund_id"] }
    return "Step #{call} raises a call on #{fund.name}, and this commitment would owe an amount in it. Create the commitment first, and raise the call in a second plan." if call

    twin = inputs["folio_id"] && earlier_change("create_commitment") { |action| action.inputs.values_at("fund_id", "folio_id") == inputs.values_at("fund_id", "folio_id") }
    "Step #{twin} already uses the folio ID #{inputs['folio_id']}." if twin
  end

  def kyc_problem
    return if inputs["investor_kyc_id"].nil?
    return "A KYC can't be attached to an investor who is not created yet." if promised?("investor_id")

    "That KYC is not one of #{investor.investor_name}'s." unless kyc
  end

  def kyc = defined?(@kyc) ? @kyc : (@kyc = Pundit.policy_scope!(user, InvestorKyc).find_by(id: inputs["investor_kyc_id"], investor_id: investor.id))

  def closes = @closes ||= fund.capital_commitments.unscope(:order).where.not(fund_close: [nil, ""]).distinct.pluck(:fund_close).sort

  def commitment
    @commitment ||= CapitalCommitment.new(
      fund:, entity_id: fund.entity_id, investor:, investor_kyc: kyc, folio_id: inputs["folio_id"], folio_currency: fund.currency, unit_type: inputs["unit_type"],
      orig_folio_committed_amount_cents: inputs["amount"].to_d * 100, commitment_date: inputs["commitment_date"] || Time.zone.today,
      # An existing close in the fund's own spelling: "first close" would otherwise be a second one
      fund_close: closes.find { |known| known.casecmp?(inputs["fund_close"].to_s) } || inputs["fund_close"] || closes.first,
      form_type: FormType.where(entity_id: fund.entity_id, name: "CapitalCommitment").last
    )
  end

  # The fund gives the number as it is saved, so a number shown now could be another one's by then
  def folio = inputs["folio_id"] ? "folio #{inputs['folio_id']}" : "the next folio number"

  def blockers = ValidationRuleEvaluator.call(record: commitment, entity: user.entity).select(&:blocker?).map(&:message).join(" ").presence

  # Calls that include this folio's close: saving it makes an amount in each (CapitalCommitmentRemittanceJob)
  def calls = @calls ||= fund.capital_calls.where.not(call_basis: "Upload").select { |call| call.fund_closes.intersect?(["All", commitment.fund_close]) }

  def notes
    known = closes.any? { |close| close.casecmp?(commitment.fund_close) }
    others = promised?("investor_id") ? 0 : fund.capital_commitments.where(investor_id: investor.id).count
    ["The investor gets access to #{fund.name}. Nobody is emailed.",
     ("#{fund.name} has no close called #{commitment.fund_close} yet: this makes it." unless known),
     ("#{names(calls.map(&:name))} already #{calls.one? ? 'exists' : 'exist'}, so this folio gets an amount to pay in #{calls.one? ? 'it' : 'each'}." if calls.any?),
     ("#{investor.investor_name} already has #{count_of(others, 'commitment')} to this fund." if others.positive?),
     ("No KYC is attached. Until one is, no notices can be made for this folio." unless kyc)].compact
  end
end
