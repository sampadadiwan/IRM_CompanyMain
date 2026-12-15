# frozen_string_literal: true

# Finds the one investor a capital call question is about, from what the model knows: a remittance id, or the call
# and an investor's name or folio. The model rarely holds an id, so names are accepted; several matches come back
# as candidates to choose from, and no match as the closest names (design D11).
#
# Every read is in the user's Pundit scope, so another firm's remittance or commitment reads as missing (X5, X6).
# Worked examples E25, E32 — openspec/changes/add-support-assistant-capital-calls/business-rules.md
module CallReview
  class InvestorFinder
    include Formatting

    MAX_CANDIDATES = 10

    # @param user [User]
    def initialize(user)
      @user = user
    end

    # The call the question is about
    # @return [Array(CapitalCall, nil), Array(nil, String)]
    def call_for(capital_call_id)
      McpRecordLookup.find(@user, "CapitalCall", capital_call_id)
    end

    # One investor's remittance in a call
    # @return [Array(CapitalRemittance, nil), Array(nil, Hash|String)] the remittance, or { candidates: [...] } /
    #   { closest_names: [...] } / an error message
    def remittance(capital_remittance_id: nil, capital_call_id: nil, investor_name: nil, folio_id: nil)
      return McpRecordLookup.find(@user, "CapitalRemittance", capital_remittance_id) if capital_remittance_id.present?
      return [nil, "Pass capital_remittance_id, or capital_call_id with investor_name or folio_id"] if capital_call_id.blank?
      return [nil, "Pass investor_name or folio_id with capital_call_id"] if investor_name.blank? && folio_id.blank?

      call, message = call_for(capital_call_id)
      return [nil, message] unless call

      scope = Pundit.policy_scope(@user, CapitalRemittance).where(capital_call_id: call.id)
      pick(matching(scope, investor_name, folio_id), closest(scope, investor_name), :remittance_link)
    end

    # One investor's commitment in a call's fund: a missing remittance has no row of its own to find
    # @return [Array(CapitalCommitment, nil), Array(nil, Hash|String)]
    def commitment(call, investor_name: nil, folio_id: nil)
      commitment_in_fund(call.fund_id, investor_name:, folio_id:)
    end

    # One investor's commitment in a fund (a call's, or the fund a ratio question is about)
    # @return [Array(CapitalCommitment, nil), Array(nil, Hash|String)]
    def commitment_in_fund(fund_id, investor_name: nil, folio_id: nil)
      return [nil, "Pass investor_name or folio_id"] if investor_name.blank? && folio_id.blank?

      scope = Pundit.policy_scope(@user, CapitalCommitment).where(fund_id:)
      pick(matching(scope, investor_name, folio_id), closest(scope, investor_name), :commitment_link)
    end

    private

    # A folio is exact; a name may be part of the investor's name ("Ravi" finds "Ravi Shah")
    def matching(scope, investor_name, folio_id)
      scope = scope.where(folio_id: folio_id.to_s.strip) if folio_id.present?
      scope = scope.where("investor_name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(investor_name.to_s.strip)}%") if investor_name.present?
      scope
    end

    # E32 — names starting like the one asked for ("Rahul" → "Rahul Mehta", "Raheem…"); else the first few, so the
    # model can see how names are written here
    def closest(scope, investor_name)
      prefix = investor_name.to_s.strip.first(3)
      like = scope.where("investor_name LIKE ?", "#{ActiveRecord::Base.sanitize_sql_like(prefix)}%") if prefix.present?
      like&.exists? ? like : scope
    end

    # E25 several folios → candidates; E32 none → the names closest to what was asked
    def pick(matches, closest, link)
      rows = matches.order(:investor_name, :folio_id).limit(MAX_CANDIDATES + 1).to_a
      return [rows.first, nil] if rows.size == 1
      return [nil, { candidates: rows.first(MAX_CANDIDATES).map { |row| describe(row, link) } }] if rows.size > 1

      [nil, { not_found: "No investor of that name or folio here", closest_names: closest.unscope(:order).where.not(investor_name: [nil, ""]).distinct.order(:investor_name).limit(MAX_CANDIDATES).pluck(:investor_name) }]
    end

    def describe(row, link) = { investor: row.investor_name, folio_id: row.folio_id, view_link: send(link, row.id) }
  end
end
