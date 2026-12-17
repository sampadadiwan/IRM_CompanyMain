# frozen_string_literal: true

# "If we distribute ₹1 Cr by commitment, who gets what?": each folio's share of a distribution that does not exist
# yet. D-G2 — the shares come from CapitalDistribution#share_for, the one rule the distribution job also uses, on an
# unsaved CapitalDistribution; nothing here works a share out itself (no percentage, product or rounding). The
# distribution is never given to save, and the lookup runs in a transaction that is always rolled back.
#
#   DistributionReview::Preview.new(user, fund, income: 10_000_000, distribution_on: "Commitment Percentage").call
#   # => { fund: "…", basis: "Commitment Percentage", investors_count: 3, totals: { income: "₹1,00,00,000.00", … },
#   #      investors: [{ investor: "Ravi Shah", folio_id: "GA-1", percentage: "40", income: "₹40,00,000.00" }], saved: false, … }
#
# Worked examples H12, E40, E41, X6, X7 — docs/modules/ai/support_assistant_plans/distributions.md
module DistributionReview
  class Preview
    include Formatting

    # Investors listed in full; the rest are a count
    MAX_LISTED = 30
    BASES = ["Commitment Percentage", "Investable Capital Percentage"].freeze

    def initialize(user, fund, income: nil, face_value_for_redemption: nil, reinvestment: nil, distribution_on: nil, distribution_date: nil)
      @user = user
      @fund = fund
      @income = income
      @face_value_for_redemption = face_value_for_redemption
      @reinvestment = reinvestment
      @basis = distribution_on.presence || "Commitment Percentage"
      @distribution_date = distribution_date
    end

    def call
      return { error: refused } if refused
      # Plan §3.5 — an Upload distribution's payments come from its file
      return { error: "Upload distributions take their amounts from the sheet, so they cannot be previewed" } if @basis == "Upload"

      # Read-only: the exchange-rate check can make FxRateResolver store a derived (reverse / cross) rate, so the
      # whole preview runs in a transaction that is always rolled back
      preview = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        preview = result(unsaved_distribution)
        raise ActiveRecord::Rollback
      end
      preview
    end

    private

    # X6, X7 — the form's own rules: who may create a distribution here, and figures it would accept
    def refused
      return @refused if defined?(@refused)

      @refused =
        if !Pundit.policy(@user, CapitalDistribution.new(fund: @fund, entity_id: @fund.entity_id)).create?
          "Fund #{@fund.id} #{McpRecordLookup::NOT_FOUND}"
        elsif @basis != "Upload" && BASES.exclude?(@basis)
          "distribution_on must be one of #{(BASES + ['Upload']).join(', ')}"
        elsif (bad = { income: @income, face_value_for_redemption: @face_value_for_redemption, reinvestment: @reinvestment }
                 .find { |_, figure| figure.present? && !plain_number?(figure) })
          # B9 review 2: not "12abc".to_d = 12
          "#{bad.first} must be a number below 1,000,000,000,000,000, such as 10000000 or 2500.50"
        elsif [@income, @face_value_for_redemption, @reinvestment].any? { |figure| figure.present? && figure.to_d.negative? }
          "income, face_value_for_redemption and reinvestment cannot be negative"
        elsif [@income, @face_value_for_redemption, @reinvestment].none? { |figure| figure.to_d.positive? }
          "give an income, a face_value_for_redemption or a reinvestment of more than 0"
        end
    end

    # The attributes the distribution form sets; never saved
    def unsaved_distribution
      CapitalDistribution.new(fund: @fund, entity_id: @fund.entity_id, title: "Preview", distribution_on: @basis,
                              distribution_date: parse_date, income_cents: cents(@income),
                              cost_of_investment_cents: cents(@face_value_for_redemption), reinvestment_cents: cents(@reinvestment))
    end

    def cents(figure) = (figure.to_d * 100).round

    def parse_date
      @parse_date ||= @distribution_date.present? ? Date.iso8601(@distribution_date.to_s) : Time.zone.today
    end

    # ── What share_for says ──────────────────────────────────────────────────

    def result(dist)
      # One read of the commitments (as the job reads them); share_for per commitment is the job's own call
      rows = @fund.capital_commitments.order(:investor_name, :id).map { |cc| [cc, dist.share_for(cc)] }
      # Folios that would be paid nothing on this figure (e.g. no investable capital percentage and none on the commitment)
      paid = rows.select { |_, share| share.income_cents.positive? || share.cost_of_investment_cents.positive? || share.reinvestment_cents.positive? }
      # B9 review 3: the job (CapitalDistributionJob#generate_payments) creates a payment for every folio, a zero share included,
      # so those folios still get a payment of nothing; investors_count stays "folios paid something"
      zero_share = rows.size - paid.size
      fell_back = rows.select { |_, share| share.fell_back }
      { fund: @fund.name, basis: @basis, distribution_date: date(dist.distribution_date),
        investors_count: paid.size, zero_share_folios: zero_share,
        # The percentages added up: a Commitment Percentage fund adds to 100; anything else is worth saying
        totals: { income: money(sum(rows, :income_cents), currency), face_value_for_redemption: money(sum(rows, :cost_of_investment_cents), currency),
                  reinvestment: money(sum(rows, :reinvestment_cents), currency),
                  percentage: CapitalDistribution.pct_as_stored(rows.sum { |_, share| share.percentage.to_d }) },
        # B10-4 — largest total share first (ties by name), so "the top N" is the first N listed
        investors: largest_first(paid).first(MAX_LISTED).map { |cc, share| investor_row(cc, share) }, investors_order: "largest share first, ties by name", more: [paid.size - MAX_LISTED, 0].max,
        # E40 — ICP basis: folios with no entry on or before the date took their commitment percentage
        icp_fallbacks: fell_back.first(MAX_NAMES).map { |cc, _| { investor: cc.investor_name, folio_id: cc.folio_id } },
        icp_fallbacks_more: [fell_back.size - MAX_NAMES, 0].max,
        # D-G2 — what a share does not include: fee lines and exchange conversion are worked out when payments are created
        note: "Fee lines (such as TDS) are worked out when the payments are created, so net amounts are not shown here" \
              "#{'. Creating the distribution also creates a payment of nothing for each of the zero_share_folios' if zero_share.positive?}",
        missing_rates: missing_rates(dist, rows.map(&:first)), saved: false }
        .reject { |key, value| (value.respond_to?(:empty?) && value.empty?) || (key == :zero_share_folios && value.zero?) }
    end

    # B10-4 — total share = income + face value for redemption + reinvestment; rows arrive in name order, so the
    # stable sort keeps name order within a tie
    def largest_first(paid)
      paid.each_with_index.sort_by { |(_, share), index| [-(share.income_cents.to_d + share.cost_of_investment_cents.to_d + share.reinvestment_cents.to_d), index] }.map(&:first)
    end

    def investor_row(cc, share)
      { investor: cc.investor_name, folio_id: cc.folio_id, percentage: CapitalDistribution.pct_as_stored(share.percentage),
        # A figure that is nil or zero is left out, as the payment's own lines do
        income: money_or_nil(share.income_cents), face_value_for_redemption: money_or_nil(share.cost_of_investment_cents),
        reinvestment: money_or_nil(share.reinvestment_cents) }.compact
    end

    def money_or_nil(cents)
      money(cents, currency) if cents.to_d.round.nonzero?
    end

    def sum(rows, column) = rows.sum { |_, share| share.public_send(column).to_d }

    # E41 — share_for does no currency conversion, so a folio in another currency would still need a rate on
    # the day to be paid: one lookup per distinct folio currency, by the same call payment creation uses.
    # B9 review 1 / B10-2: the job (CapitalDistributionJob, OB-2) checks every folio before it makes any payment; if a rate (or a
    # folio currency) is missing it creates NO payments and tells the team which currency/date is missing (danger notice, and an
    # error email when there is a user). Add the rate: the job checks again every hour for 7 days and creates the payments within an hour; folios already paid are skipped.
    # Every folio is checked, a zero share included: the distribution's fee lines can still give it a net to convert.
    # A folio with no currency set fails the same way in the job, so it is reported here too.
    def missing_rates(dist, commitments)
      policy = SourcePolicy.for(@fund)
      todo = commitments.reject { |cc| cc.folio_currency == currency }
      todo.group_by(&:folio_currency).filter_map do |folio_currency, ccs|
        if folio_currency.blank?
          folios = ccs.first(10).map(&:folio_id).join(", ")
          next "The folio currency is not set for #{folios}#{" and #{ccs.size - 10} more" if ccs.size > 10}, so creating the payments would stop " \
               "(no payments are created and the team is told). Set the folio currency before creating the distribution"
        end
        # store: false - the lookup builds a derived rate in memory instead of storing it (the rollback is a second guard)
        next if FxRateResolver.lookup(entity_id: @fund.entity_id, from: currency, to: folio_currency, as_of: dist.distribution_date,
                                      policy: policy, store: false)

        "There is no exchange rate from #{currency} to #{folio_currency} on #{date(dist.distribution_date)}, so creating the payments would " \
          "stop before any payment is made: the team gets a notice and an error email naming the currency and date. " \
          "Add the rate: the system checks again every hour for 7 days and creates the payments within an hour of the rate being added (folios already paid are skipped). After 7 days, ask CapHive support to re-run it"
      end
    end

    def currency = @fund.currency
  end
end
