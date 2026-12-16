# frozen_string_literal: true

# Finds the one investor a capital distribution question is about, from what the model knows: a payment id, or the
# distribution and an investor's name or folio. The model rarely holds an id, so names are accepted; several matches
# come back as candidates to choose from, and no match as the closest names.
#
# Every read is in the user's Pundit scope, so another firm's payment or commitment reads as missing (X2).
# Worked examples E20, E21, X2 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class InvestorFinder
    include Formatting

    MAX_CANDIDATES = 10

    # @param user [User]
    def initialize(user)
      @user = user
    end

    # The distribution the question is about
    # @return [Array(CapitalDistribution, nil), Array(nil, String)]
    def distribution_for(capital_distribution_id)
      McpRecordLookup.find(@user, "CapitalDistribution", capital_distribution_id)
    end

    # One investor's payment in a distribution
    # @return [Array(CapitalDistributionPayment, nil), Array(nil, Hash|String)] the payment, or { candidates: [...] } /
    #   { not_found:, closest_names: [...] } / an error message
    def payment(capital_distribution_payment_id: nil, capital_distribution_id: nil, investor_name: nil, folio_id: nil)
      # X2 — a payment id is looked up through the user's scope, so another firm's id reads as missing
      return McpRecordLookup.find(@user, "CapitalDistributionPayment", capital_distribution_payment_id) if capital_distribution_payment_id.present?
      return [nil, "Pass capital_distribution_payment_id, or capital_distribution_id with investor_name or folio_id"] if capital_distribution_id.blank?
      return [nil, "Pass investor_name or folio_id with capital_distribution_id"] if investor_name.blank? && folio_id.blank?

      dist, message = distribution_for(capital_distribution_id)
      return [nil, message] unless dist

      scope = Pundit.policy_scope(@user, CapitalDistributionPayment).where(capital_distribution_id: dist.id)
      pick(matching(scope, investor_name, folio_id), closest(scope, investor_name), :payment_link)
    end

    # One investor's commitment in a distribution's fund: a missing payment has no row of its own to find
    # @return [Array(CapitalCommitment, nil), Array(nil, Hash|String)]
    def commitment(dist, investor_name: nil, folio_id: nil)
      return [nil, "Pass investor_name or folio_id"] if investor_name.blank? && folio_id.blank?

      scope = Pundit.policy_scope(@user, CapitalCommitment).where(fund_id: dist.fund_id)
      pick(matching(scope, investor_name, folio_id), closest(scope, investor_name), :commitment_link)
    end

    private

    # A folio is exact; a name may be part of the investor's name ("Ravi" finds "Ravi Shah")
    def matching(scope, investor_name, folio_id)
      scope = scope.where(folio_id: folio_id.to_s.strip) if folio_id.present?
      scope = scope.where("investor_name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(investor_name.to_s.strip)}%") if investor_name.present?
      scope
    end

    # E21 — names starting like the one asked for ("Rahul" → "Rahul Mehta", "Raheem…"); else the first few, so the
    # model can see how names are written here
    def closest(scope, investor_name)
      prefix = investor_name.to_s.strip.first(3)
      like = scope.where("investor_name LIKE ?", "#{ActiveRecord::Base.sanitize_sql_like(prefix)}%") if prefix.present?
      like&.exists? ? like : scope
    end

    # E20 several folios → candidates; E21 none → the names closest to what was asked
    def pick(matches, closest, link)
      rows = matches.order(:investor_name, :folio_id).limit(MAX_CANDIDATES + 1).to_a
      return [rows.first, nil] if rows.size == 1
      return [nil, { candidates: rows.first(MAX_CANDIDATES).map { |row| describe(row, link) } }] if rows.size > 1

      names = closest.unscope(:order).where.not(investor_name: [nil, ""]).distinct.order(:investor_name).limit(MAX_CANDIDATES).pluck(:investor_name)
      [nil, { not_found: "No investor of that name or folio here", closest_names: names }]
    end

    def describe(row, link) = { investor: row.investor_name, folio_id: row.folio_id, view_link: send(link, row.id) }
  end
end
