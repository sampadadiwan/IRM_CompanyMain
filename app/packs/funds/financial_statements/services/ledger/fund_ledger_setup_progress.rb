# The ledger Setup wizard's questions and where a fund is in them (openspec/changes/fund-ledger-simplify K9 / D2,
# mocks/simplify/07_setup.html). Four questions instead of the six steps of fund-ledger-derived. Worked out from the
# fund's own data every time — nothing about the wizard is stored — so leaving and coming back reopens at the right one:
#   accounts — Q1 Which accounts?                         the fund has statement accounts
#   bank     — Q2 Your bank, and is each bill paid or owed? every system account it needs is set (gaps) and every income /
#                                                          expense account has an offset account (unruled)
#   opening  — Q3 Books beginning from, opening balances   the start date is set and the opening balance is sent for
#                                                          approval or approved (Switch on still waits for the approval)
#   review   — Q4 Anything counted twice?                  the ledger is switched on
# The keys "opening" and "review" are the old step keys, and LEGACY maps the others, so links in old emails,
# notifications and bookmarks (?step=system_accounts …) still land on the right question.
# Worked examples W1–W8 — features/funds/fund_ledger/setup_wizard.feature
class FundLedgerSetupProgress
  # [key, label, icon] in order — the label is the question as the wizard asks it
  STEPS = [
    ["accounts", "Which accounts?", "ti-list-details"],
    ["bank", "Your bank, and is each bill paid or owed?", "ti-building-bank"],
    ["opening", "Books beginning from, and opening balances", "ti-calendar-event"],
    ["review", "Anything counted twice?", "ti-player-play"]
  ].freeze
  KEYS = STEPS.map(&:first).freeze

  # The six-step wizard's keys → the question that now asks them
  LEGACY = {
    "system_accounts" => "bank", "offsets" => "bank", "start_date" => "opening"
  }.freeze

  # A ?step= value as one of KEYS: a current key as it is, an old one mapped, anything else nil
  def self.normalize(step)
    key = step.to_s
    return key if KEYS.include?(key)

    LEGACY[key]
  end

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
    when "accounts" then accounts?
    when "bank" then accounts? && check.gaps.empty? && check.unruled.empty?
    when "opening" then setting.go_live_date.present? && opening.present? && (opening.submitted? || opening.approved?)
    when "review" then setting.enabled
    else false
    end
  end

  # The first question not done (the last one once everything before it is)
  def current
    @current ||= KEYS.find { |key| !done?(key) } || KEYS.last
  end

  # 1-based position of a question
  def number(key) = KEYS.index(key).to_i + 1

  def done_count = KEYS.count { |key| done?(key) }

  def next_step(key) = KEYS[KEYS.index(key).to_i + 1]

  def previous_step(key)
    index = KEYS.index(key).to_i
    index.zero? ? nil : KEYS[index - 1]
  end

  private

  def accounts?
    return @accounts if defined?(@accounts)

    @accounts = FinancialStatementAccount.exists?(fund_id: fund.id)
  end
end
