# The ledger Setup wizard (mocks/setup_wizard.html): six steps, one question each — Accounts → System accounts →
# Offset accounts → Start date & bank → Opening balance → Review & switch on. The step a fund is on is worked out from
# its data (FundLedgerSetupProgress), so nothing about the wizard is stored and "Save and exit" loses nothing.
#
# Steps 1 and 3 post to the Overview's existing actions (apply_template / copy_chart / set_offsets on
# FundLedgerSettingsController, return_to back here), so their checks and security tests are shared. This controller
# saves steps 2, 4 and 5 and reminds the approvers. Every action needs update access to the fund's ledger
# (FundLedgerSettingPolicy#update?): setting up is changing.
# Worked examples W1–W8 — features/funds/fund_ledger/setup_wizard.feature
class FundLedgerSetupsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_setting
  after_action :verify_authorized

  # GET ?step=… (default: step 1, Accounts — the wizard always opens at its start; "Continue setup" on the Overview passes
  # the step the fund is on)
  def show
    authorize @setting, :update?
    @step = FundLedgerSetupProgress::KEYS.include?(params[:step]) ? params[:step] : FundLedgerSetupProgress::KEYS.first
    load_step
    fund_breadcrumbs("Set up the ledger")
  end

  # PATCH ?step=system_accounts | start_date | opening — saves the step and moves to the next one
  def update
    authorize @setting
    @step = params[:step].to_s
    ok, message = case @step
                  when "system_accounts" then save_system_accounts
                  when "start_date" then save_start_date
                  when "opening" then save_opening
                  else raise ActiveRecord::RecordNotFound
                  end
    if ok
      redirect_to fund_ledger_setup_path(fund_id: @fund.id, step: @progress.next_step(@step)), notice: message
    else
      # The step again with what was typed and the reason (nothing half-saved: each save is all or nothing)
      flash.now[:alert] = message
      reload_progress
      load_step
      fund_breadcrumbs("Set up the ledger")
      render :show, status: :unprocessable_content
    end
  end

  # W7: the opening balance waits for approval — tell the approvers again (the same alert and email as on submit)
  def remind
    authorize @setting, :update?
    opening = @progress.opening
    if opening&.submitted?
      FundLedgerNotices.journal_submitted(opening, current_user)
      redirect_to fund_ledger_setup_path(fund_id: @fund.id, step: "review"), notice: "Approvers were reminded."
    else
      redirect_to fund_ledger_setup_path(fund_id: @fund.id, step: "review"), alert: "The opening balance isn't waiting for approval."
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

  # What each step's screen reads
  def load_step
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:name).to_a
    @system_accounts = @check.system_accounts
    case @step
    when "accounts"
      # Copy from fund: the entity's other funds this user can edit (as the Overview's Copy from fund)
      @copy_sources = policy_scope(Fund).where(entity_id: @fund.entity_id).where.not(id: @fund.id).order(:name).select { |f| policy(f).update? }
    when "system_accounts"
      assigned = @system_accounts.transform_values(&:account)
      @suggestions = FundLedgerSystemAccountSuggester.new(@fund, @accounts, assigned).call(@check.required_kinds)
    when "offsets"
      @settling = @accounts.select { |a| FundLedgerAccountSetting::SETTLING_TYPES.include?(a.account_type) }
      @settles = FundLedgerAccountSetting.where(fund_id: @fund.id).pluck(:financial_statement_account_id, :settles_against_account_id).to_h
      @payables = @accounts.select { |a| a.account_type == "liability" }
    when "start_date"
      @entry_pairs = bank_entry_pairs
    when "opening"
      @balance_accounts = @accounts.select { |a| FundLedgerJournal::BALANCE_SHEET_TYPES.include?(a.account_type) }
      @opening_amounts = opening_amounts
    end
  end

  # Step 2: system_accounts[kind] = an account id, or "new" (create it, or use the fund's account of that name — W3)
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
    errors.any? ? [false, errors.uniq.to_sentence] : [true, "System accounts saved."]
  end

  # Step 4: the ledger start date (not while the ledger is on), fee treatment and the bank statement balance entry
  def save_start_date
    attrs = params.expect(fund_ledger_setting: %i[go_live_date drawdown_fee_treatment bank_entry])
    # The bank statement balance is picked as one [type, name] pair (JSON) from the fund's uploads (blank = skip)
    type, name = bank_entry_choice(attrs.delete(:bank_entry))
    attrs = attrs.merge(bank_statement_entry_type: type.presence, bank_statement_entry_name: name.presence)
    attrs.delete(:go_live_date) if @setting.enabled
    return [true, "#{FundLedgerTerms.t(:ledger_start)} and bank saved."] if @setting.update(attrs)

    [false, @setting.errors.full_messages.to_sentence]
  end

  # Step 5: the audited Balance Sheet at the day before the start date, as the opening balance journal. Amounts are each
  # account's balance in its normal direction (assets, liabilities and capital all positive; an accumulated loss is a
  # negative capital figure). "Send for approval" submits it; "Save draft" keeps it as a draft.
  def save_opening
    return [false, "Set the #{FundLedgerTerms.t(:ledger_start).downcase} first (step 4)."] unless @setting.go_live_eve

    @typed = params.permit(opening: {})[:opening].to_h
    journal = @progress.opening || FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id, kind: "opening")
    # The journal's own rules as well as the ledger's (FundLedgerJournalPolicy): create / edit, then submit
    authorize journal, journal.new_record? ? :create? : :update?
    return [false, "The opening balance is already #{journal.status_label.downcase}; open it to change it."] unless journal.new_record? || journal.draft?

    result = FundLedgerJournalAction.save(journal, opening_attributes(journal), user: current_user)
    return [false, result.error] unless result.ok?
    return [true, "Opening balance saved as a draft."] if params[:send] != "1"

    authorize journal, :submit?
    submitted = FundLedgerJournalAction.submit(journal, user: current_user)
    submitted.ok? ? [true, "Opening balance sent for approval."] : [false, submitted.error]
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
