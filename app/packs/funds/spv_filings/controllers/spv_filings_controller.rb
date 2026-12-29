# ⑦ The Filings list of a firm's US SPVs, one filing's page, and what is done to a filing.
# A form opens in a modal; success closes it and reloads the frame it came from (SpvFilingsHelper#spv_reload_frame).
# Worked examples H6, H9, H10, X5–X7, X13 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingsController < ApplicationController
  before_action :set_spv_filing, except: :index

  # One request a minute per filing: the SEC asks automated readers to go easy
  CHECK_EVERY = 1.minute

  def index
    authorize SpvFiling
    @q = SpvFiling.ransack(params[:q])
    rows = search(policy_scope(@q.result), params.dig(:search, :value))
    # The cards count every row the grid covers, after its filter and search (H9)
    @stats_scope = SpvFiling.where(id: rows.select(:id))
    rows = rows.includes(:rule, fund: %i[entity spv_offering])
    rows = rows.in_order if params.dig(:q, :s).blank?
    @pagy, @spv_filings = pagy(rows, limit: params[:per_page] || 10)
    @investor_counts = SpvSale.current.placed_counts(@spv_filings.map(&:fund_id).uniq)
    # E25 — SPVs whose clock has started and nobody has confirmed the day
    @awaiting = SpvOffering.where(fund_id: policy_scope(Fund).where(entity_id: current_user.entity_id, first_sale_date: nil).select(:id))
                           .where.not(proposed_first_sale_date: nil).includes(:fund).order(:proposed_first_sale_date)
    @bread_crumbs = { Filings: nil }
  end

  def show
    @investor_counts = SpvSale.current.placed_counts([@spv_filing.fund_id])
    @checks = @spv_filing.spv_filing_checks.order(created_at: :desc, id: :desc).limit(20).to_a
    @documents = @spv_filing.documents.order(id: :desc).to_a
    @bread_crumbs = { Filings: spv_filings_path, @spv_filing.fund.name => fund_path(@spv_filing.fund, tab: "spv-filings-tab"), @spv_filing.name => nil }
  end

  def new_evidence; end

  def evidence
    result = SpvFilingEvidence.call(filing: @spv_filing, user: current_user, file: params[:file], filed_on: read_date(params[:filed_on]),
                                    filed_by: params[:filed_by], accession: params[:accession_number])
    respond(result, "Proof saved")
  end

  def new_not_required; end

  def not_required
    reason = params[:reason].to_s.strip
    result = SpvFirstSale::Result.new
    if reason.blank?
      result.error = I18n.t("spv_filings.errors.not_required_reason")
    else
      @spv_filing.update!(status: "not_required", not_required_manual: true, not_required_reason: reason.truncate(255))
    end
    respond(result, "Marked not required")
  end

  def verify
    # X11 — nothing is asked of the SEC without its number for the issuer
    return check_refused("no_cik") if @spv_filing.fund.spv_offering&.cik.blank?
    return check_refused("confirm_first") if @spv_filing.provisional
    # A key that expires by itself; false when it is already there
    return check_refused("too_soon") unless Rails.cache.write("spv_filing_check/#{@spv_filing.id}", true, unless_exist: true, expires_in: CHECK_EVERY)

    SpvFormDVerifyJob.perform_later(@spv_filing.id, current_user.id)
    render turbo_stream: turbo_stream.update("spv_check_state", "Checking the SEC record…")
  end

  private

  # Through the policy scope first, so another firm's id is refused before anything is read (X7, X12)
  def set_spv_filing
    @spv_filing = policy_scope(SpvFiling).find_by(id: params[:id]) || raise(Pundit::NotAuthorizedError)
    authorize @spv_filing, :"#{action_name.delete_prefix('new_')}?"
  end

  # Search box: SPV name, state code, or the words Form D
  def search(scope, value)
    return scope if value.blank?

    term = value.to_s.strip
    like = "%#{SpvFiling.sanitize_sql_like(term)}%"
    states = UsStateFilingRule::STATES.select { |_, name| name.downcase.include?(term.downcase) }.keys
    # "form d" finds form_d and its amendments
    kind = "%#{SpvFiling.sanitize_sql_like(term.downcase.tr(' ', '_'))}%"
    scope.where(fund_id: Fund.where("funds.name LIKE ?", like).select(:id)).or(scope.where(state: [term.upcase, *states]))
         .or(scope.where("spv_filings.kind LIKE ?", kind))
  end

  # Dates come from the locale date input as ISO; anything else counts as missing
  def read_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  # Saved: message, modal closed, the frame it came from reloads. Refused: the reason appears in the open form, which
  # keeps the chosen file and what was typed
  def respond(result, message)
    return render(turbo_stream: turbo_stream.update("spv_form_error", partial: "spv_filings/form_error", formats: :html, locals: { error: result.error })) unless result.success?

    @notice = message
    render "spv_filings/saved", formats: :turbo_stream
  end

  def check_refused(key)
    render turbo_stream: turbo_stream.update("user_alert", partial: "layouts/alerts", formats: :html, locals: { alert: I18n.t("spv_filings.checks.#{key}") })
  end
end
