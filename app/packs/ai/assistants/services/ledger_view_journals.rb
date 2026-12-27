# frozen_string_literal: true

# A fund's journals: what each is for, who prepared it, who may approve it, why it was sent back, and what it would do to the fund's value and its
# bank (fund_ledger, view journals). What waits is listed whatever its date, and first.
class LedgerViewJournals < LedgerView
  STATES = { "draft" => "draft", "submitted" => "waiting for approval", "approved" => "approved" }.freeze
  SENT_BACK = "sent back, a draft again"

  def call
    context
    check_asked
    { fund: fund.name, from_date: from, to_date: to, summary:, **limited(rows, counts.values.sum), note: notes }.compact
  end

  private

  def from = @from ||= day(asked[:from_date])
  def to = @to ||= day(asked[:to_date])

  def check_asked
    raise Refused, "status must be one of: #{STATES.keys.join(', ')}." if asked[:status] && !STATES.key?(asked[:status].to_s)
    raise Refused, "from_date is after to_date." if from && to && from > to
  end

  def matching
    found = visible(::FundLedgerJournal).where(fund_id: fund.id).unscope(:order)
    found = found.where(status: asked[:status].to_s) if asked[:status]
    from || to ? found.where(journal_date: from..to) : found
  end

  # One more than is shown, to know that there are more
  def journals
    @journals ||= matching.includes(:approved_by, :reversal_of, lines: :account).order(Arel.sql("CASE WHEN fund_ledger_journals.status = 'approved' THEN 1 ELSE 0 END"), journal_date: :desc, id: :desc)
                          .limit(MAX_LINES + 1).to_a
  end

  def people = @people ||= LedgerJournalPeople.new(journals)

  # ---- Rows ------------------------------------------------------------------------------------------------------------------------------

  def rows = journals.map { |journal| row(journal) }

  def row(journal)
    { date: journal.journal_date, voucher: journal.kind_label, description: journal.description, amount: sum(size(journal)), status: status(journal), accounts: journal.lines.filter_map { |line| line.account&.name }.uniq.join(", "),
      prepared_by: people.prepared_by(journal), approved_by: (journal.approved_by&.full_name if journal.approved?), approved_on: (journal.approved_at&.to_date if journal.approved?), may_approve: approvers(journal),
      sent_back_because: (journal.rejection_reason.presence if journal.draft?), how_it_came: origin(journal), effect_on_bank: sum(on_bank(journal)), effect_on_fund_value: sum(on_value(journal)),
      fund_value_if_approved: if_approved(journal), reverses: (named(journal.reversal_of) if journal.reversal_of), reversed_by: reversals[journal.id]&.map { |one| named(one) }&.join(", "), view_link: "/fund_ledger_journals/#{journal.id}" }
  end

  # A reversal counts only once it is approved, so its state is said with it
  def named(journal) = "journal #{journal.id} of #{date(journal.journal_date)}, #{journal.description} (#{status(journal)})"
  def reversals = @reversals ||= visible(::FundLedgerJournal).where(fund_id: fund.id, reversal_of_id: journals.map(&:id)).unscope(:order).order(:id).group_by(&:reversal_of_id)

  def status(journal) = journal.draft? && journal.rejection_reason.present? ? SENT_BACK : STATES[journal.status]

  def approvers(journal)
    found = people.may_approve(journal)
    return if found.nil?

    found.empty? ? "nobody: someone who did not prepare it needs the Approver role and edit access to the fund" : "#{found.join(', ')}#{' once it is submitted' if journal.draft?}"
  end

  def origin(journal)
    return "imported from an Excel file" if journal.import_upload_id
    return "brought in from Xero" if journal.import_ref.to_s.start_with?("XERO-")

    "entered in CapHive"
  end

  # The larger side, as the journal's own page shows it; the accounts are already loaded
  def size(journal)
    assets = journal.lines.select { |line| line.account&.account_type == "asset" }.sum(0.to_d) { |line| line.amount_cents.to_d.abs }
    assets.positive? ? assets : journal.lines.sum(0.to_d) { |line| line.amount_cents.to_d.abs } / 2
  end

  def on_bank(journal) = journal.lines.select { |line| line.financial_statement_account_id == bank_id }.sum(0.to_d) { |line| line.amount_cents.to_d }
  def bank_id = context.system_account_id("bank")

  # What it adds to or takes from what is left for the investors
  def on_value(journal)
    journal.lines.sum(0.to_d) do |line|
      case line.account&.account_type
      when "capital", "income", "gain_loss" then line.amount_cents.to_d
      when "expense" then -line.amount_cents.to_d
      else 0.to_d
      end
    end
  end

  # ---- Beside the rows -------------------------------------------------------------------------------------------------------------------

  # Counted over every match, not over the rows shown
  def counts = @counts ||= matching.group(:status).count

  def summary
    imported = matching.where.not(import_ref: nil).or(matching.where.not(import_upload_id: nil)).count
    { how_many: counts.values.sum, approved: counts["approved"].to_i, waiting_for_approval: counts["submitted"].to_i, draft: counts["draft"].to_i,
      imported:, entered_in_caphive: counts.values.sum - imported, fund_value_in_the_latest_statements: value && sum(value.last), fund_value_as_of: value&.first, fund_value_is: value && state(value_set) }.compact
  end

  # The value in the newest statements, read only when a journal that is not approved would change it: [day, cents]
  def value
    return @value if defined?(@value)

    changes = journals.any? { |journal| !journal.approved? && on_value(journal).nonzero? }
    @value = (value_set && [value_set.end_date, LedgerStatementSet.new(value_set, accounts).capital("balance")] if changes && statements_open?)
  end

  # The newest set with figures; only that one's locked copy is read
  def value_set
    @value_set ||= all_sets.find { |set| %w[ready locked].include?(set.state) }&.then { |set| sets(columns: ::FinancialStatement.column_names).includes(:statements_allocation_run).find(set.id) }
  end

  def accounts = ::FinancialStatementAccount.where(fund_id: fund.id).index_by(&:id)

  def if_approved(journal)
    return if journal.approved? || value.nil? || on_value(journal).zero? || journal.journal_date > value.first

    sum(value.last + on_value(journal))
  end

  def notes
    [("What is not approved is in no figure of the ledger or the statements" if journals.any? { |journal| !journal.approved? }), "A journal is approved by a person on its own page, never by whoever prepared it",
     (locked_words if locked_words && journals.any? { |journal| !journal.approved? && journal.journal_date <= last_locked })].compact.join(". ")
  end

  def last_locked = @last_locked ||= visible(::FinancialStatement).where(fund_id: fund.id, status: "locked").unscope(:order).maximum(:end_date)
  def locked_words = last_locked && "Statements are locked to #{date(last_locked)}: a journal dated on or before that cannot be approved until they are unlocked"
end
