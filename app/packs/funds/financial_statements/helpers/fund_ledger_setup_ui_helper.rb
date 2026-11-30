# The four-question ledger Setup wizard's one-line summaries (openspec/changes/fund-ledger-simplify K9, mocks/simplify/
# 07_setup.html): a question that isn't open shows as one line — what was answered, or what it still needs — with Change.
# Reads only what the wizard already loaded (@accounts, @check, @setting, @progress): no figures are worked out here.
module FundLedgerSetupUiHelper
  # The answer so far to one question, in a few words
  def fl_setup_summary(key, fund:, setting:, progress:, check:, accounts:)
    case key
    when "accounts" then fl_setup_accounts_summary(accounts)
    when "bank" then fl_setup_bank_summary(check, accounts)
    when "opening" then fl_setup_opening_summary(fund, setting, progress)
    when "review" then fl_setup_review_summary(setting, check)
    end
  end

  private

  # "21 accounts on the statements"
  def fl_setup_accounts_summary(accounts)
    return "No accounts yet" if accounts.empty?

    "#{pluralize(accounts.size, 'account')} on the statements"
  end

  # "HDFC Current A/c 0123 · 5 paid from the bank, 1 owed" (or what is still missing)
  def fl_setup_bank_summary(check, accounts)
    bank = check.system_accounts["bank"]&.account
    parts = [bank ? bank.name : "No #{FundLedgerSystemAccount.label('bank')} account yet"]
    parts << "#{pluralize(check.gaps.size, 'job')} without an account" if check.gaps.any?
    bank_id = bank&.id
    settles = FundLedgerAccountSetting.where(fund_id: accounts.first&.fund_id).where.not(settles_against_account_id: nil)
                                      .pluck(:settles_against_account_id)
    if check.unruled.any?
      parts << "#{pluralize(check.unruled.size, 'account')} not answered"
    elsif settles.any?
      paid = settles.count(bank_id)
      parts << "#{paid} paid from the bank, #{settles.size - paid} owed"
    end
    parts.join(" · ")
  end

  # "From 01/04/2026 · opening balances approved by Ravi" — kept short: the one line must stay one line
  def fl_setup_opening_summary(_fund, setting, progress)
    return "Not answered yet" if setting.go_live_date.blank?

    opening = progress.opening
    state = if opening.nil? then "opening balances not entered"
            elsif opening.approved? then "opening balances approved#{" by #{opening.approved_by.full_name}" if opening.approved_by}"
            elsif opening.submitted? then "opening balances waiting for approval"
            else "opening balances in draft"
            end
    "From #{l(setting.go_live_date)} · #{state}"
  end

  # "On from 01/04/2026", or how many things are left before Switch on
  def fl_setup_review_summary(setting, check)
    return "#{FundLedgerTerms.t(:ledger)} on from #{l(setting.go_live_date)}" if setting.enabled
    return "Nothing counted twice; ready to switch on" if check.blocker_items.empty?

    conflicts = check.conflicts.size
    [("#{pluralize(conflicts, 'figure')} counted twice" if conflicts.positive?),
     ("#{pluralize(check.blocker_items.size - (conflicts.positive? ? 1 : 0), 'other thing')} before Switch on" if check.blocker_items.size > (conflicts.positive? ? 1 : 0))].compact.join(" · ")
  end
end
