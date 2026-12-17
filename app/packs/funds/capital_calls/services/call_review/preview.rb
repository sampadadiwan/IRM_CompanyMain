# frozen_string_literal: true

# "If we call 10% of First Close on 1 Dec, who is capped?": who would pay what in a call that does not exist yet,
# and what would stop or quietly skip investors later. The New Capital Call form's own preview does the same
# (CapitalCallsController#allocation_preview): an unsaved CapitalCall and CapitalCallAllocation, the one place the
# call's amounts are worked out (design D7). Nothing is saved: the call is never given to save.
#
#   CallReview::Preview.new(user, fund, percentage: 10, fund_closes: ["First Close"], call_date: "2026-12-01").call
#   # => { investors_count: 42, called: "₹2,10,00,000.00", capped: [{ investor: "Ravi Shah", cut: "₹80,000.00", … }], warnings: […] }
#
# Worked examples H10, H11, E38–E44, X7, X8 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 5
module CallReview
  class Preview
    include Formatting

    def initialize(user, fund, percentage: nil, amount: nil, fund_closes: nil, call_date: nil, call_basis: nil,
                   excluded_folio_ids: nil, cover_shortfall: nil)
      @user = user
      @fund = fund
      @percentage = percentage
      @amount = amount
      @fund_closes = Array(fund_closes).compact_blank
      @call_date = call_date
      @basis = call_basis.presence || (amount.present? ? "Investable Capital Percentage" : "Percentage of Commitment")
      @excluded_folio_ids = Array(excluded_folio_ids).compact_blank.map(&:to_s)
      @cover_shortfall = cover_shortfall
    end

    def call
      return { error: refused } if refused
      # E40 — an upload call's amounts come from its file
      return { error: "Upload calls take their amounts from the uploaded sheet, so they cannot be previewed" } if @basis == "Upload"

      call = unsaved_call
      return { error: "Excluded folios not found in this fund: #{(@excluded_folio_ids - excluded_folios.keys).join(', ')}" } if excluded_folios.size < @excluded_folio_ids.size

      # Read-only: converting a folio's currency can make FxRateResolver store a derived (reverse / cross) rate,
      # so the whole preview runs in a transaction that is always rolled back
      preview = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        preview = result(call, CapitalCallAllocation.call(call))
        raise ActiveRecord::Rollback
      end
      preview
    rescue FxRateResolver::MissingRate => e
      # E41 — the call could not be worked out in one currency: the reason is the answer
      { missing_rate: e.message, what_to_do: "Add the exchange rate for that day on the fund, then ask again" }
    end

    private

    # X7, E43 — the form's own rules: who may create a call here, and figures it would accept
    def refused
      return @refused if defined?(@refused)

      @refused =
        if !Pundit.policy(@user, CapitalCall.new(fund: @fund, entity_id: @fund.entity_id)).create?
          "Fund #{@fund.id} #{McpRecordLookup::NOT_FOUND}"
        elsif (bad = { percentage: @percentage, amount: @amount }
                 .find { |key, figure| figure.present? && !plain_number?(figure, percent: key == :percentage) })
          # B9 review 2: "12abc".to_d reads as 12 (and "1,00,000" as 1) - refuse anything that is not a plain number
          "#{bad.first} must be a number below 1,000,000,000,000,000, such as 10 or 400000"
        elsif @basis == "Percentage of Commitment" && !@percentage.to_d.between?(BigDecimal("0.0001"), 100)
          "percentage must be more than 0 and at most 100"
        elsif @basis != "Percentage of Commitment" && @basis != "Upload" && !@amount.to_d.positive?
          "amount must be more than 0 for #{@basis}"
        end
    end

    # The same attributes the New Capital Call form's preview sets (allocation_preview_params); never saved
    def unsaved_call
      # No closes named: every close of the fund, as the form ticks them all ("All" when the fund has none)
      closes = @fund_closes.presence || @fund.capital_commitments.where.not(fund_close: [nil, ""]).distinct.pluck(:fund_close).presence || ["All"]
      call = CapitalCall.new(fund: @fund, entity_id: @fund.entity_id, name: "Preview", call_basis: @basis,
                             call_date: parse_date, due_date: parse_date, fund_closes: closes,
                             excluded_commitment_ids: excluded_folios.values)
      call.close_percentages = closes.index_with(@percentage.to_d.to_s) if @basis == "Percentage of Commitment"
      call.percentage_called = @percentage.to_d if @basis == "Percentage of Commitment"
      call.amount_to_be_called_cents = (@amount.to_d * 100).round if @amount.present?
      # E38, E39 — cover shortfall as asked, else the form's default for the basis
      call.cover_shortfall = ActiveModel::Type::Boolean.new.cast(@cover_shortfall) unless @cover_shortfall.nil?
      call.cover_shortfall = call.account_entry_basis? if call.cover_shortfall.nil?
      call
    end

    def parse_date
      @parse_date ||= @call_date.present? ? Date.iso8601(@call_date.to_s) : Time.zone.today
    end

    # folio id → commitment id, for the folios asked to be left out
    def excluded_folios
      @excluded_folios ||= if @excluded_folio_ids.empty?
                             {}
                           else
                             @fund.capital_commitments.where(folio_id: @excluded_folio_ids).pluck(:folio_id, :id).to_h
                           end
    end

    # ── What the plan says ───────────────────────────────────────────────────

    def result(call, plan)
      participants = plan.participants
      capped = plan.rows.select(&:capped?).sort_by { |row| -row.cap_cut_cents }
      { fund: @fund.name, basis: @basis, closes: call.fund_closes, call_date: date(call.call_date),
        # Investors who would pay something: a share of zero (no investable capital entry) pays nothing
        cover_shortfall: call.cover_shortfall, investors_count: participants.count { |row| row.final_cents.positive? },
        to_be_called: money(plan.target_cents, currency), called: money(plan.called_cents, currency),
        # H10 — who is cut to what they have left
        capped: capped.first(MAX_NAMES).map { |row| capped_row(row) }, capped_more: [capped.size - MAX_NAMES, 0].max,
        # E39 — who is left out, and what their share was
        excluded: plan.excluded_rows.map { |row| { investor: row.investor_name, folio_id: row.folio_id, share: money(row.base_cents, currency) } },
        # E38 — what nobody pays: covered by the others only when cover shortfall is on
        shortfall: shortfall(plan), largest: plan.top(MAX_NAMES).map { |row| amount_row(row) },
        warnings: warnings(call), saved: false }.compact
    end

    def capped_row(row)
      { investor: row.investor_name, folio_id: row.folio_id, share: money(row.base_cents, currency),
        cut: money(row.cap_cut_cents, currency), left_uncalled: money(row.room_cents, currency), called: money(row.final_cents, currency) }
    end

    def amount_row(row) = { investor: row.investor_name, folio_id: row.folio_id, called: money(row.final_cents, currency) }

    def shortfall(plan)
      parts = plan.shortfall.select { |_, cents| cents.positive? }
      return if parts.empty?

      parts.transform_keys(&:to_s).transform_values { |cents| money(cents, currency) }
    end

    # ── What would go wrong later ────────────────────────────────────────────

    # H11 — the same rules the call's journey warns about, asked before the call exists
    def warnings(call)
      participating = call.participating_commitments
      [unverified_kyc(participating), unsubscribed(participating), no_template].compact
    end

    # Notices are generated only for verified KYCs, unless the notice template allows otherwise (GenerateNotices)
    def unverified_kyc(participating)
      scope = participating.left_joins(:investor_kyc).where("investor_kycs.id IS NULL OR investor_kycs.verified = ?", false)
      names = first_names(scope, :commitment_link)
      return if names[:investors].empty?

      count = names[:investors].size + names[:more]
      { message: "#{count} #{'investor'.pluralize(count)} #{count == 1 ? 'has' : 'have'} no verified KYC: their notices will not be generated " \
                 "unless the call notice template is set to generate without verified KYC", **names }
    end

    # Nobody subscribed to Capital Call emails: their notice reaches no one (CapitalCallRuleContextProvider's rule)
    def unsubscribed(participating)
      skip = CapitalCommitment.skip_doc_gen_ids(participating)
      investor_ids = participating.where.not(id: skip).unscope(:order).distinct.pluck(:investor_id)
      return if investor_ids.empty?

      missing = investor_ids - Investor.capital_call_subscriber_ids(Investor.where(id: investor_ids), @fund)
      return if missing.empty?

      names = Investor.where(id: missing).order(:investor_name).limit(MAX_NAMES).pluck(:investor_name)
      { message: "#{missing.size} #{'investor'.pluralize(missing.size)} #{missing.size == 1 ? 'has' : 'have'} nobody subscribed to Capital Call emails",
        investors: names.map { |name| { investor: name } }, more: [missing.size - names.size, 0].max }
    end

    # AddCallNoticeTemplate's rule
    def no_template
      return if @fund.documents.templates.exists?(owner_tag: "Call Template")

      { message: "The fund has no call notice template, so no notices can be generated", view_link: "/funds/#{@fund.id}" }
    end

    def currency = @fund.currency
  end
end
