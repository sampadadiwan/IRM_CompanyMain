# frozen_string_literal: true

# What has been charged for fees and fund bills, what the fund's ledger says was paid and when, what is still owed, and the payments still being
# approved (fund_fees, view owed). For users the ledger's own policy lets in; one fund's ledger at a time is switched on or not.
#
# Owed is the balance brought in by the ledger's opening journal, plus what was charged after it, less the approved payments. A payment names no
# quarter, so the oldest charge is taken as paid first. What a person typed on a payment is never returned (it may hold a bank account, a PAN or an
# email): a payment is known by its date, its amount and the ledger accounts it is booked to.
class FundFeeDues < FundFeeView
  KINDS = {
    "Management fee with its tax" => /\b(management|mgmt\.?|advisory)\s*fees?\b.*\bpayable\b|\bpayable\b.*\b(management|mgmt\.?|advisory)\s*fees?\b/i,
    "Other fund bills" => /\baccrued\s+(expenses?|liabilit)|\bexpenses?\s+payable\b/i
  }.freeze
  FEE = KINDS.keys.first
  # The fund's own entry, in funds that note the payment there and keep no ledger
  PAID_ENTRY = /\b(management|mgmt\.?|advisory)\s*fees?\s+paid\b/i
  WAITING = { "submitted" => "waiting for approval", "draft" => "still a draft" }.freeze
  MAX_WAITING = 50
  NO_LEDGER = "No payments are recorded: the fund keeps no ledger in CapHive"

  Line = Struct.new(:fund, :journal, :kind, :day, :reversal_of, :cents, :account)

  def call
    raise Refused, "Payments are in the fund's ledger, which is not open to you." unless ledger_open?

    data.asked_funds.flat_map { |id| KINDS.keys.filter_map { |kind| owed_row(id, kind) } } + waiting
  end

  private

  # The ledger's own rules: its area, and its policy for each fund (FundLedgerJournalPolicy#show?)
  def ledger_open? = McpAreas.open?(data.user, "fund_ledger")

  def ledger_funds = @ledger_funds ||= visible_funds.select { |fund| Pundit.policy(data.user, ::FundLedgerJournal.new(fund:, entity_id: fund.entity_id)).show? }.map(&:id)
  def visible_funds = data.visible(::Fund).where(id: funds.keys).includes(:entity)
  def journals = Pundit.policy_scope(data.user, ::FundLedgerJournal).where(fund_id: ledger_funds).unscope(:order)

  # The approved lines of the accounts that hold what is owed
  def lines
    @lines ||= journals.where(status: "approved", journal_date: ..today).joins(lines: :account).where(financial_statement_accounts: { account_type: "liability" })
                       .order(:journal_date, :id).pluck(:fund_id, :id, :kind, "fund_ledger_journals.journal_date", :reversal_of_id, "fund_ledger_journal_lines.amount_cents", "financial_statement_accounts.name").map { |values| Line.new(*values) }
  end

  # ---- Owed ------------------------------------------------------------------------------------------------------------------------------

  def owed_row(id, kind)
    return { fund: fund_name(id), fee_owed_for: kind, still_owed: nil, note: FEE_NOT_KNOWN } if kind == FEE && data.unknown_fee?(id)

    own = lines.select { |line| line.fund == id && line.account.match?(KINDS[kind]) }
    opening = own.find { |line| line.kind == "opening" }
    charged = charged_after(id, kind, opening&.day)
    paid = own.select { |line| payment?(line) }
    return entry_row(id, kind, charged) if paid.empty? && opening.nil?
    return if charged.empty? && paid.empty?

    owed = opening&.cents.to_d + charged.sum(&:last) + own.reject { |line| line.kind == "opening" }.sum { |line| line.cents.to_d }
    last_charge = charged.map(&:first).max
    since = paid.select { |line| last_charge && line.day > last_charge }
    { fund: fund_name(id), fee_owed_for: kind, last_charged: amount(latest(charged), id), last_charged_to: last_charge, paid_for_that_period: (since.any? ? amount(-since.sum { |line| line.cents.to_d }, id) : "nothing recorded"), last_paid: (amount(-paid.last.cents.to_d, id) if paid.any?), last_paid_on: paid.last&.day,
      still_owed: amount(owed, id), status: nil, note: owed_note(kind, paid.last, last_charge) }
  end

  # Money that left the bank and was not taken back since. A journal or a reversal that lowers the account changes what is owed, and paid nobody
  def payment?(line) = line.kind == "payment" && line.cents.to_d.negative? && reversed.exclude?(line.journal)
  def reversed = @reversed ||= lines.filter_map(&:reversal_of).to_set

  def owed_note(kind, last, charged_to)
    sentence(("The last payment, on #{date(last.day)}, was before the latest charge of #{date(charged_to)}, so it was for an earlier one" if last && charged_to && last.day <= charged_to),
             ("Every fund bill entered counts as owed until a payment is recorded, also one on no ledger account, which the balance sheet leaves out" if kind != FEE), "What was charged is from the account entries, what was paid is from the fund's ledger; neither is the bank statement")
  end

  # [day, cents] charged after the opening balance, which already holds what was owed before it
  def charged_after(id, kind, opening)
    rows = kind == FEE ? fee_charges : bill_charges
    rows.select { |fund, day, _| fund == id && (opening.nil? || day > opening) }.map { |_, day, cents| [day, cents] }
  end

  # What was charged on the last day it was charged; for bills, in that quarter
  def latest(charged)
    last = charged.map(&:first).max
    last && charged.select { |day, _| day.beginning_of_quarter == last.beginning_of_quarter }.sum(&:last)
  end

  # The investors' entries, and what of a management fee entered as a bill was not shared out to them
  def fee_charges = @fee_charges ||= data.fee_rows(FundFeePeriod::START..today, :reporting_date).map { |fund, _, day, cents| [fund, day, cents] } + bills.first.map { |bill| bill.values_at(:fund_id, :day, :cents) }
  def bills = @bills ||= FundFeeBills.new(data, FundFeePeriod::START..today).then { |list| list.all.partition { |bill| list.fee_bill?(bill[:fund_id], bill[:name]) } }
  def bill_charges = bills.last.map { |bill| bill.values_at(:fund_id, :day, :cents) }

  # A fund with no such ledger account: its own entries may say the fee was paid
  def entry_row(id, kind, charged)
    return if kind != FEE || charged.empty?

    paid = paid_entries.select { |fund, *| fund == id }
    base = { fund: fund_name(id), fee_owed_for: kind, last_charged: amount(latest(charged), id), last_charged_to: charged.map(&:first).max }
    return base.merge(still_owed: nil, note: NO_LEDGER) if paid.empty?

    last = paid.pluck(2).max
    # "Management Fee Paid" beside another name for it: which is the payment is not known
    return base.merge(still_owed: nil, note: "Payments are stored under several names and are not added: #{paid.map(&:second).uniq.join(', ')}") if paid.map(&:second).uniq.many?

    base.merge(last_paid: amount(paid.select { |row| row[2] == last }.sum(&:last), id), last_paid_on: last, still_owed: amount(charged.sum(&:last) - paid.sum(&:last), id), note: "Payments are the fund's own entries named #{paid.first[1]}; it keeps no ledger in CapHive")
  end

  def paid_entries
    @paid_entries ||= begin
      names = data.all_names.grep(PAID_ENTRY).grep_v(FundFeeBills::AGAIN)
      names.empty? ? [] : data.grouped(data.period_entries(names, FundFeePeriod::START..today).where(capital_commitment_id: nil), :reporting_date)
    end
  end

  # ---- Payments still being approved -----------------------------------------------------------------------------------------------------

  # A journal that moves no money, such as an auditor's adjustment, is not a payment
  def waiting
    open = journals.where(status: WAITING.keys, kind: "payment").order(journal_date: :desc, id: :desc).limit(MAX_WAITING + 1).pluck(:id, :fund_id, :journal_date, :status)
    booked = ::FundLedgerJournalLine.joins(:account).where(fund_ledger_journal_id: open.map(&:first)).unscope(:order)
                                    .pluck(:fund_ledger_journal_id, "financial_statement_accounts.account_type", "financial_statement_accounts.name", :amount_cents).group_by(&:first)
    open.first(MAX_WAITING).each_with_index.map do |(id, fund, day, status), index|
      bank, other = booked.fetch(id, []).partition { |line| line[1] == "asset" }
      { fund: fund_name(fund), fee_owed_for: "Payment not approved", booked_to: other.pluck(2).uniq.join(", ").presence, not_approved_amount: amount(bank.sum { |line| line.last.to_d.abs }, fund), dated: day,
        status: WAITING[status], view_link: "/fund_ledger_journals/#{id}", note: ("Only the newest #{MAX_WAITING} are listed" if index.zero? && open.size > MAX_WAITING) }
    end
  end
end
