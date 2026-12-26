# ⑧ What the Borrowing view and its popups say.
# Worked examples H72, H73, E63, E64 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
module FundBorrowingHelper
  # Which action fits what happened, in every borrowing popup
  BORROWING_GUIDE = [
    ["The lender sent the fund money", "Record draw"],
    ["The fund paid the lender back, or paid interest", "Record repayment"],
    ["A draw or repayment was typed wrongly, or never happened", "Reverse it with a reason, then record it again"],
    ["The lender changed the limit, the rate or the last day to draw", "Change facility"],
    ["The fund lent money to a borrower", "Not here. Open the loan and choose Record draw there"]
  ].freeze

  def fund_borrowing?(fund)
    return @fund_borrowing if defined?(@fund_borrowing)

    @fund_borrowing = FundFacility.any_for?(fund)
  end

  # The Borrowing pill, or nothing (E64)
  def fund_borrowing_screen(fund, embedded)
    fund_borrowing?(fund) ? { "borrowing" => ["Borrowing", "ti-arrows-exchange", fund_fund_facilities_path(fund, embedded:)] } : {}
  end

  # A link that loads its form into the popup of fund_facilities/_modal
  def fund_borrowing_link(label, path, icon:, id: nil, colour: "primary", small: true, tip: nil)
    tooltip = tip ? { bs_toggle: "tooltip", bs_title: tip } : {}
    link_to path, id:, class: "btn #{'btn-sm ' if small}btn-outline-#{colour} d-inline-flex align-items-center gap-1 text-nowrap", data: { turbo_frame: "fund_borrowing_frame", **tooltip } do
      safe_join([tag.i(class: "ti #{icon}"), label])
    end
  end

  # The fund's currency first, then the others the firm uses, as for a loan
  def fund_borrowing_currencies(fund) = ([fund.currency] | fund.entity.currency_list).select { |code| Loan.currency_supported?(code) }

  # "5000000" for a number field, or nil for none
  def fund_borrowing_major(cents) = cents.to_d.positive? ? (cents.to_d / 100).to_s("F").delete_suffix(".0") : nil

  def fund_borrowing_badge(draw)
    colour, label = if !draw.live? then %w[secondary Reversed]
                    elsif draw.repaid_on then %w[success Repaid]
                    elsif draw.due_on && draw.due_on < Time.zone.today then ["danger", "#{pluralize((Time.zone.today - draw.due_on).to_i, 'day')} late"]
                    elsif draw.repaid_cents.positive? then ["warning", "Part repaid"]
                    else %w[info Owed]
                    end
    tag.span(label, class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # "Reversed on 02/03/2027 by Anita Das: typed twice"
  def fund_reversed_words(record) = "Reversed on #{l(record.reversed_at.to_date)} by #{record.reversed_by&.full_name}: #{record.reversal_reason}"

  def fund_borrowing_guide
    rows = BORROWING_GUIDE.map { |what, action| tag.tr(tag.td(what) + tag.td(action)) }
    tag.details(class: "mt-3") do
      tag.summary("Which action should I use?") +
        tag.div(class: "table-responsive mt-2") do
          tag.table(class: "table table-bordered align-middle mb-0") { tag.thead(tag.tr(tag.th("What happened") + tag.th("What to do"))) + tag.tbody(safe_join(rows)) }
        end
    end
  end

  # Said in every popup, as the first question is always about the books
  def fund_books_unchanged = ["grey", "ti-book", "The fund's books and value don't change", "Record the bank entry in the ledger as you do today. Loans, returns and what investors see stay the same"]

  def fund_facility_summary(facility)
    fs_action_summary([
                        ["blue", "ti-arrows-exchange", facility.persisted? ? "The new limit applies from now" : "Borrowing appears beside Credit", "Draws and repayments are recorded there"],
                        ["amber", "ti-lock", "No draw can go over the limit", "Draws already recorded stay as they are"],
                        fund_books_unchanged
                      ], intro_action: facility.persisted? ? "Save" : "Add facility")
  end

  def fund_draw_summary
    fs_action_summary([
                        ["blue", "ti-building-bank", "The fund owes the lender this amount more", "What is available on the facility falls by the same"],
                        ["amber", "ti-calendar-due", "You are reminded 7 days before Repay by", "In What needs attention, on the Overview"],
                        ["green", "ti-shield-check", "Your compliance packs see it", "At their next run, if a pack limits borrowing"],
                        fund_books_unchanged
                      ], intro_action: "Save draw")
  end

  def fund_repayment_summary
    fs_action_summary([
                        ["green", "ti-building-bank", "The fund owes less, by the amount repaid", "The same amount can be drawn again. Interest doesn't reduce what is owed"],
                        ["blue", "ti-calendar-check", "Days used stop on the day all of it is repaid", "A part payment doesn't stop them"],
                        fund_books_unchanged
                      ], intro_action: "Save repayment")
  end

  def fund_draw_reversal_summary(draw)
    fs_action_summary([
                        ["green", "ti-building-bank", "#{loan_money(draw.owed_cents, draw.currency)} is no longer owed", "It can be drawn again"],
                        ["blue", "ti-shield-check", "Compliance stops counting it", "From the next run. Earlier results stay as they were"],
                        ["grey", "ti-list-details", "The draw stays listed as reversed", "With your name and reason"]
                      ], intro_action: "Reverse draw")
  end

  def fund_repayment_reversal_summary(repayment)
    draw = repayment.fund_borrowing
    fs_action_summary([
      (["red", "ti-building-bank", "#{loan_money(repayment.amount_cents, draw.currency)} is owed to #{draw.lender_name} again", "What is available falls by the same"] if repayment.amount_cents.positive?),
      (["amber", "ti-calendar", "Days used go on counting", "From #{l(draw.drawn_on)}, as if it had not been repaid"] if repayment.amount_cents.positive? && draw.repaid_on),
      (["red", "ti-coins", "#{loan_money(repayment.interest_cents, draw.currency)} of interest is taken off", "From the interest paid on this draw"] if repayment.interest_cents.positive?),
      ["grey", "ti-list-details", "The repayment stays listed as reversed", "With your name and reason"]
    ].compact, intro_action: "Reverse repayment")
  end
end
