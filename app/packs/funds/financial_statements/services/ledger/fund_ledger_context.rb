# ① → ⑤ ⑥ The ledger configuration of one fund for one statement period, or nil when the ledger doesn't count:
#   nil — permission off, ledger off, no go-live, or the period ends before go-live (E2, E15, E16)
#   raises SpansGoLive — the period starts before go-live and ends on/after it (X8; Generate refuses it)
# Two small queries (setting; system accounts + account settings). Read only.
# Worked examples E2, E15, E16, X8 — openspec/changes/fund-ledger-derived/business-rules.md
class FundLedgerContext
  # X8: generating a period that straddles go-live
  class SpansGoLive < StandardError
    attr_reader :go_live_date

    def initialize(go_live_date)
      @go_live_date = go_live_date
      super("This period starts before the #{FundLedgerTerms.t(:ledger_start).downcase} (#{I18n.l(go_live_date)}). " \
            "Generate up to #{I18n.l(go_live_date - 1)}, or from #{I18n.l(go_live_date)}.")
    end
  end

  attr_reader :fund, :setting

  def self.for(fund, start_date:, end_date:)
    setting = FundLedgerSetting.find_by(fund_id: fund.id)
    # E15 / E2: ledger off, or the entity no longer offers it → statements only, no ledger query after this
    return nil unless setting&.active?
    # E16: a statement ending before go-live is computed statements-only
    return nil if end_date < setting.go_live_date
    # X8: a period that starts before go-live and ends after it can't be built either way
    raise SpansGoLive, setting.go_live_date if start_date < setting.go_live_date

    new(fund, setting)
  end

  def initialize(fund, setting)
    @fund = fund
    @setting = setting
  end

  delegate :go_live_date, to: :setting

  # D4: every ledger figure is value(date) − value(go-live eve)
  def base_date = setting.go_live_eve

  def fee_treatment = setting.drawdown_fee_treatment

  # System accounts: { "bank" => account_id, … }
  def system_accounts
    @system_accounts ||= FundLedgerSystemAccount.where(fund_id: fund.id).pluck(:kind, :financial_statement_account_id).to_h
  end

  # The account id of one system account ("bank" → the fund's Bank), nil when not set
  def system_account_id(kind)
    system_accounts[kind.to_s]
  end

  # { account_id => settles_against_account_id }
  def settles
    @settles ||= FundLedgerAccountSetting.where(fund_id: fund.id).where.not(settles_against_account_id: nil)
                                         .pluck(:financial_statement_account_id, :settles_against_account_id).to_h
  end

  def settles_against(account_id)
    settles[account_id]
  end
end
