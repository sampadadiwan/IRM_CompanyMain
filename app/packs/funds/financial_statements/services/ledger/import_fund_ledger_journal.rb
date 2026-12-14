# ⑨ Manual journals from Excel, through the app's standard import pipeline (ImportUpload type "FundLedgerJournal",
# owner: the fund). One row per journal LINE; rows with the same Journal Ref are one journal.
#
#   Journal Ref* · Date* · Kind* · Description* · Account* · Debit · Credit      (sample: /sample_uploads/fund_ledger_journals.xlsx)
#
# A journal is checked as a whole before anything is saved, so the work happens in pre_process (which sees every row)
# and save_row only reports each row's journal outcome to the Results file:
#   1. X26 — the uploader must be allowed to create journals for the fund, checked now (the job runs after the click)
#   2. rows grouped by Journal Ref; one date, kind and description per journal (E72)
#   3. each line: a fund account by name (E73), an amount in Debit or Credit (E74), turned into the account's natural
#      sign — the journal form's convention (asset / expense up = +, liability / capital / income up = +)
#   4. saved through FundLedgerJournalAction.save — every rule of the journal form applies (balance, two lines,
#      go-live, opening balance), and the uploader goes in the preparer log, so they can never approve it (H27)
#   5. submitted for approval without a notice each (FundLedgerJournalAction.submit notify: false); the approvers
#      hear once for the whole upload (FundLedgerNotices.journals_imported)
# Whole journal or nothing (E71): a journal with one wrong row is not saved, and every one of its rows says why.
# A Journal Ref already imported for the fund is refused (E75). Worked examples H26, H27, E71–E77, X26 —
# openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class ImportFundLedgerJournal < ImportUtil
  STANDARD_HEADERS = ["Journal Ref", "Date", "Kind", "Description", "Account", "Debit", "Credit"].freeze
  # The Kind column: the form's labels (and the stored keys), any capitals
  # fund-ledger-simplify D5: the voucher types (Payment, Receipt, Journal, Contra — "Transfer" on US sites) beside the
  # older Adjustment, which still imports as it always did
  KIND_NAMES = { "payment" => "payment", "receipt" => "receipt", "journal" => "journal", "contra" => "contra", "transfer" => "contra",
                 "adjustment" => "adjustment", "opening balance" => "opening", "opening" => "opening" }.freeze

  def standard_headers
    STANDARD_HEADERS
  end

  # Every journal of the file, checked and saved here; save_row reports the outcome row by row
  def pre_process(_ctx, import_upload:, headers:, data:, **)
    @outcomes = {}
    fund = import_upload.owner
    user = import_upload.user
    # X26: today's access for the uploader (only a Fund owns a journal import)
    unless fund.is_a?(Fund) && Pundit.policy(user, FundLedgerJournal.new(fund:, entity_id: fund.entity_id)).create?
      @refusal = "You can't create #{FundLedgerTerms.t(:journals).downcase} for this fund"
      return true
    end

    accounts = FinancialStatementAccount.where(fund_id: fund.id).index_by { |account| normalize(account.name) }
    # Every data row as { header => raw cell } (raw: dates stay dates, numbers numbers), grouped by its Journal Ref
    rows = (2..data.last_row).map { |i| headers.zip(data.row(i)).to_h }
    groups = rows.group_by { |row| sanitize_cell(row["Journal Ref"]).to_s }
    imported = []
    # The audit trail names the uploader, as for every imported row
    Audited.audit_class.as_user(user) do
      groups.each do |ref, journal_rows|
        outcome = ref.empty? ? "the Journal Ref is missing" : import_journal(fund, user, import_upload, ref, journal_rows, accounts)
        imported << outcome if outcome.is_a?(FundLedgerJournal)
        @outcomes[ref] = outcome
      end
    end
    # H26: one alert for the whole upload
    FundLedgerNotices.journals_imported(imported, user, import_upload)
    true
  end

  # The row's journal: imported (Success) or not, with the reason (every row of a refused journal says it)
  def save_row(user_data, _import_upload, _custom_field_headers, _ctx)
    raise @refusal if @refusal

    ref = user_data["Journal Ref"].to_s
    outcome = @outcomes[ref]
    return true if outcome.is_a?(FundLedgerJournal)

    raise ref.empty? ? "Not imported: #{outcome}" : "Journal #{ref} not imported: #{outcome}"
  end

  private

  # One journal from its rows: the saved journal, or the reason it was not imported
  def import_journal(fund, user, import_upload, ref, rows, accounts)
    return "a Journal Ref can be up to 40 characters" if ref.length > 40

    header = journal_header(rows)
    return header if header.is_a?(String)

    lines = rows.map { |row| line_for(row, accounts) }
    return lines.find { |line| line.is_a?(String) } if lines.any?(String)

    journal = FundLedgerJournal.new(fund:, entity_id: fund.entity_id)
    attrs = header.merge(import_ref: ref, import_upload_id: import_upload.id,
                         lines_attributes: lines.each_with_index.to_h do |(account_id, cents), i|
                           [i.to_s, { financial_statement_account_id: account_id, amount_cents: cents }]
                         end)
    # Every rule of the journal form, and the uploader recorded as preparer
    saved = FundLedgerJournalAction.save(journal, attrs, user:)
    return saved.error unless saved.ok?

    # Waiting for approval straight away (the upload is the preparer's submission); the approvers hear once, below
    FundLedgerJournalAction.submit(journal, user:, notify: false)
    journal
  end

  # E72: the date, kind and description every row of the journal shares — { kind:, journal_date:, description: } or why not
  def journal_header(rows)
    dates = rows.map { |row| parse_date(row["Date"]) }
    return "every row needs a Date, e.g. #{I18n.l(Date.new(2026, 6, 30))}" if dates.any?(&:nil?)
    return "its rows have different dates" if dates.uniq.size > 1

    kinds = rows.map { |row| KIND_NAMES[sanitize_cell(row["Kind"]).to_s.downcase] }
    return "Kind must be Payment, Receipt, Journal, #{FundLedgerJournal.kind_label('contra')}, Adjustment or Opening balance" if kinds.any?(&:nil?)
    return "its rows have different kinds" if kinds.uniq.size > 1

    descriptions = rows.map { |row| sanitize_cell(row["Description"]) }
    return "every row needs a Description" if descriptions.any?(&:blank?)
    return "its rows have different descriptions" if descriptions.uniq.size > 1

    { kind: kinds.first, journal_date: dates.first, description: descriptions.first }
  end

  # One line: [account id, amount in cents in the account's natural sign], or why not (E73, E74)
  def line_for(row, accounts)
    name = sanitize_cell(row["Account"]).to_s
    account = accounts[normalize(name)]
    return "account '#{name}' isn't one of this fund's accounts (see the Mapping tab)" if account.nil?

    debit = amount(row["Debit"])
    credit = amount(row["Credit"])
    return "the amount on #{account.name} isn't a number" if [debit, credit].include?(:invalid)
    return "each line needs an amount in Debit or in Credit, not both (#{account.name})" if debit && credit
    return "each line needs an amount in Debit or in Credit (#{account.name})" if debit.nil? && credit.nil?

    value = debit || credit
    return "Debit and Credit are amounts above zero (#{account.name})" unless value.positive?

    # Debit / credit → the natural sign: a debit raises an asset or expense, a credit raises the others
    natural = FundLedgerLegs::DEBIT_TYPES.include?(account.account_type) == !debit.nil? ? value : -value
    [account.id, natural * 100]
  end

  # A cell as an amount: nil when blank, :invalid when not a number ("2,00,000" and "₹ 200000" are numbers)
  def amount(cell)
    return nil if cell.nil? || cell.to_s.strip.empty?
    return cell.to_d if cell.is_a?(Numeric)

    text = cell.to_s.gsub(/[,\s₹]/, "")
    text.match?(/\A-?\d+(\.\d+)?\z/) ? text.to_d : :invalid
  end

  # A date cell (a real date, or text in the user's date format; ISO also works)
  def parse_date(cell)
    return cell.to_date if cell.respond_to?(:to_date) && !cell.is_a?(String)
    return nil if cell.to_s.strip.empty?

    Date.local_parse(cell.to_s.strip)
  rescue ArgumentError, TypeError
    nil
  end

  # Account names match ignoring capitals and extra spaces
  def normalize(name)
    sanitize_cell(name).to_s.downcase
  end
end
