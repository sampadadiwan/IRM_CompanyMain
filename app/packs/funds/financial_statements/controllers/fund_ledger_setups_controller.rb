# The ledger Setup wizard, in four questions (openspec/changes/fund-ledger-simplify K9 / D2, mocks/simplify/07_setup.html):
#   Q1 accounts — Which accounts?                                   (template / copy / keep: posts to the settings actions)
#   Q2 bank     — Your bank, and is each bill paid or owed?         (system accounts + offset accounts, one save)
#   Q3 opening  — Books beginning from, and opening balances        (start date, fees, bank balance + the opening journal)
#   Q4 review   — Anything counted twice?                           (conflicts resolved here, then Switch on)
# One page shows all four: the open question in full, the others as one line each with Change. Where a fund is comes
# from its data (FundLedgerSetupProgress), so nothing about the wizard is stored and "Save and exit" loses nothing.
#
# Q1 posts to FundLedgerSettingsController#apply_template / #copy_chart (return_to back here), so their checks and
# security tests are shared. Q2–Q4 save here. Every action needs update access to the fund's ledger
# (FundLedgerSettingPolicy#update?): setting up is changing.
# Worked examples W1–W8 — features/funds/fund_ledger/setup_wizard.feature
class FundLedgerSetupsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_setting
  after_action :verify_authorized

  # GET ?step=… — opens the question asked for (default: the first one). An old six-step key (system_accounts, offsets,
  # start_date) redirects to the question that now asks it, so links in old emails and bookmarks still land
  def show
    authorize @setting, :update?
    key = FundLedgerSetupProgress.normalize(params[:step])
    return redirect_to fund_ledger_setup_path(fund_id: @fund.id, step: key) if params[:step].present? && key && key != params[:step]

    @step = key || FundLedgerSetupProgress::KEYS.first
    load_step
    fund_breadcrumbs("Set up the ledger")
  end

  # PATCH ?step=bank | opening | review — saves the question and moves on (review resolves one conflict and stays)
  def update
    authorize @setting
    @step = FundLedgerSetupProgress.normalize(params[:step]).to_s
    ok, message = case @step
                  when "bank" then save_bank
                  when "opening" then save_opening_question
                  when "review" then resolve_conflict
                  else raise ActiveRecord::RecordNotFound
                  end
    if ok
      # Q4 stays on Q4 (the next conflict, or Switch on); the others go to the next question
      redirect_to fund_ledger_setup_path(fund_id: @fund.id, step: @step == "review" ? "review" : @progress.next_step(@step)), notice: message
    else
      # The question again with what was typed and the reason (nothing half-saved: each save is all or nothing)
      flash.now[:alert] = message
      reload_progress
      load_step
      fund_breadcrumbs("Set up the ledger")
      render :show, status: :unprocessable_content
    end
  end

  # W7: the opening balance waits for approval — tell the approvers again (the same alert and email as on submit).
  # Back to the question it was clicked on (Q3 or Q4)
  def remind
    authorize @setting, :update?
    back = fund_ledger_setup_path(fund_id: @fund.id, step: FundLedgerSetupProgress.normalize(params[:step]) || "review")
    opening = @progress.opening
    if opening&.submitted?
      FundLedgerNotices.journal_submitted(opening, current_user)
      redirect_to back, notice: "Approvers were reminded."
    else
      redirect_to back, alert: "The opening balance isn't waiting for approval."
    end
  end

  private

  def set_setting
    set_fund_from_params
    @setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |s| s.entity_id = @fund.entity_id }
    reload_progress
  end

  def reload_progress
    @check = FundLedgerSwitchCheck.new(@fund, @setting)
    @progress = FundLedgerSetupProgress.new(@fund, @setting, @check)
  end

  # What the open question's screen reads (the one-line summaries of the others read only @accounts and @check)
  def load_step
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:name).to_a
    @system_accounts = @check.system_accounts
    case @step
    when "accounts"
      # Copy from fund: the entity's other funds this user can edit
      @copy_sources = policy_scope(Fund).where(entity_id: @fund.entity_id).where.not(id: @fund.id).order(:name).select { |f| policy(f).update? }
    when "bank"
      assigned = @system_accounts.transform_values(&:account)
      @suggestions = FundLedgerSystemAccountSuggester.new(@fund, @accounts, assigned).call(@check.required_kinds)
      @settling = @accounts.select { |a| FundLedgerAccountSetting::SETTLING_TYPES.include?(a.account_type) }
      @settles = FundLedgerAccountSetting.where(fund_id: @fund.id).pluck(:financial_statement_account_id, :settles_against_account_id).to_h
      @payables = @accounts.select { |a| a.account_type == "liability" }
    when "opening"
      @entry_pairs = bank_entry_pairs
      @balance_accounts = @accounts.select { |a| FundLedgerJournal::BALANCE_SHEET_TYPES.include?(a.account_type) }
      @opening_amounts = opening_amounts
    when "review"
      # An any-name rule feeding the Bank: the entry names it catches, to pick the bank statement balance from (H6)
      @conflict_names = conflict_entry_names
    end
  end

  # ---- Q2: system accounts, then offset accounts, in one transaction ----

  def save_bank
    errors = []
    set = 0
    ActiveRecord::Base.transaction do
      errors.concat(save_system_accounts)
      # The offsets' "Paid from the bank" means the Bank just saved
      unless errors.any?
        set, offset_errors = save_offsets
        errors.concat(offset_errors)
      end
      raise ActiveRecord::Rollback if errors.any?
    end
    errors.any? ? [false, errors.uniq.to_sentence] : [true, "Bank saved; paid or owed set on #{ActionController::Base.helpers.pluralize(set, 'account')}."]
  end

  # system_accounts[kind] = an account id, or "new" (create it, or use the fund's account of that name — W3)
  def save_system_accounts
    choices = params.permit(system_accounts: {})[:system_accounts].to_h
    errors = []
    @check.required_kinds.each do |kind|
      choice = choices[kind].to_s
      next if choice.blank?

      if choice == "new"
        result = FundLedgerSystemAccountCreate.call(fund: @fund, kind:, reuse: true)
        errors.concat(result.errors.map { |e| "#{FundLedgerSystemAccount.label(kind)}: #{e}" }) unless result.ok?
      else
        # Only this fund's accounts of the kind's type (the model refuses any other, X1 / X5)
        account = FinancialStatementAccount.find_by(fund_id: @fund.id, id: choice.to_i)
        system_account = FundLedgerSystemAccount.find_or_initialize_by(fund_id: @fund.id, kind:) { |r| r.entity_id = @fund.entity_id }
        system_account.account = account
        errors.concat(system_account.errors.full_messages.map { |e| "#{system_account.label}: #{e}" }) unless account && system_account.save
      end
    end
    errors
  end

  # offsets[account id] = { mode: "bank" | "owed", payable: id }; "All paid from the bank" (apply_all) sets every row to
  # the Bank. A blank row is left as it is; a target that isn't one of the fund's asset or liability accounts is skipped.
  # The same rules as FundLedgerSettingsController#set_offsets (W4, W5). → [number set, errors]
  def save_offsets
    bank_id = FundLedgerSystemAccount.where(fund_id: @fund.id, kind: "bank").pick(:financial_statement_account_id)
    rows = offset_rows
    targets = FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerAccountSetting::TARGET_TYPES).pluck(:id).to_set
    accounts = FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerAccountSetting::SETTLING_TYPES, id: rows.keys).includes(:ledger_setting)
    set = 0
    errors = []
    accounts.each do |account|
      row = rows[account.id.to_s]
      target = (params[:apply_all].present? || row["mode"] == "bank" ? bank_id : (row["payable"] if row["mode"] == "owed")).to_i
      next unless targets.include?(target)

      setting = account.ledger_setting || account.build_ledger_setting(fund: @fund, entity_id: @fund.entity_id)
      setting.settles_against_account_id = target
      setting.save ? set += 1 : errors.concat(setting.errors.full_messages)
    end
    [set, errors]
  end

  # Only the two keys each row may send
  def offset_rows
    raw = params[:offsets]
    return {} unless raw.respond_to?(:each_pair)

    raw.each_pair.to_h { |id, row| [id.to_s, row.respond_to?(:each_pair) ? { "mode" => row[:mode].to_s, "payable" => row[:payable].to_s } : {}] }
  end

  # ---- Q3: start date, fees, bank statement balance, then the opening balance ----

  def save_opening_question
    ok, message = save_start_date
    return [false, message] unless ok
    # Nothing to save for the opening balance when it is already sent or approved (shown read only: no opening fields),
    # or when nothing was typed and it isn't being sent (only the dates and the bank were changed)
    return [true, message] unless params.key?(:opening)

    typed = params.permit(opening: {})[:opening].to_h
    return [true, message] if typed.values.all? { |v| v.to_s.strip.blank? } && params[:send] != "1"

    reload_progress
    save_opening
  end

  # The ledger start date (not while the ledger is on), fee treatment and the bank statement balance entry
  def save_start_date
    attrs = params.expect(fund_ledger_setting: %i[go_live_date drawdown_fee_treatment bank_entry])
    # The bank statement balance is picked as one [type, name] pair (JSON) from the fund's uploads (blank = skip)
    type, name = bank_entry_choice(attrs.delete(:bank_entry))
    attrs = attrs.merge(bank_statement_entry_type: type.presence, bank_statement_entry_name: name.presence)
    attrs.delete(:go_live_date) if @setting.enabled
    return [true, "Books beginning from #{l(@setting.go_live_date)} saved."] if @setting.update(attrs) && @setting.go_live_date
    return [false, "Choose the financial year the books begin from."] if @setting.errors.empty?

    [false, @setting.errors.full_messages.to_sentence]
  end

  # The audited Balance Sheet at the day before the start date, as the opening balance journal. Amounts are each
  # account's balance in its normal direction (assets, liabilities and capital all positive; an accumulated loss is a
  # negative capital figure). "Send for approval" submits it; "Save draft" keeps it as a draft.
  def save_opening
    return [false, "Choose the financial year the books begin from first."] unless @setting.go_live_eve

    @typed = params.permit(opening: {})[:opening].to_h
    journal = @progress.opening || FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id, kind: "opening")
    # The journal's own rules as well as the ledger's (FundLedgerJournalPolicy): create / edit, then submit
    authorize journal, journal.new_record? ? :create? : :update?
    return [false, "The opening balances are already #{journal.status_label.downcase}; open the journal to change them."] unless journal.new_record? || journal.draft?

    result = FundLedgerJournalAction.save(journal, opening_attributes(journal), user: current_user)
    return [false, result.error] unless result.ok?
    return [true, "Opening balances saved as a draft."] if params[:send] != "1"

    authorize journal, :submit?
    submitted = FundLedgerJournalAction.submit(journal, user: current_user)
    submitted.ok? ? [true, "Opening balances sent for approval."] : [false, submitted.error]
  end

  # The journal's attributes from the typed balances: existing lines are replaced
  def opening_attributes(journal)
    ids = FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerJournal::BALANCE_SHEET_TYPES).pluck(:id).to_set
    lines = @typed.filter_map do |account_id, value|
      cents = (BigDecimal(value.to_s.delete(",").strip.presence || "0") * 100).round
      next if cents.zero? || ids.exclude?(account_id.to_i)

      { financial_statement_account_id: account_id.to_i, amount_cents: cents }
    end
    removed = journal.lines.reject(&:new_record?).map { |line| { id: line.id, _destroy: "1" } }
    { journal_date: @setting.go_live_eve, kind: "opening", description: "Audited Balance Sheet at #{I18n.l(@setting.go_live_eve)}",
      lines_attributes: removed + lines }
  rescue ArgumentError
    raise ActionController::BadRequest, "An amount isn't a number"
  end

  # ---- Q4: one conflicting mapping rule at a time ----

  # H6 / E10: exclude it, or (for a rule feeding the Bank) use it as the bank statement balance for the bank
  # reconciliation, which also excludes it. The same rules as FundLedgerSettingsController#resolve_conflict, answered
  # here so the wizard stays on Q4
  def resolve_conflict
    conflict = @check.conflicts.find { |c| c[:rule].id == params[:rule_id].to_i }
    return [false, "That rule no longer conflicts."] unless conflict

    rule = conflict[:rule]
    bank_statement = params[:resolution] == "bank_statement" && conflict[:bank]
    # The rule's own name, or the one picked for an any-name rule
    name = rule.name.presence || params[:entry_name].to_s.strip
    return [false, "Pick the entry name that holds the bank balance."] if bank_statement && name.blank?

    ActiveRecord::Base.transaction do
      @setting.update!(bank_statement_entry_type: rule.entry_type, bank_statement_entry_name: name) if bank_statement
      rule.update!(excluded: true, financial_statement_account_id: nil)
    end
    [true, bank_statement ? "#{rule.key_label} is now the balance as per bank, and no longer counted." : "#{rule.key_label} is no longer counted."]
  rescue ActiveRecord::RecordInvalid => e
    [false, e.record.errors.full_messages.to_sentence]
  end

  # rule id => entry names an any-name rule feeding the Bank catches. Fund-level rows of one entry type, de-duplicated
  # in SQL (CLAUDE.md large-table hygiene; unscope(:order) before distinct, MySQL)
  def conflict_entry_names
    @check.conflicts.select { |c| c[:bank] && c[:rule].name.blank? }.to_h do |c|
      names = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, entry_type: c[:rule].entry_type)
                          .unscope(:order).distinct.limit(50).pluck(:name)
      [c[:rule].id, names.sort]
    end
  end

  # ---- shared ----

  # A [type, name] pair from the bank entry select; anything else is "skip"
  def bank_entry_choice(value)
    pair = JSON.parse(value.to_s)
    pair.is_a?(Array) && pair.size == 2 ? pair.map(&:to_s) : [nil, nil]
  rescue JSON::ParserError
    [nil, nil]
  end

  # account id => the balance to show: what was typed (after a refusal), else the opening journal's own lines
  def opening_amounts
    return @typed.transform_keys(&:to_i) if @typed

    Array(@progress.opening&.lines).to_h { |line| [line.financial_statement_account_id, (line.amount_cents.to_d / 100).to_s("F").delete_suffix(".0")] }
  end

  # The fund-level uploaded entries a bank statement balance can be: distinct "type · name" pairs, in SQL
  # (CLAUDE.md large-table hygiene: account_entries — never load rows; unscope(:order) before distinct, MySQL)
  def bank_entry_pairs
    AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil)
                .where.not(entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE)
                .unscope(:order).distinct.limit(300).pluck(:entry_type, :name).sort
  end
end
