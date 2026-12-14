# fund-ledger-simplify phase 4 (mocks/simplify/05_journals.html, README K6, K7, K10, D5): the journal vouchers' list,
# form and confirm popups — voucher-type badges, "What happened?" choices, the effect of a journal in words, and the
# action-summary cards for Approve / Reject / Reverse.
module FundLedgerJournalsUiHelper
  # Voucher type → [icon, tint]. Payment = money left the bank, Receipt = money came in, Journal = no money moved,
  # Contra = between two of the fund's bank accounts (theme colours only)
  VOUCHER_STYLES = {
    "payment" => %w[ti-arrow-up-right success], "receipt" => %w[ti-arrow-down-left info], "journal" => %w[ti-arrows-left-right secondary],
    "contra" => %w[ti-transfer secondary], "opening" => %w[ti-flag secondary], "reversal" => %w[ti-arrow-back-up secondary]
  }.freeze

  # "What happened?" (K6): [key, icon, voucher type, debit side, credit side, narration]. A side is a system account kind
  # ("bank"), [pattern, account type] to find one of the fund's own accounts by name, or nil (the user picks it).
  # "correct" opens the reversal picker instead of filling lines; "other" leaves every line to the user.
  JOURNAL_CHOICES = [
    ["fee_paid", "ti-user-dollar", "payment", "fee_payable", "bank", "Management fee paid to the manager"],
    ["tax_deposited", "ti-receipt-tax", "payment", "tds_payable", "bank", "{tax_deposit}"],
    ["carry_paid", "ti-gift", "payment", [/carry/i, "liability"], "bank", "Carry paid to the manager"],
    ["other_fees_paid", "ti-receipt-2", "payment", "other_fees", "bank", "Other fees paid onward"],
    ["bill_paid", "ti-file-invoice", "payment", nil, "bank", "Bill paid"],
    ["dividend_received", "ti-coin", "receipt", "bank", [/dividend/i, "income"], "Dividend received"],
    ["contra", "ti-transfer", "contra", nil, "bank", "Moved between bank accounts"],
    ["accrued", "ti-clock-dollar", "journal", nil, [/accrued/i, "liability"], "Bill owed"],
    ["correct", "ti-arrow-back-up", "journal", nil, nil, nil],
    ["other", "ti-dots", "journal", nil, nil, nil]
  ].freeze

  # A kind's voucher-type badge, e.g. [↗ Payment] in green; a pre-D5 Adjustment shows as Journal (L10)
  def fl_voucher_badge(kind, id: nil)
    type = kind.to_s == "adjustment" ? "journal" : kind.to_s
    icon, tint = VOUCHER_STYLES.fetch(type, %w[ti-notebook secondary])
    tag.span(safe_join([tag.i(class: "ti #{icon}"), FundLedgerJournal.kind_label(type)], " "), class: "badge bg-#{tint}-subtle text-#{tint}", id:)
  end

  # The list's tabs, in order (K7): [view, icon, label]; "Needs my approval" only for approvers
  def fl_journal_views(approver)
    views = [["mine", "ti-pencil", "My drafts"], ["waiting", "ti-clock", "Waiting for approval"],
             ["approved", "ti-circle-check", "Approved"], ["all", "ti-list", "All"]]
    approver ? [["needs_approval", "ti-inbox", "Needs my approval"]] + views : views
  end

  # A journal's lines in words, for the list's muted line: "Management fee payable down · HDFC Current A/c 0123 down".
  # lines = [[account name, account type, amount_cents in the account's natural sign]] — positive raises the account
  def fl_journal_effect(lines)
    Array(lines).map { |name, _type, cents| "#{name} #{cents.to_d.negative? ? 'down' : 'up'}" }.join(" · ")
  end

  # The "What happened?" choices this fund can use: [key, icon, label, help, voucher type, debit id, credit id, narration].
  # accounts = the fund's FinancialStatementAccounts; system_ids = { kind => account id }
  def fl_journal_choices(system_ids, accounts)
    by_id = accounts.index_by(&:id)
    find = lambda do |side|
      case side
      when String then system_ids[side]
      when Array then accounts.find { |a| a.account_type == side[1] && a.name.match?(side[0]) }&.id
      end
    end
    JOURNAL_CHOICES.map do |key, icon, type, debit, credit, narration|
      debit_id = find.call(debit)
      credit_id = find.call(credit)
      [key, icon, fl_journal_choice_label(key), fl_journal_choice_help(key, by_id[debit_id], by_id[credit_id]), type, debit_id, credit_id,
       narration && fl_fill(narration).upcase_first]
    end
  end

  # The choice's label in plain words, with the site's tax word ("Deposited TDS" · "Deposited withholding tax")
  def fl_journal_choice_label(key)
    { "fee_paid" => "Paid the manager", "tax_deposited" => "Deposited #{fl_t(:tax_withheld)}", "carry_paid" => "Paid carry",
      "other_fees_paid" => "Paid other fees onward", "bill_paid" => "Paid a bill", "dividend_received" => "Received a dividend",
      "contra" => "Moved money", "accrued" => "A bill is owed", "correct" => "Correct a mistake", "other" => "Something else" }.fetch(key)
  end

  # One line under the choice: what it clears or does, in the fund's own account names when it has them
  def fl_journal_choice_help(key, debit, credit)
    case key
    when "fee_paid", "tax_deposited", "carry_paid", "other_fees_paid" then debit ? "clears #{debit.name}" : "clears what is owed"
    when "bill_paid" then "an expense, from #{credit&.name || 'the bank'}"
    when "dividend_received" then "or interest, from a portfolio company"
    when "contra" then "between two of the fund's bank accounts"
    when "accrued" then "an expense owed#{" in #{credit.name}" if credit}"
    when "correct" then "reverse an approved #{fl_t(:journal).downcase}"
    else "type the lines yourself"
    end
  end

  # Approve popup (point 4): counts in the period's figures / can't be edited afterwards / the preparer is told
  def fl_journal_approve_summary(journal, preparer_names)
    fs_action_summary([
                        ["blue", "ti-chart-bar", "Counts in the period's figures",
                         "From #{l(journal.journal_date)}; regenerate draft statements covering that date to see it"],
                        ["grey", "ti-lock", "Can't be edited afterwards",
                         "To undo it, Reverse it: that makes a new #{fl_t(:journal).downcase}, which needs approval too"],
                        ["green", "ti-bell", "#{preparer_names.presence || 'The preparer'} is told", "An email and an in-app alert"]
                      ], intro_action: "Approve")
  end

  # Reject popup: back to draft, the reason goes to the preparer, they fix it and send it again
  def fl_journal_reject_summary(preparer_names)
    fs_action_summary([
                        ["amber", "ti-arrow-back-up", "Goes back to Draft", "It doesn't count in statements"],
                        ["blue", "ti-message", "#{preparer_names.presence || 'The preparer'} sees your reason", "An email and an in-app alert"],
                        ["grey", "ti-pencil", "They fix it and send it again", "It then needs approval as before"]
                      ], intro_action: "Reject")
  end

  # Reverse popup: a new draft the other way round; this one never changes; someone else approves the reversal
  def fl_journal_reverse_summary(journal)
    fs_action_summary([
                        ["blue", "ti-copy", "A new draft, every line the other way round", "It undoes this #{fl_t(:journal).downcase} once approved"],
                        ["grey", "ti-lock", "#{fl_t(:journal_abbr)} ##{journal.id} itself never changes", "Both stay in the list, as the audit trail"],
                        ["amber", "ti-user-check", "Someone else approves the reversal", "It counts only once approved"]
                      ], intro_action: "Create reversal")
  end
end
