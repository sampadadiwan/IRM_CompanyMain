# frozen_string_literal: true

# Why one investor is called what they are in a call, as the lines CapHive stored when it worked the amount out.
# Nothing is worked out again (design D6): commitments, other calls and rates move after a call, so a new sum
# would explain a different number from the one the investor was billed.
#
#   CallReview::AmountExplanation.new(remittance).call
#   # => { basis: "Percentage of Commitment", mode: "breakdown",
#   #      lines: [{ label: "10% of ₹50,00,000.00 committed", amount: "₹5,00,000.00" }, { label: "Cut to what is left uncalled", amount: "-₹80,000.00" }, …],
#   #      called: "₹4,20,000.00", … }
#
# Four ways the amount was made, by what is stored (mode):
#   breakdown     the call's allocation stored its working (cap at undrawn, an excluded investor, or rounding moved it)
#   not_adjusted  a capped-era call that left this amount as the basis gave it: there is nothing to store
#   uploaded      an Upload call: the amount came from the file
#   stored_only   a call from before the working was stored: the remittance's own figures, and a note saying so
#
# Breakdown amounts are in the fund's currency, except base_of_cents (the folio's commitment, in its own).
# Worked examples H4, H5, E18–E26 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 2
module CallReview
  class AmountExplanation
    include Formatting

    # The breakdown layout this reads (CapitalCallAllocationPlan#breakdown_for); another one is shown as stored_only
    BREAKDOWN_VERSION = 1

    def initialize(remittance)
      @remittance = remittance
      @call = remittance.capital_call
      @commitment = remittance.capital_commitment
    end

    def call
      lines = capital_lines + fee_lines
      { investor: @remittance.investor_name, folio_id: @remittance.folio_id, call: @call.name, basis:, mode:,
        lines: lines.reject { |line| line[:amount].nil? },
        called: money(@remittance.call_amount_cents, fund_currency),
        due_with_other_fees: (money(@remittance.call_amount_cents + @remittance.other_fee_cents, fund_currency) if @remittance.other_fee_cents.to_i.nonzero?),
        **currency_detail, changed_since:, note:, upload_link:, view_link: remittance_link(@remittance.id) }.compact
    end

    private

    def basis = @remittance.call_basis.presence || @call.call_basis

    def mode
      @mode ||= if basis == "Upload" then "uploaded"
                elsif breakdown then "breakdown"
                elsif @call.uses_allocation? then "not_adjusted"
                else "stored_only"
                end
    end

    def breakdown
      return @breakdown if defined?(@breakdown)

      stored = @remittance.allocation_breakdown
      stored = JSON.parse(stored) if stored.is_a?(String)
      @breakdown = stored.is_a?(Hash) && stored["v"].to_i == BREAKDOWN_VERSION ? stored : nil
    end

    # ── Capital ──────────────────────────────────────────────────────────────

    def capital_lines
      case mode
      when "uploaded" then [line("Uploaded for this investor", @remittance.computed_amount_cents)]
      when "breakdown" then breakdown_lines
      else [base_line_from_columns]
      end
    end

    # H4, H5, E26 — the stored working, one line per adjustment that is not zero
    def breakdown_lines
      b = breakdown
      [
        line(base_label(b["base_pct"], b["base_of_cents"]), b["base_cents"]),
        # H5 — the share of excluded investors' amounts spread to this one
        line("Share of excluded investors (#{Array(b['excluded_names']).join(', ')})", b["excluded_share_cents"]),
        # H4 — cut to what this commitment had left uncalled
        line("Cut to what is left uncalled (#{money(b['room_cents'], fund_currency)} left)", -b["cap_cut_cents"].to_d),
        # E — share of other investors' cuts this one made up
        line("Share of capped investors' cuts (#{Array(b['capped_names']).flatten.uniq.join(', ')})", Array(b["capped_share_cents"]).sum(&:to_d)),
        # E26 — cents moved so the call's total is exact
        line("Rounding", b["rounding_cents"]),
        line("Capital called", b["capital_cents"], always: true)
      ]
    end

    # E18, E19, E24 — the remittance's own percentage and the commitment it was taken of
    def base_line_from_columns
      # The capital part of the called amount: what the basis gave before fees were added (CapitalRemittanceCallBasis)
      capital = @remittance.call_amount_cents.to_d - @remittance.capital_fee_cents.to_d - @remittance.investment_amount_cents.to_d
      line(base_label(@remittance.percentage, @remittance.folio_committed_amount_cents), capital, always: true)
    end

    # "10% of ₹50,00,000.00 committed", or for an account-entry basis "12.5% of ₹1,00,00,000.00 to be called" (E24)
    def base_label(pct, folio_committed_cents)
      # The stored working may hold no percentage: name the basis rather than print "0%"
      return "Share by #{basis}" if pct.nil?

      pct = pct.to_d.round(4).to_s("F").sub(/\.?0+\z/, "")
      if basis == "Percentage of Commitment"
        close = " (#{@commitment.fund_close})" if @commitment.fund_close.present?
        "#{pct}% of #{money(folio_committed_cents, folio_currency)} committed#{close}"
      else
        "#{pct}% of #{money(@call.amount_to_be_called_cents, fund_currency)} to be called (#{basis})"
      end
    end

    # E23 — fees: capital fee and investment amount are inside the called amount; other fee is due on top
    def fee_lines
      [line("Capital fee (included in the called amount)", @remittance.capital_fee_cents),
       line("Investment amount (included in the called amount)", @remittance.investment_amount_cents),
       line("Other fees (due on top of the called amount)", @remittance.other_fee_cents)]
    end

    # A line of zero is dropped (its amount stays nil), unless it is the result (always)
    def line(label, cents, always: false)
      return { label:, amount: nil } if !always && cents.to_d.zero?

      { label:, amount: money(cents, fund_currency) }
    end

    # ── Around the amount ────────────────────────────────────────────────────

    # E22 — a folio in another currency: what the investor sees in theirs, and the day of the rate
    def currency_detail
      return {} if folio_currency == fund_currency

      { folio_currency:, called_in_folio_currency: money(@remittance.folio_call_amount_cents, folio_currency),
        rate_date: date(@remittance.remittance_date || @call.call_date) }
    end

    # E20 — the commitment was changed after this remittance was worked out
    def changed_since
      then_cents = @remittance.folio_committed_amount_cents.to_d
      now_cents = @commitment.folio_committed_amount_cents.to_d
      return if then_cents == now_cents || basis == "Upload"

      { committed_when_called: money(then_cents, folio_currency), committed_now: money(now_cents, folio_currency),
        what_to_do: "Recompute Call on the call works every remittance out again from today's commitments" }
    end

    def note
      return cap_note if mode == "breakdown" && breakdown["cap_cut_cents"].to_d.positive?

      case mode
      when "stored_only"
        "This call was made before CapHive stored the working of each amount, so only the remittance's own figures are shown"
      when "not_adjusted"
        "Nothing was excluded, capped or rounded for this investor: the amount is the basis alone"
      end
    end

    # H4, E38 — what became of the part cut away: made up by the others only when the call covers the shortfall
    def cap_note
      if @call.cover_shortfall
        "The part cut away was spread over the other investors in the call (cover shortfall is on)"
      else
        "The part cut away is not collected from anyone (cover shortfall is off), so the call collects less than asked"
      end
    end

    # E21 — the upload the amount came from
    def upload_link
      return unless mode == "uploaded"

      id = @remittance.import_upload_id || @call.import_upload_id
      "/import_uploads/#{id}" if id
    end

    def fund_currency = @call.fund.currency

    def folio_currency = @commitment.folio_currency.presence || fund_currency
  end
end
