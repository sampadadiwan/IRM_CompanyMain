# ④ Manual journals of a ledger fund: list, view, create / edit (draft or submitted), submit, approve, reject, reverse,
# delete a draft. Records load through policy_scope (entity) and the fund through policy_scope(Fund); every action is
# authorized by FundLedgerJournalPolicy, so a hidden button is also refused at the action (X10, X22).
# State changes go through FundLedgerJournalAction (locks, re-checks, notifications after commit).
# Worked examples H10–H15, E24–E29, X10–X14, X20, X22 — openspec/changes/fund-ledger-derived/business-rules.md#3-manual-journals--phase-1
class FundLedgerJournalsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_journal, only: %i[show edit update destroy submit approve reject reverse]
  after_action :verify_authorized

  # fund-ledger-simplify K7: the list opens on the user's own work — an approver on "Needs my approval" (waiting, not
  # prepared or edited by them), a preparer on "My drafts" (their drafts, rejected ones included) — with tabs for
  # Waiting for approval, Approved and All. A status, search or import link opens All with that filter (old links work).
  VIEWS = %w[needs_approval mine waiting approved all].freeze

  def index
    set_fund_from_params
    authorize FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)
    base = policy_scope(FundLedgerJournal).where(fund_id: @fund.id)
    @approver = current_user.has_cached_role?(:approver)
    # The journals this user prepared or edited (the preparer log), one pluck — never approvable by them
    @mine_ids = ApprovalMaker.where(approvable_type: FundLedgerJournal.polymorphic_name, user_id: current_user.id, approvable_id: base.select(:id))
                             .unscope(:order).distinct.pluck(:approvable_id).to_set
    views = journal_views(base)
    # One count per tab, shown on the tab
    @counts = views.transform_values(&:count)
    @view = params[:view].presence_in(views.keys) || default_view
    scope = views[@view]
    # Allowlisted filters only; the Journal type covers the pre-D5 Adjustment too (L10)
    scope = scope.where(status: params[:status]) if FundLedgerJournal::STATUSES.key?(params[:status])
    if FundLedgerJournal::KINDS.key?(params[:kind])
      scope = scope.where(kind: params[:kind] == "journal" ? %w[journal adjustment] : params[:kind])
    end
    # H26: the journals of one Excel import (the import's alert and upload page link here)
    if params[:import_upload_id].present?
      @import_upload = ImportUpload.where(entity_id: @fund.entity_id).find_by(id: params[:import_upload_id])
      # An upload of another firm (or none) shows nothing — never the typed journals, whose upload id is empty
      scope = @import_upload ? scope.where(import_upload_id: @import_upload.id) : scope.none
    end
    if params[:search].present?
      term = "%#{FundLedgerJournal.sanitize_sql_like(params[:search].to_s.strip)}%"
      scope = scope.where("fund_ledger_journals.description LIKE ? OR fund_ledger_journals.id = ?", term, params[:search].to_i)
    end
    @pagy, @journals = pagy(scope.order(journal_date: :desc, id: :desc))
    ids = @journals.map(&:id)
    @sizes = journal_sizes(ids)
    # Each row's lines in words ("Management fee payable down · HDFC down"), one query for the page
    @effects = journal_effects(ids)
    # Each row's preparers' names, for the Approve and Reject popups (two queries for the page)
    @preparer_names = preparer_names(ids)
    # Row actions decided once for the page (no per-row policy queries): create = submit / edit / delete a draft
    @can_create = policy(FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)).create?
    # The Accounts pills row (shared subnav) reads the fund's ledger setting
    @setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |s| s.entity_id = @fund.entity_id }
    fund_breadcrumbs(FundLedgerTerms.t(:journals))
  end

  def show
    @lines = @journal.lines.includes(:account).order(:id)
    # account id => system account kind, to badge lines on the Bank, TDS payable… (one pluck)
    @system_kinds = FundLedgerSystemAccount.where(fund_id: @fund.id).pluck(:financial_statement_account_id, :kind).to_h
    fund_breadcrumbs("#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id}")
  end

  def new
    set_fund_from_params
    kind = FundLedgerJournal::FORM_KINDS.include?(params[:kind]) ? params[:kind] : "payment"
    @journal = FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id, kind:, journal_date: default_date(kind))
    authorize @journal
    # Two empty lines to start with (the opening balance gets one per balance-sheet account)
    prefill_lines
    load_form
    fund_breadcrumbs("New #{FundLedgerTerms.t(:journal).downcase}")
  end

  def create
    @fund = policy_scope(Fund).find(params.dig(:fund_ledger_journal, :fund_id))
    @journal = FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)
    authorize @journal
    result = FundLedgerJournalAction.save(@journal, journal_params, user: current_user)
    if result.ok?
      return send_for_approval if params[:then_submit].present?

      redirect_to fund_ledger_journal_path(@journal), notice: "#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id} saved as a draft."
    else
      load_form
      fund_breadcrumbs("New #{FundLedgerTerms.t(:journal).downcase}")
      render :new, status: :unprocessable_content
    end
  end

  def edit
    load_form
    fund_breadcrumbs("Edit journal ##{@journal.id}")
  end

  def update
    result = FundLedgerJournalAction.save(@journal, journal_params, user: current_user)
    if result.ok?
      return send_for_approval if params[:then_submit].present? && @journal.draft?

      redirect_to fund_ledger_journal_path(@journal), notice: "#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id} saved#{' and back in Draft' if @journal.draft?}."
    else
      load_form
      fund_breadcrumbs("Edit journal ##{@journal.id}")
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @journal.destroy
    redirect_to fund_ledger_journals_path(fund_id: @fund.id), notice: "Draft #{FundLedgerTerms.t(:journal).downcase} deleted."
  end

  # H11
  def submit
    respond_with_result(FundLedgerJournalAction.submit(@journal, user: current_user), "#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id} sent for approval.")
  end

  # H12 / X10 / X11
  def approve
    respond_with_result(FundLedgerJournalAction.approve(@journal, user: current_user), "#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id} approved.")
  end

  # E26
  def reject
    respond_with_result(FundLedgerJournalAction.reject(@journal, user: current_user, reason: params[:reason]),
                        "#{FundLedgerTerms.t(:journal_abbr)} ##{@journal.id} rejected and back in Draft.")
  end

  # H14: opens the new draft reversal
  def reverse
    result = FundLedgerJournalAction.reverse(@journal, user: current_user, date: fs_parse_date(params[:date]))
    if result.ok?
      redirect_to fund_ledger_journal_path(result.journal), notice: "Reversal ##{result.journal.id} created as a draft. Someone other than you must approve it."
    else
      redirect_to fund_ledger_journal_path(@journal), alert: result.error
    end
  end

  private

  def set_journal
    @journal = policy_scope(FundLedgerJournal).find(params[:id])
    @fund = @journal.fund
    authorize @journal
  end

  # "Save and send for approval" on the form: the saved draft goes to the approvers, as Submit does (H11); a refusal
  # (e.g. the user may not submit) leaves it saved as a draft and says why
  def send_for_approval
    abbr = FundLedgerTerms.t(:journal_abbr)
    return redirect_to fund_ledger_journal_path(@journal), notice: "#{abbr} ##{@journal.id} saved as a draft." unless policy(@journal).submit?

    result = FundLedgerJournalAction.submit(@journal, user: current_user)
    if result.ok?
      redirect_to fund_ledger_journal_path(@journal), notice: "#{abbr} ##{@journal.id} saved and sent for approval."
    else
      redirect_to fund_ledger_journal_path(@journal), alert: "#{abbr} ##{@journal.id} saved as a draft, not sent: #{result.error}"
    end
  end

  def respond_with_result(result, notice)
    if result.ok?
      redirect_to fund_ledger_journal_path(@journal), notice:
    else
      redirect_to fund_ledger_journal_path(@journal), alert: result.error
    end
  end

  # X20: status, approved_by, entity, fund and opening_key are never taken from the form
  def journal_params
    params.expect(fund_ledger_journal: [:journal_date, :kind, :description,
                                        { lines_attributes: [%i[id financial_statement_account_id amount_cents debit credit _destroy]] }]).tap do |permitted|
      # A reversal is only ever created by Reverse; an older Adjustment keeps its kind when edited (L10)
      permitted[:kind] = "payment" if permitted.key?(:kind) && FundLedgerJournal::EDITABLE_KINDS.exclude?(permitted[:kind])
      types = FinancialStatementAccount.where(fund_id: @fund.id).pluck(:id, :account_type).to_h
      Array(permitted[:lines_attributes]&.values).each { |line| line[:amount_cents] = line_amount(line, types) }
    end
  end

  # One line's amount in cents, in the account's natural sign (what the journal stores). Amounts are typed in currency
  # units, commas allowed. H37 (review C2): the form types Debit / Credit — a debit raises an asset or expense and lowers
  # a liability, capital, income or gain (the import's rule, FundLedgerLegs.debit? inverted); both on one line are netted.
  # A signed amount (amount_cents) is still read when no Debit / Credit is given. Blank stays blank (the line is skipped);
  # text that isn't a number is refused by the model.
  def line_amount(line, types)
    debit = units(line.delete(:debit))
    credit = units(line.delete(:credit))
    return units(line[:amount_cents]) if debit.nil? && credit.nil?
    return "invalid" if [debit, credit].include?("invalid")

    net_debit = (debit || 0) - (credit || 0)
    # No account chosen yet: the model refuses the line for that, whatever the sign
    FundLedgerLegs::DEBIT_TYPES.include?(types[line[:financial_statement_account_id].to_i]) ? net_debit : -net_debit
  end

  # "4,72,000.50" → 47200050 (cents); nil for blank; "invalid" for text
  def units(raw)
    text = raw.to_s.delete(",").strip
    text.present? ? (BigDecimal(text) * 100).round(2) : nil
  rescue ArgumentError
    "invalid"
  end

  def load_form
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:account_type, :name)
    # kind => account id of the fund's system accounts: the Bank badge in the account list, and the quick-fill presets
    @system_ids = FundLedgerSystemAccount.where(fund_id: @fund.id).pluck(:kind, :financial_statement_account_id).to_h
    @bank_account_id = @system_ids["bank"]
    # "Now → after" in the effect table: each account's balance in the newest generated statements (stored figures,
    # nothing worked out here), and the date they are at
    latest = FinancialStatement.where(fund_id: @fund.id, status: %w[ready locked]).order(end_date: :desc).first
    @balances_at = latest&.end_date
    @balances = latest ? latest.figures.transform_values { |f| f["balance"].to_d.to_i } : {}
    # "Correct a mistake": the approved journals an approver can reverse, newest first
    @reversible = if @journal&.new_record? && current_user.has_cached_role?(:approver)
                    policy_scope(FundLedgerJournal).where(fund_id: @fund.id, status: "approved").where.not(kind: "opening")
                                                   .order(journal_date: :desc, id: :desc).limit(50).pluck(:id, :journal_date, :description)
                  else
                    []
                  end
  end

  def default_date(kind)
    kind == "opening" ? @fund.fund_ledger_setting&.go_live_eve : Time.zone.today
  end

  def prefill_lines
    if @journal.opening?
      FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerJournal::BALANCE_SHEET_TYPES).order(:account_type, :name)
                               .each { |a| @journal.lines.build(financial_statement_account_id: a.id) }
    end
    (2 - @journal.lines.size).times { @journal.lines.build } if @journal.lines.size < 2
  end

  # The list's tabs as scopes; "Needs my approval" only for approvers (K7)
  def journal_views(base)
    views = { "needs_approval" => base.where(status: "submitted").where.not(id: @mine_ids.to_a),
              "mine" => base.where(status: "draft", id: @mine_ids.to_a),
              "waiting" => base.where(status: "submitted"), "approved" => base.where(status: "approved"), "all" => base }
    views.delete("needs_approval") unless @approver
    views
  end

  # The tab the list opens on: any filter → All; an approver → Needs my approval; anyone else → My drafts
  def default_view
    return "all" if params[:status].present? || params[:kind].present? || params[:import_upload_id].present? || params[:search].present?

    @approver ? "needs_approval" : "mine"
  end

  # { journal id => "Meera Iyer and …" } from the preparer log, for the page's journals
  def preparer_names(ids)
    return {} if ids.empty?

    rows = ApprovalMaker.where(approvable_type: FundLedgerJournal.polymorphic_name, approvable_id: ids).order(:id).pluck(:approvable_id, :user_id)
    names = User.with_deleted.where(id: rows.map(&:last).uniq).to_h { |u| [u.id, u.full_name] }
    rows.group_by(&:first).transform_values { |pairs| pairs.filter_map { |_id, user_id| names[user_id] }.uniq.to_sentence }
  end

  # { journal id => [[account name, account type, amount_cents]] } for the page's journals, one query
  def journal_effects(ids)
    return {} if ids.empty?

    FundLedgerJournalLine.joins(:account).where(fund_ledger_journal_id: ids).order(:id)
                         .pluck(:fund_ledger_journal_id, "financial_statement_accounts.name", "financial_statement_accounts.account_type", :amount_cents)
                         .group_by(&:first).transform_values { |rows| rows.map { |_id, name, type, cents| [name, type, cents] } }
  end

  # The journals' sizes for the grid, by FundLedgerJournal#size_cents's rule (asset lines, else half of all lines),
  # from one grouped query (review #9)
  def journal_sizes(ids)
    return {} if ids.empty?

    FundLedgerJournalLine.joins(:account).where(fund_ledger_journal_id: ids).group(:fund_ledger_journal_id)
                         .pluck(:fund_ledger_journal_id,
                                Arel.sql("SUM(CASE WHEN financial_statement_accounts.account_type = 'asset' THEN ABS(fund_ledger_journal_lines.amount_cents) ELSE 0 END)"),
                                Arel.sql("SUM(ABS(fund_ledger_journal_lines.amount_cents))"))
                         .to_h { |id, asset, all| [id, asset.to_d.positive? ? asset.to_d : all.to_d / 2] }
  end
end
