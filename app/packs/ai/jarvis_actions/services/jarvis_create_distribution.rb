# frozen_string_literal: true

# A new capital distribution as a step of a plan. The shares, the checks and the record are DistributionDraft's, as on the distribution card
class JarvisCreateDistribution < JarvisAction
  KEY = "create_distribution"
  LABEL = "Create a distribution"
  ABOUT = "a new capital distribution as part of a bigger request. For a distribution alone use propose_new_distribution."
  FIELDS = [
    Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true),
    Field.new(name: "title", type: "line", label: "Name", about: "its name", required: true),
    Field.new(name: "distribution_date", type: "date", label: "Date", about: "YYYY-MM-DD", required: true),
    Field.new(name: "income", type: "number", label: "Income", about: "income to distribute, in full (2 crore is 20000000)"),
    Field.new(name: "face_value_for_redemption", type: "number", label: "Face value for redemption", about: "face value to redeem, in full"),
    Field.new(name: "reinvestment", type: "number", label: "Reinvestment", about: "amount reinvested, in full"),
    Field.new(name: "distribution_on", type: "list", label: "Shared by", about: "how it is shared, only if the user said. One of #{DistributionReview::Preview::BASES.join(', ')}", in: DistributionReview::Preview::BASES),
    Field.new(name: "notices", type: "list", label: "Email investors", about: "yes or no. Say no only if investors must not be emailed", in: %w[yes no])
  ].freeze
  AMOUNTS = DistributionDraft::AMOUNTS.keys.freeze

  def self.risk = "creates a distribution"

  def problem
    return "That fund was not found, or you can't open it." unless fund
    return "You can't create distributions in #{fund.name}." unless policy_allows?(CapitalDistribution.new(fund:, entity_id: fund.entity_id), :create?)
    return "Its shares depend on a commitment this plan makes. Create the distribution in a second plan, once that commitment is saved." if earlier_change("create_commitment") { |action| action.inputs["fund_id"] == inputs["fund_id"] }
    return "At least one amount is needed: income, face value for redemption or reinvestment." if inputs.values_at(*AMOUNTS).compact.none? { |amount| amount.to_d.positive? }

    draft.problem
  end

  def preview
    first, *rest = draft.effects
    { "icon" => first.icon, "tone" => first.tone, "title" => first.title, "desc" => first.desc, "expect" => { "folios" => draft.preview[:investors_count].to_i },
      "notes" => rest.map { |effect| "#{effect.title}. #{effect.desc}".squish },
      "sources" => [source("Name, date and amounts", HEARD), source(fund.name, LOOKED_UP), (source("shared by commitment percentage", "the usual way") unless inputs["distribution_on"])].compact }
  end

  def apply
    dist = draft.build
    raise Failed, "#{dist.errors.full_messages.to_sentence}." unless CapitalDistributionCreate.call(capital_distribution: dist).success?

    dist
  end

  def waiting_for(record, shown = {})
    made = record.capital_distribution_payments.count
    expected = shown.dig("expect", "folios").to_i
    "#{made} of #{expected} payments made." if made < expected
  end

  # A commitment saved in between is paid too, and everyone's share is then another one
  def difference(record, shown = {})
    made = record.capital_distribution_payments.count
    expected = shown.dig("expect", "folios").to_i
    "#{record.title} pays #{count_of(made, 'folio')}, not #{expected}, so the shares are not the ones you were shown." if made != expected
  end

  def figures = { "draft" => draft.fingerprint }

  def subject = "Fund:#{inputs['fund_id']}"

  private

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))

  def draft
    @draft ||= DistributionDraft.new(user, fund, inputs.slice("title", "distribution_date", "distribution_on", *AMOUNTS).merge("email_investors" => (inputs["notices"] != "no").to_s))
  end
end
