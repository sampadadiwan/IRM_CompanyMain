# frozen_string_literal: true

# How much of a portfolio company the firm owns, for "our share of revenue" (compare_portfolio_kpis, our_share).
#
# It is the fully diluted share on the total row of the cap table lookup, all of the firm's funds together. A company with no cap table, or one
# where no holder is marked as the firm, has none: it is left out with the reason and never worked out from what was paid.
class PortfolioOwnership
  def initialize(user:)
    @user = user
    @found = {}
  end

  # @return [Array(BigDecimal, String), nil] the percentage we own and the round it is as at
  def share_of(company_id) = read(company_id)[:share]

  # Why there is none, in words for the row's note
  def why_not(company_id) = read(company_id)[:reason]

  private

  # One cap table for each company asked about. Only those that have one are built
  def read(company_id) = @found[company_id] ||= company_id.in?(with_table) ? from_table(company_id) : { reason: "No cap table is recorded, so our share cannot be worked out." }

  def from_table(company_id)
    rows = manager.get_cap_table(portfolio_company_id: company_id)
    # A refusal is a sentence, a problem is a hash
    return { reason: "The cap table is not open to this user." } unless rows.is_a?(Array)

    # A table that does not add up to 100% gave a share of 112%: its total row says so, and nothing is worked out from it
    return { reason: "Our share cannot be used. #{rows.last[:note]}" } if rows.last&.dig(:note).present?

    ours = rows.select { |row| row[:is_self] }
    share = ours.sum { |row| row[:fully_diluted_percentage_value].to_d }
    return { reason: "The cap table does not show which holding is ours." } unless share.positive?

    { share: [share, rows.last[:as_at_round]] }
  end

  # The companies with investments or an uploaded table, in two queries however many companies there are
  def with_table
    @with_table ||= if Pundit.policy(@user, Investment).index?
                      companies = Pundit.policy_scope(@user, Investor).portfolio_companies.unscope(:order).select(:id)
                      [Investment, ShareholderPosition].flat_map { |model| model.unscope(:order).where(portfolio_company_id: companies).distinct.pluck(:portfolio_company_id) }.to_set
                    else
                      Set.new
                    end
  end

  def manager = @manager ||= PortfolioAssistantDataManager.new(user: @user)
end
