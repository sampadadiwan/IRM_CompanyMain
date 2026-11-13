# The ledger Setup wizard's steps and where a fund is in them (openspec/changes/fund-ledger-derived,
# mocks/setup_wizard.html). Worked out from the fund's own data every time — nothing about the wizard is stored — so
# leaving and coming back reopens at the right step ("Continue setup — step 3 of 6"):
#   accounts         — the fund has statement accounts
#   system_accounts  — every system account it needs is set (FundLedgerSwitchCheck#gaps)
#   offsets          — every income / expense account has an offset account (FundLedgerSwitchCheck#unruled)
#   start_date       — the ledger start date is set
#   opening          — the opening balance is sent for approval or approved (decision B: the review step can be
#                      reached while it waits; Switch on stays off until it is approved)
#   review           — the ledger is switched on
# Worked examples W1–W8 — features/funds/fund_ledger/setup_wizard.feature
class FundLedgerSetupProgress
  # [key, label, icon] in order
  STEPS = [
    ["accounts", "Accounts", "ti-list-details"],
    ["system_accounts", "System accounts", "ti-link"],
    ["offsets", "Offset accounts", "ti-arrows-exchange"],
    ["start_date", "Start date & bank", "ti-calendar-event"],
    ["opening", "Opening balance", "ti-flag"],
    ["review", "Review & switch on", "ti-player-play"]
  ].freeze
  KEYS = STEPS.map(&:first).freeze

  attr_reader :check, :setting, :fund

  def initialize(fund, setting, check = nil)
    @fund = fund
    @setting = setting
    @check = check || FundLedgerSwitchCheck.new(fund, setting)
  end

  # The opening balance journal (one per fund), or nil
  def opening
    return @opening if defined?(@opening)

    @opening = FundLedgerJournal.where(fund_id: fund.id, kind: "opening").first
  end

  def done?(key)
    case key
    when "accounts" then FinancialStatementAccount.exists?(fund_id: fund.id)
    when "system_accounts" then done?("accounts") && check.gaps.empty?
    when "offsets" then done?("accounts") && check.unruled.empty?
    when "start_date" then setting.go_live_date.present?
    when "opening" then opening.present? && (opening.submitted? || opening.approved?)
    when "review" then setting.enabled
    else false
    end
  end

  # The first step not done (review once everything before it is)
  def current
    @current ||= KEYS.find { |key| !done?(key) } || "review"
  end

  # 1-based position of a step
  def number(key) = KEYS.index(key).to_i + 1

  def done_count = KEYS.count { |key| done?(key) }

  def next_step(key) = KEYS[KEYS.index(key).to_i + 1]

  def previous_step(key)
    index = KEYS.index(key).to_i
    index.zero? ? nil : KEYS[index - 1]
  end
end
