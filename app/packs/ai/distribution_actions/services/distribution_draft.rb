# frozen_string_literal: true

# A capital distribution that does not exist yet: who would be paid what, whether the form would accept it, and the unsaved record itself.
# The shares are DistributionReview::Preview's (CapitalDistribution#share_for, the rule the payments job uses). Saves nothing: the record is
# saved by CapitalDistributionCreate after the person confirms, exactly as the New Distribution form does.
class DistributionDraft
  KEYS = %w[title distribution_date income face_value_for_redemption reinvestment distribution_on email_investors].freeze
  AMOUNTS = { "income" => "Income", "face_value_for_redemption" => "Face value for redemption", "reinvestment" => "Reinvestment" }.freeze

  NEVER_EMAILED = "Investors will not be emailed for this distribution"

  # @param user [User]
  # @param fund [Fund] already found in the user's scope
  # @param params [Hash] strings, keys from KEYS
  def initialize(user, fund, params)
    @user = user
    @fund = fund
    @params = params.to_h.stringify_keys
  end

  # @return [String, nil] why it cannot be created, in the form's own words
  def problem
    return preview[:error] if preview[:error]
    return "Nobody in #{@fund.name} would be paid anything: it has no commitments, or their percentages are 0." if preview[:investors_count].to_i.zero?
    # Creating it would make no payments at all until the rate is added: better said now than found out later
    return preview[:missing_rates].first if preview[:missing_rates].present?

    record = build
    return if record.valid?

    "#{record.errors.full_messages.to_sentence}. If it needs a custom field, create it on the fund's Distributions tab."
  end

  # @return [Hash] DistributionReview::Preview's answer, in the reader's own formats
  def preview
    @preview ||= DistributionReview::Preview.new(@user, @fund, **figures, distribution_on: @params["distribution_on"], distribution_date: @params["distribution_date"]).call
  rescue Date::Error
    @preview = { error: "distribution_date must be a date as YYYY-MM-DD" }
  end

  # @return [CapitalDistribution] unsaved
  def build
    CapitalDistribution.new(
      fund: @fund, entity_id: @fund.entity_id, title: @params["title"], distribution_date: @params["distribution_date"],
      distribution_on: @params["distribution_on"].presence || DistributionReview::Preview::BASES.first,
      income_cents: cents("income"), cost_of_investment_cents: cents("face_value_for_redemption"), reinvestment_cents: cents("reinvestment"),
      send_notification_on_complete: !never_emailed?, generate_payments: true,
      # As WithSetupCustomFields does for the form, so the firm's required custom fields are checked
      form_type: FormType.where(entity_id: @fund.entity_id, name: "CapitalDistribution").last
    )
  end

  # The people and shares behind the preview. English whatever the reader's language, so it is the same text in the tool call and in the
  # browser's confirmation, which may run in different locales.
  def fingerprint
    shares = I18n.with_locale(:en) { self.class.new(@user, @fund, @params).preview }
    folios = @fund.capital_commitments.unscope(:order).order(:id).pluck(:id, :percentage).map { |id, percentage| "#{id}:#{percentage.to_d.to_s('F')}" }
    Digest::SHA256.hexdigest(DistributionActionProposal.canonical([shares, folios]))
  end

  # What creating it does, for the card and the popup
  # @return [Array<DistributionActionPlan::Effect>]
  def effects
    totals = preview[:totals]
    amounts = AMOUNTS.select { |key, _| cents(key).positive? }.map { |key, name| "#{name} #{money(cents(key))}" }
    # What the payments will really add up to: the same as the amounts unless the percentages don't make 100
    shares = AMOUNTS.select { |key, _| cents(key).positive? }.map { |key, name| "#{name} #{totals[key.to_sym]}" }
    list = [effect("green", "circle-plus", "#{@params['title']} is created in #{@fund.name}, dated #{preview[:distribution_date]}", "#{amounts.join(', ')}."),
            effect("blue", "users", "Payments are made for #{preview[:investors_count]} #{'folio'.pluralize(preview[:investors_count])} by #{preview[:basis]}", "Fee lines, such as TDS, are worked out when the payments are made.")]
    list << effect("amber", "percentage", "The percentages add up to #{totals[:percentage]}, not 100", "The payments will add up to #{shares.join(', ')}.") unless totals[:percentage].to_d.round(2) == 100
    fallbacks = Array(preview[:icp_fallbacks]).size + preview[:icp_fallbacks_more].to_i
    list << effect("amber", "alert-triangle", "#{fallbacks} #{'folio'.pluralize(fallbacks)} with no investable capital percentage", "They take their commitment percentage instead.") if fallbacks.positive?
    zero = preview[:zero_share_folios].to_i
    list << effect("amber", "alert-triangle", "#{zero} #{'folio'.pluralize(zero)} with no share", "A payment of nothing is made for each.") if zero.positive?
    list << effect("amber", "mail-off", NEVER_EMAILED, "Not even after the payments are completed.") if never_emailed?
    list << effect("grey", "lock", "It is not approved and nobody is emailed", "Approving, completing payments and emailing are separate steps.")
  end

  def never_emailed? = @params["email_investors"] == "false"

  private

  def money(cents) = ApplicationController.helpers.money_to_currency(Money.new(cents, @fund.currency), {})

  def effect(tone, icon, title, desc) = DistributionActionPlan::Effect.new(tone:, icon:, title:, desc:)

  def figures = { income: @params["income"], face_value_for_redemption: @params["face_value_for_redemption"], reinvestment: @params["reinvestment"] }

  def cents(key) = (@params[key].to_d * 100).round
end
