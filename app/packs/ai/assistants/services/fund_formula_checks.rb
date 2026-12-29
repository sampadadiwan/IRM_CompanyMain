# frozen_string_literal: true

# Are a fund's rules (its fund formulas) sound, and do they reach everyone? The check_fund_formulas lookup, for Jarvis and the Support Assistant.
#
# Why it exists (Dec 27, 2026): firms keep 45 to 760 rules for a fund, and a run that stops, a cost nobody was charged or an entry made twice is
# found after the figures have gone out. What a rule reads is only in its text, and no screen says which figure is empty and why.
#
#   health    what is wrong or worth a look in the rules, worst first, and what was checked
#   coverage  for a finished period: did every entry reach every investor and holding, and was every typed cost shared
#   inputs    what the next run needs: typed entries, valuations, rates, class settings, money not approved or not verified
#   changes   what was changed in the rules since a day, or how they differ from another fund's
#
# Read only. A rule is read as text and never evaluated, tried or changed, and nothing here touches the allocation engine. The answer is in words:
# a rule's own text is never returned.
class FundFormulaChecks
  VIEWS = { "health" => "FormulaHealth", "coverage" => "FormulaCoverage", "inputs" => "FormulaInputs", "changes" => "FormulaChanges" }.freeze
  # Which view takes which of the optional arguments. One that would be ignored is refused: the answer would be read as the answer to it
  TAKES = { "health" => %i[name], "coverage" => %i[period_end name], "inputs" => %i[period_end], "changes" => %i[name since other_fund_id] }.freeze
  REMEMBER = "A check of the rules does not prove that the figures are right, or that the rules match the fund's agreement."

  # FundFormulaPolicy#create? and #permitted_attributes. An answer that sent the fund's team to edit a rule themselves was wrong
  WHO_CHANGES = "Only CapHive support can add a rule or change what one works out. Staff who may edit the fund can rename it, reorder it or switch it on or off. " \
                "The rule's audit trail keeps the old value, who changed it and when; there is no undo."

  # The run lookups' own rule: a fund the user may edit, never for an investor (AllocationRunLookup)
  extend AllocationRunLookup

  # Staff who may open fund formulas; which funds is decided for each. Never an investor, an advisor, or a relationship manager, who sees only
  # their own investors: a check of a part would call the others missing
  def self.for?(user) = !user.curr_role_investor? && !user.investor_advisor? && !user.has_cached_role?(:rm) && Pundit.policy(user, FundFormula).index?

  def initialize(user:, fund_id:, view:, **asked)
    @user = user
    @fund_id = fund_id
    @view = view.to_s
    @asked = asked.compact_blank
  end

  # @return [Hash] the answer, its findings under `rows`; or { error: }
  def call
    return { error: "view must be one of: #{VIEWS.keys.join(', ')}." } unless VIEWS.key?(@view)

    extra = @asked.keys - TAKES[@view]
    return { error: "view #{@view} does not take #{extra.join(', ')}." } if extra.any?

    data = FormulaCheckData.new(user: @user, fund: allowed_fund(@fund_id))
    return { error: "#{data.fund.name} has no fund formulas you can see." } if data.records.empty?
    # Not the ones hidden, nor how many
    return { error: "You can see only some of #{data.fund.name}'s investors, and this check needs all of them." } if @view != "changes" && !data.every_investor_seen?

    { fund: data.fund.name, view: @view, **VIEWS[@view].constantize.new(data, **arguments).call, who_can_change_a_rule: WHO_CHANGES, view_link: "/fund_formulas?fund_id=#{data.fund.id}" }.compact
  rescue FundMoneyReading::Refused => e
    { error: e.message }
  rescue Date::Error
    { error: "Dates are written YYYY-MM-DD." }
  end

  private

  def arguments
    given = @asked.dup
    given[:period_end] = Date.iso8601(given[:period_end].to_s) if given[:period_end]
    given[:since] = Date.iso8601(given[:since].to_s) if given[:since]
    given[:other] = FormulaCheckData.new(user: @user, fund: allowed_fund(given.delete(:other_fund_id))) if given[:other_fund_id]
    given
  end

  # Another firm's fund and one the user may not edit read the same. show? is asked of one rule: its answer is the fund's
  def allowed_fund(id)
    fund = self.class.for?(@user) && self.class.find_fund(@user, id)
    raise FundMoneyReading::Refused, "Fund #{id} #{McpRecordLookup::NOT_FOUND}." unless fund && Pundit.policy(@user, FundFormula.new(fund:, entity_id: fund.entity_id)).show?

    fund
  end
end
