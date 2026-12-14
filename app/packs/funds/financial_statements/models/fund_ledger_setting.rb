# ① One row per fund: whether the fund keeps the derived ledger, from which go-live date, how fees called with
# capital are treated, and which account entry is the bank statement balance for the cash check.
# Nothing here is a figure; the ledger's figures are always derived (design D1).
# Worked examples E3, E4, X9 — openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerSetting < ApplicationRecord
  # Fees called with capital: part of investors' capital (default), or collected for the manager (to Fee payable)
  FEE_TREATMENTS = { "capital" => "Part of investors' capital", "manager" => "Collected for the manager" }.freeze

  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  attr_readonly :entity_id, :fund_id

  validates :fund_id, uniqueness: true
  validates :drawdown_fee_treatment, inclusion: { in: FEE_TREATMENTS.keys }
  validates :bank_statement_entry_type, length: { maximum: 60 }
  validates :bank_statement_entry_name, length: { maximum: 125 }
  validate :go_live_at_financial_year_start
  validate :go_live_fixed_while_on
  validate :enabled_needs_go_live

  # The ledger counts for this fund only when its entity offers the feature and the fund has it switched on.
  # E2: the permission turned off while the fund is on → treated as off; `enabled` is kept for when it's back.
  def active?
    enabled && go_live_date.present? && fund.entity.permissions.enable_fund_ledger?
  end

  # The day before go-live: every ledger figure is measured from here (D4); the opening journal is dated here
  def go_live_eve
    go_live_date && (go_live_date - 1)
  end

  def bank_statement_configured?
    bank_statement_entry_type.present? && bank_statement_entry_name.present?
  end

  def fee_treatment_label
    FEE_TREATMENTS[drawdown_fee_treatment]
  end

  private

  # E3 / E4: go-live is the first day of the fund's financial year, so year-to-date columns never start before it (D5)
  def go_live_at_financial_year_start
    return if go_live_date.blank?

    fs_setting = FinancialStatementSetting.find_by(fund_id:) || FinancialStatementSetup.default_setting(fund)
    start = fs_setting.fiscal_year_start(go_live_date)
    return if start == go_live_date

    # E3: the message suggests the next financial-year start in the user's date format
    errors.add(:base, "#{FundLedgerTerms.t(:ledger_start)} must be the first day of a financial year (e.g. #{I18n.l(start.next_year)})")
  end

  # X9: changing go-live while the ledger is on would silently move every figure; switch off first.
  # Review #1: once an opening balance is approved it is dated on this go-live's eve — moving go-live would drop it
  # (later go-live) or turn it into a movement (earlier go-live), so go-live stays put.
  def go_live_fixed_while_on
    return unless persisted? && will_save_change_to_go_live_date?

    if enabled_was
      errors.add(:base, "Switch the ledger off to change the #{FundLedgerTerms.t(:ledger_start).downcase}")
    elsif go_live_date_was && FundLedgerJournal.approved.exists?(fund_id:, kind: "opening")
      errors.add(:base, "An approved opening balance is dated #{I18n.l(go_live_date_was - 1)}, so the #{FundLedgerTerms.t(:ledger_start).downcase} stays #{I18n.l(go_live_date_was)}")
    end
  end

  def enabled_needs_go_live
    errors.add(:base, "Choose the #{FundLedgerTerms.t(:ledger_start).downcase} before switching the ledger on") if enabled && go_live_date.blank?
  end
end
