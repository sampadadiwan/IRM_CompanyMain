# frozen_string_literal: true

# Finds the one stored ratio a question is about, from what the model knows: a fund_ratio_id, or a fund and a name
# (plus a date, and a folio or investor for an investor's ratio). Every read is in the user's Pundit scope, so another
# firm's fund, ratio or folio reads as missing (X1, X2, X3).
#
# Names: "IRR" asked of a fund or folio is the stored "XIRR"; "(USD)" is the tracking currency; any other name is
# matched against the names stored on that date (labels such as "Net IRR").
#
# Worked examples E16, E17, X1, X2, X3 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class RatioFinder
    include Formatting

    MAX_NAMES = 40

    # The levels a fund's or a folio's own ratios are stored at; the other owners (Investor = portfolio company,
    # AggregatePortfolioInvestment) are per-holding rows with a different question behind them
    LEVEL_OWNERS = %w[Fund CapitalCommitment InvestorKyc].freeze

    # @param user [User]
    def initialize(user)
      @user = user
      @investors = CallReview::InvestorFinder.new(user)
    end

    # @return [Array(FundRatio, nil), Array(nil, Hash|String)] the ratio, or an error message, or
    #   { not_found:, names_on_date: } / { candidates: } / { closest_names: }
    def call(fund_ratio_id: nil, fund_id: nil, name: nil, end_date: nil, folio_id: nil, investor_name: nil)
      # X2 — a ratio by id: scope and show?, missing and forbidden read the same
      return ratio_by_id(fund_ratio_id) if fund_ratio_id.present?
      return [nil, "Pass fund_ratio_id, or fund_id with name"] if fund_id.blank? || name.blank?

      # X1 — another firm's fund reads as missing
      fund, message = fund_for(fund_id)
      return [nil, message] unless fund

      # E17, X3 — an investor's ratio: the folio by folio id or part of the name
      commitment = nil
      if folio_id.present? || investor_name.present?
        commitment, other = @investors.commitment_in_fund(fund.id, investor_name:, folio_id:)
        return [nil, other] unless commitment
      end

      by_name(fund, commitment, name, end_date)
    end

    # @return [Array(Fund, nil), Array(nil, String)]
    def fund_for(fund_id)
      fund = McpAreas.open?(@user, "funds") ? Pundit.policy_scope(@user, Fund).find_by(id: fund_id.to_i) : nil
      fund && Pundit.policy(@user, fund).show? ? [fund, nil] : [nil, "Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}"]
    end

    # The stored rows of the fund's own level (or one folio's) on a date, Default scenario: what "the ratios on
    # that date" means
    # @return [ActiveRecord::Relation<FundRatio>]
    def level_rows(fund, commitment, end_date)
      scope = Pundit.policy_scope(@user, FundRatio).unscope(:order)
                    .where(fund_id: fund.id, scenario: "Default", computation_context_type: nil, owner_type: LEVEL_OWNERS)
      scope = scope.where(capital_commitment_id: commitment&.id)
      end_date ? scope.where(end_date:) : scope
    end

    # The newest Default-scenario date stored for the fund (or folio), when the question names none
    # @return [Date, nil]
    def latest_date(fund, commitment)
      level_rows(fund, commitment, nil).maximum(:end_date)
    end

    # The stored name a user's word means for this fund: "IRR" is "XIRR", "IRR (USD)" is "XIRR (USD)"
    # @return [String]
    def self.stored_name(word)
      word.to_s.strip.sub(/\A(IRR)(?=\z|\s*\()/i, "XIRR")
    end

    private

    # X2 — one lookup for the area gate, scope and show?; missing and forbidden read the same
    # (FundRatio is in McpRecordLookup::TYPES, as the playbook asks)
    def ratio_by_id(fund_ratio_id)
      ratio, message = McpRecordLookup.find(@user, "FundRatio", fund_ratio_id)
      ratio ? [ratio, nil] : [nil, message]
    end

    # E16 — a name no row carries comes back with the names that are there
    def by_name(fund, commitment, name, end_date)
      on = end_date.presence && end_date.to_date
      on ||= latest_date(fund, commitment)
      who = commitment ? "this investor" : fund.name
      return [nil, { not_found: "No ratios are stored for #{who}", names_on_date: [] }] unless on

      rows = level_rows(fund, commitment, on)
      wanted = self.class.stored_name(name)
      # The stored names are case-exact in the engine; a user's "tvpi (eur)" still finds "TVPI (EUR)"
      match = rows.where("LOWER(fund_ratios.name) = ?", wanted.downcase).order(id: :desc).first
      return [match, nil] if match

      [nil, { not_found: "No ratio named #{name} for #{who} on #{date(on)}",
              names_on_date: rows.distinct.order(:name).limit(MAX_NAMES).pluck(:name) }]
    end
  end
end
