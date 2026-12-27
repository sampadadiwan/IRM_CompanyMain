# frozen_string_literal: true

# Why one investor gets the amount they get in a distribution, as the lines CapHive stored when it made the payment.
# Nothing is worked out again: commitments, the distribution's own totals and rates move after a payment is made, so a
# new sum would explain a different number from the one the investor was given. Every amount is the payment's own column.
#
#   DistributionReview::AmountExplanation.new(payment).call
#   # => { investor: "Ravi Shah", folio_id: "GA-1", basis: "Commitment Percentage", mode: "generated",
#   #      lines: [{ label: "Income: 40.00% of ₹1,00,00,000.00 (percentage as stored, rounded)", amount: "₹40,00,000.00" }, …],
#   #      net_payable: "₹52,00,000.00", gross_payable: "₹56,00,000.00", status: {…}, … }
#
# Five ways the payment was made, by what is stored (mode):
#   breakdown     (D-G1) the job stored its share working: exact percentage, basis, the ICP entry used and the totals it shared
#   transferred   a unit transfer made it: the transfer note and the original payment are stored on it
#   uploaded      the amounts came from a payment upload
#   stored_only   a payment from before the distribution kept its totals: only the payment's own figures are shown
#   generated     the distribution's job shared the totals by the folio's percentage (Commitment Percentage or ICP)
# Then, for every mode: the fee lines stored in json_fields["ae_audit"], net and gross payable, the folio amount.
#
# Without a stored working (older payments) the share is shown "as stored, rounded": the job stores the percentage rounded
# to 2 decimals but shared by the exact one. With it (D-G1) the exact percentage, basis and totals are read back. Never multiply it out.
# Worked examples H6, H7, E14–E19, E22–E26 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class AmountExplanation
    include Formatting

    # Fee types that come off the payment (net payable); the others are added, or only shown
    DEDUCTED = %w[Tax Expense Reinvestment].freeze
    # Fee lines are grouped by name and type; only this many are listed, the rest are a count
    MAX_FEE_LINES = 20
    # The payment's own figures an edit by hand changes (and the distribution's totals the job shared)
    FIGURES = { "income_cents" => "Income", "cost_of_investment_cents" => "Face value for redemption",
                "reinvestment_cents" => "Reinvestment" }.freeze
    # H6 — below this a difference between the stored and today's percentage is rounding, not a change
    PERCENTAGE_TOLERANCE = 0.01
    AUDITS_READ = 20
    # D-G1 — the breakdown layout this reads (Share#breakdown); another version is shown as generated
    BREAKDOWN_VERSION = 1

    # B10-6 — what the mode means, as a ready sentence, so an answer never has to write "The payment mode is, meaning ..."
    # around a bare keyword (and a mode with no wording here is left out, never blank)
    HOW_MADE = { "transferred" => "Made by a unit transfer",
                 "uploaded" => "The amounts came from a payment upload",
                 "breakdown" => "The distribution shared its totals by the investor's percentage when the payments were made",
                 "stored_only" => "From before the distribution kept its working: only the payment's own figures are shown",
                 "generated" => "The distribution shared its totals by the investor's percentage when the payments were made" }.freeze

    def initialize(payment)
      @payment = payment
      @dist = payment.capital_distribution
      @commitment = payment.capital_commitment
    end

    def call
      lines = capital_lines + fee_lines + other_entries_line
      # Older payments never stored a gross payable: 0 there means not stored
      gross_payable = money(@payment.gross_payable_cents, fund_currency) if @payment.gross_payable_cents.to_d.nonzero?
      { investor: @payment.investor_name, folio_id: @payment.folio_id, distribution: @dist.title, basis: @dist.distribution_on, mode:, how_made:,
        lines: lines.reject { |line| line[:amount].nil? },
        net_payable: money(@payment.net_payable_cents, fund_currency), early_redemption_fee:,
        gross_payable:, gross_vs_net:, **currency_detail, status:, changed_since:, **edited, distribution_changed:,
        gross_note:, note:, upload_link:, original_payment_link:, view_link: payment_link(@payment.id) }.compact
    end

    private

    # ── Mode ─────────────────────────────────────────────────────────────────

    def how_made = HOW_MADE[mode].presence

    def mode
      @mode ||= if transfer_note.present? then "transferred"
                elsif @payment.import_upload_id || @dist.distribution_on_upload? then "uploaded"
                elsif breakdown then "breakdown"
                elsif legacy? then "stored_only"
                else "generated"
                end
    end

    # D-G1 — the stored share working, when the job wrote one in a layout this knows
    def breakdown
      return @breakdown if defined?(@breakdown)

      stored = @payment.allocation_breakdown
      @breakdown = stored.is_a?(Hash) && stored["v"].to_i == BREAKDOWN_VERSION ? stored : nil
    end

    def json_fields = @payment.json_fields || {}

    def transfer_note = json_fields["transfer_notes"]

    # E18 — a figure on the payment that the distribution's own total cannot have been shared from (the total is 0): made
    # before the distribution kept its totals
    def legacy?
      [[@dist.income_cents, @payment.income_cents], [@dist.cost_of_investment_cents, @payment.cost_of_investment_cents],
       [@dist.reinvestment_cents, @payment.reinvestment_cents]].any? { |total, own| total.to_d.zero? && own.to_d.nonzero? }
    end

    # ── The share ────────────────────────────────────────────────────────────

    def capital_lines
      case mode
      when "breakdown" then breakdown_lines
      when "generated" then share_lines
      when "uploaded" then own_lines("Uploaded for this folio")
      when "transferred" then own_lines("Transferred")
      else own_lines("As stored")
      end
    end

    # H6, E14, E15, E16 — the stored percentage against each total, labelled as stored and rounded; each amount is the
    # payment's own column, never the product
    def share_lines
      pct = format("%.2f", @payment.percentage.to_d)
      icp = " (#{@dist.distribution_on}, as stored, rounded)" if @dist.distribution_on == "Investable Capital Percentage"
      basis_label = icp || " (percentage as stored, rounded)"
      [
        line("Income: #{pct}% of #{money(@dist.income_cents, fund_currency)}#{basis_label}", @payment.income_cents),
        line("Face value for redemption: #{pct}% of #{money(@dist.cost_of_investment_cents, fund_currency)}", @payment.cost_of_investment_cents),
        # The reinvested part comes off net payable
        line("Reinvestment: #{pct}% of #{money(@dist.reinvestment_cents, fund_currency)}", -@payment.reinvestment_cents.to_d)
      ]
    end

    # D-G1, E15, E16 — the exact percentage and the totals the job shared, as stored; each amount is still the
    # payment's own column
    def breakdown_lines
      # B2 round 2: the share as stored, not rounded to 8 dp
      pct = ::CapitalDistribution.pct_as_stored(breakdown["pct_exact"])
      of = breakdown["of"] || {}
      basis_label = if breakdown["icp_entry"] then " (#{@dist.distribution_on} entry of #{date(breakdown['icp_entry']['reporting_date'].to_date)})"
                    else " (#{breakdown['basis']} on #{date(breakdown['as_of'].to_date)})"
                    end
      # B2 decision 2 — "pct of total" only while it still gives the payment's own column; a hand-edited amount is
      # shown alone, labelled, never as a working that does not add up
      [share_line("Income", "income_cents", pct, of, @payment.income_cents, basis_label),
       share_line("Face value for redemption", "cost_of_investment_cents", pct, of, @payment.cost_of_investment_cents),
       share_line("Reinvestment", "reinvestment_cents", pct, of, @payment.reinvestment_cents, "", sign: -1)]
    end

    def share_line(name, key, pct, of, column, basis_label = "", sign: 1)
      if ::CapitalDistribution.share_matches?(breakdown, key, column)
        line("#{name}: #{pct}% of #{money(of[key], fund_currency)}#{basis_label}", sign * column.to_d)
      else
        line("#{name} (edited after the payment was created)", sign * column.to_d)
      end
    end

    # E17, E18, E25 — no percentage basis to show: the payment's own figures
    def own_lines(how)
      [line("Income (#{how.downcase})", @payment.income_cents),
       line("Face value for redemption (#{how.downcase})", @payment.cost_of_investment_cents),
       line("Reinvestment (#{how.downcase})", -@payment.reinvestment_cents.to_d)]
    end

    # ── Early redemption fee ─────────────────────────────────────────────────

    # Units given back early in an open-ended fund: the fee was taken off before the payment was made, so no line of the payment
    # shows it. Read from the order's own fill; nil for every payment that did not come from one, or that had no fee.
    def early_redemption_fee
      fill = DealingFill.includes(:dealing_order).find_by(capital_distribution_payment_id: @payment.id)
      return unless fill&.early_fee_cents.to_d.positive?

      { percent: fill.dealing_order.early_fee_pct && "#{fill.dealing_order.early_fee_pct.to_d.to_s('F').sub(/\.?0+\z/, '')}%", amount: money(fill.early_fee_cents, fund_currency),
        value_of_the_units: money(fill.amount_cents, fund_currency), paid_after_the_fee: money(fill.amount_cents.to_d - fill.early_fee_cents.to_d, fund_currency),
        why: ("The units were still in their lock-up period" if fill.dealing_order.locked_units.to_d.positive?),
        note: "Taken off the value of the units given back, before the payment was made. It is not a line of the payment" }.compact
    end

    # ── Fee lines ────────────────────────────────────────────────────────────

    # H6, H7, E24 — the stored fee lines (the notice's own parser): Tax, Expense and Reinvestment come off, Income and
    # face value for redemption are added, Display Only is shown and not deducted. Grouped by name and type.
    def fee_lines
      groups = fee_structs.group_by { |fee| [fee.name, fee.fee_type] }
      shown = groups.first(MAX_FEE_LINES).map { |(name, type), entries| fee_line(name, type, entries) }
      hidden = groups.size - shown.size
      hidden.positive? ? shown + [{ label: "#{hidden} more fee lines on the notice", amount: nil }] : shown
    end

    # The payment's stored fee lines, parsed once
    def fee_structs = @fee_structs ||= @payment.build_fee_structs

    def fee_line(name, type, entries)
      cents = entries.sum(&:amount)
      cents = -cents if DEDUCTED.include?(type)
      latest = entries.map(&:date).max
      when_text = entries.size == 1 ? date(latest) : "#{entries.size} entries, up to #{date(latest)}"
      # E24 — Display Only changes nothing in net payable
      suffix = type == "Display Only" ? "; shown on the notice, not deducted" : ""
      { label: "#{name} (#{type}, #{when_text})#{suffix}", amount: money(cents, fund_currency) }
    end

    # Account entries counted into net payable whose lines were not stored (older payments): shown as one line
    def other_entries_line
      return [] if json_fields["ae_audit"].present? || @payment.net_of_account_entries_cents.to_d.zero?

      [line("Account entries added or taken off (lines not stored)", @payment.net_of_account_entries_cents)]
    end

    # A line of zero is dropped (its amount stays nil)
    def line(label, cents)
      return { label:, amount: nil } if cents.to_d.zero?

      { label:, amount: money(cents, fund_currency) }
    end

    # H6 — only worth saying when a Tax or Expense line is there
    def gross_vs_net
      return unless fee_structs.any? { |fee| %w[Tax Expense].include?(fee.fee_type) }

      "Tax and Expense lines reduce net payable, not gross payable"
    end

    # ── Around the amount ────────────────────────────────────────────────────

    # E19 — a folio in another currency: net payable in the folio's, and the rate used on the payment date
    def currency_detail
      return {} if folio_currency == fund_currency

      rate = @payment.exchange_rate
      { folio_currency:, folio_amount: money(@payment.folio_amount_cents, folio_currency),
        rate: rate && "1 #{fund_currency} = #{rate.rate.to_d.round(8).to_s('F').sub(/0+\z/, '')} #{folio_currency}",
        rate_date: date(rate&.as_of || @payment.payment_date) }.compact
    end

    # E26 — "either completed or not": the fixed sentence, the date, whether notified and the units
    def status
      { completed: @payment.completed, payment_date: date(@payment.payment_date), notified: @payment.notification_sent,
        units_redeemed: @payment.units_quantity.to_d.round(4).to_s("F").sub(/\.?0+\z/, ""),
        note: "A distribution payment is either marked completed or not; CapHive does not record part payments" }.compact
    end

    # E22 — the commitment's percentage moved after this payment was made; nothing re-shares an existing distribution
    def changed_since
      return unless %w[generated breakdown].include?(mode) && @commitment
      # D-G1 — an ICP share was never the commitment percentage, so a later change of it explains nothing
      return if mode == "breakdown" && breakdown["icp_entry"]

      then_pct = (mode == "breakdown" ? breakdown["pct_exact"] : @payment.percentage).to_d
      now_pct = @commitment.percentage.to_d
      return if (then_pct - now_pct).abs <= PERCENTAGE_TOLERANCE

      { percentage_then: format("%.2f%%", then_pct), percentage_now: format("%.2f%%", now_pct),
        why: "Commitments added or changed since; the payment keeps the share it was made with. Nothing works an existing distribution out again, and Recompute Fees redoes only the fee lines" }
    end

    # E23 — the latest edit of this payment's own figures after it was made, by whom and when
    def edited
      audit = payment_audits.find { |row| row.audited_changes.keys.intersect?(FIGURES.keys) && row.created_at > @payment.created_at }
      return {} unless audit

      changes = FIGURES.filter_map do |column, label|
        from, to = Array(audit.audited_changes[column]) if audit.audited_changes.key?(column)
        { figure: label, from: money(from, fund_currency), to: money(to, fund_currency) } if to
      end
      { edited: { by: audit.user&.full_name, on: date(audit.created_at), changes: }.compact }
    end

    # E7-style — the distribution's own Income, face value or reinvestment changed after this payment was made
    def distribution_changed
      audit = @dist.audits.where(action: "update").order(created_at: :desc).limit(AUDITS_READ).find do |row|
        row.created_at > @payment.created_at && row.audited_changes.keys.intersect?(FIGURES.keys)
      end
      return unless audit

      { on: date(audit.created_at), by: audit.user&.full_name,
        what: "The distribution's #{(audit.audited_changes.keys & FIGURES.keys).map { |key| FIGURES[key].downcase }.to_sentence} changed after this payment was made; payments are not worked out again" }.compact
    end

    def payment_audits
      @payment_audits ||= @payment.audits.where(action: "update").order(created_at: :desc).limit(AUDITS_READ).to_a
    end

    # E18 — a gross payable of 0 beside a net payable is an older payment that never stored one
    def gross_note
      return if @payment.gross_payable_cents.to_d.nonzero? || @payment.net_payable_cents.to_d.zero?

      "Gross payable was not stored for this older payment"
    end

    # Notes that change how the lines are read
    def note
      case mode
      when "stored_only" then "This distribution is older than its current layout, so only the payment's own figures are shown"
      when "uploaded" then "The amounts came from a payment upload; the stored percentage is the commitment's at upload time and was not used to share anything"
      when "transferred" then transfer_note
      when "breakdown" then breakdown_note
      else generated_note
      end
    end

    # E14, E16 — a zero share, and the ICP entry that is not stored
    def generated_note
      return "The commitment's share was 0%, so nothing was paid out of the distribution's totals" if @payment.percentage.to_d.zero?
      return unless @dist.distribution_on == "Investable Capital Percentage"

      "CapHive does not store which Investable Capital Percentage entry was used, or whether it fell back to the commitment percentage"
    end

    # D-G1, E16 — a zero share; the ICP entry used (with its link) or the fallback to the commitment percentage
    def breakdown_note
      # B2 decision 7 — name the ICP entry first, then say the share was 0 % (the 0 % came from that entry)
      if (entry = breakdown["icp_entry"])
        zero = ", which was 0%, so nothing was paid out of the distribution's totals" if breakdown["pct_exact"].to_d.zero?
        "The share is the Investable Capital Percentage entry of #{date(entry['reporting_date'].to_date)} (#{payment_entry_link(entry)})#{zero}"
      elsif breakdown["pct_exact"].to_d.zero?
        "The commitment's share was 0%, so nothing was paid out of the distribution's totals"
      elsif breakdown["fell_back_to_commitment_pct"]
        "There was no Investable Capital Percentage entry on or before #{date(breakdown['as_of'].to_date)}, so the commitment percentage (#{format('%.2f', breakdown['pct_exact'].to_d)}%) was used"
      end
    end

    # B2 decision 8 — the entry's key is [id, reporting_date], and the date is in the stored working
    def payment_entry_link(entry) = "/account_entries/#{entry['id']}?reporting_date=#{entry['reporting_date']}"

    # E21-style — the upload the amounts came from
    def upload_link
      "/import_uploads/#{@payment.import_upload_id}" if mode == "uploaded" && @payment.import_upload_id
    end

    # E25 — the payment this one was split off from
    def original_payment_link
      orig = json_fields["orig_id"]
      payment_link(orig) if mode == "transferred" && orig
    end

    def fund_currency = @dist.fund.currency

    def folio_currency = @commitment&.folio_currency.presence || fund_currency
  end
end
