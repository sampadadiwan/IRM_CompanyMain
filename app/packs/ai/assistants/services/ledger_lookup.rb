# frozen_string_literal: true

# One fund's double-entry books and its financial statements, as stored (the fund_ledger lookup).
#
# Why it exists (Dec 27, 2026): nothing told Jarvis which funds keep a ledger, what an account stood at, what moved through the bank, who may
# approve a journal, or what a statement says. The Support Assistant had the checks and the journals apart, and no figure of a statement.
#
# Read only. Balances and statements are the figures the last generation or the lock stored: nothing is recalculated here, so a statement that was
# never generated is said to be missing. An account's movements are read from the same transactions the ledger's own screens show.
class LedgerLookup
  VIEWS = { "status" => LedgerViewStatus, "balances" => LedgerViewBalances, "movements" => LedgerViewMovements, "journals" => LedgerViewJournals,
            "statement" => LedgerViewStatement }.freeze
  # What each view reads of the arguments: an answer that ignored one would be taken as the answer to it
  TAKES = { "status" => %i[period_end], "balances" => %i[period_end], "movements" => %i[account from_date to_date], "journals" => %i[status from_date to_date],
            "statement" => %i[statement period_end line] }.freeze

  # The fund's own staff: never an investor, an advisor or a relationship manager, who sees some investors only
  def self.for?(user) = ComplianceAccess.employee?(user) && !user.has_cached_role?(:rm)

  def initialize(user:, view:, fund_id: nil, **asked)
    @user = user
    @view = view.to_s
    @fund_id = fund_id
    @asked = asked.compact_blank
  end

  # @return [Hash] fund, dates, state, summary and rows, or { error: }
  def call
    return { error: "view must be one of: #{VIEWS.keys.join(', ')}." } unless VIEWS.key?(@view)

    unread = @asked.keys - TAKES[@view]
    return { error: "view #{@view} does not take #{unread.join(', ')}. It takes: #{TAKES[@view].join(', ')}." } if unread.any?
    return { error: "view #{@view} is about one fund: pass fund_id, from list_funds." } if @fund_id.blank? && @view != "status"

    VIEWS[@view].new(user: @user, fund_id: @fund_id, **@asked).call
  rescue LedgerView::Refused => e
    { error: e.message }
  rescue Date::Error
    { error: "Dates are written YYYY-MM-DD." }
  end
end
