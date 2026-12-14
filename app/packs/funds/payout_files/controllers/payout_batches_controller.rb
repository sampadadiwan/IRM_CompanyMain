# frozen_string_literal: true

# ⑦ The distribution's Payout Files tab, the Download Payout File preview, the download itself, one batch and its
# stored file. Thin: the rules live in PayoutBatchPolicy, PayoutEligibility and PayoutBatchCreate.
# openspec/changes/distribution-payout-files/design.md (card ⑦ "Routes"); lld "Controllers"
# Worked examples H11, H17–H20, H22, H23, E42, E62, E64, E65, E82, X22–X26, X30, X31, X33, X34 — business-rules.md
class PayoutBatchesController < ApplicationController
  before_action :set_capital_distribution, only: %i[index new create]
  before_action :set_payout_batch, only: %i[show download cancel complete]

  # H23, E79 — the tab: newest batch first, with "n of m completed" from one grouped query
  def index
    authorize PayoutBatch.new(capital_distribution: @capital_distribution, entity_id: @capital_distribution.entity_id)
    @payout_batches = policy_scope(PayoutBatch).where(capital_distribution_id: @capital_distribution.id)
                                               .with_progress.includes(:created_by, :cancelled_by).order(number: :desc)
    render layout: false
  end

  # H11, E78 — the preview: what will be in the file and what is left out, with why and what to do
  def new
    batch = PayoutBatch.new(capital_distribution: @capital_distribution, entity_id: @capital_distribution.entity_id)
    policy = authorize_with_reason(batch, :new?)
    return if performed?

    @payout_format = policy.payout_format
    @result = PayoutEligibility.call(@capital_distribution, @payout_format)
    @effective_date = PayoutBatch.default_effective_date
    @next_number = PayoutBatch.where(capital_distribution_id: @capital_distribution.id).maximum(:number).to_i + 1
    render layout: false
  end

  # H17 — the download: records Batch #n and answers with the file (the form posts with data-turbo=false)
  def create
    authorize_with_reason(PayoutBatch.new(capital_distribution: @capital_distribution, entity_id: @capital_distribution.entity_id), :create?)
    return if performed?

    result = PayoutBatchCreate.call(capital_distribution: @capital_distribution, user: current_user,
                                    effective_date: params[:effective_date], preview_at: preview_at)
    unless result.success?
      # X22, X23, X25, X26, E62, E63 — nothing recorded; say why on the distribution page
      redirect_to capital_distribution_path(@capital_distribution, tab: "payout-files-tab"), alert: result[:error]
      return
    end

    batch = result[:batch]
    # E42 — the tab reloads after the download; tell the user when the file differs from the preview they saw
    flash[:payout_batch_notice] = download_notice(batch, params[:preview_count])
    # E82 — payout-download waits for this cookie (set with the file), then reloads the tab: the batch and the notice
    # are saved by then, however long the download took.
    # max_age, not expires: the browser counts the 2 minutes from its own clock. An absolute expiry is computed
    # from the server's clock, so a browser clock ahead of it (or a test's travelled clock behind the real one)
    # receives a cookie that is already expired, never sees the token, and only reloads at the 60 s fallback.
    token = params[:download_token].to_s
    cookies[:payout_download_token] = { value: token, max_age: 2.minutes.to_i } if token.match?(/\A[\w-]{8,40}\z/)
    file = result[:file]
    send_data file[:bytes], filename: file[:file_name], type: file[:content_type], disposition: "attachment"
  end

  # H17, E64, E80 — one batch: who, when, the file name, and each payment as it was written
  def show
    load_items
    render layout: false
  end

  # PATCH /payout_batches/:id/cancel — [P3] H21, E69; X27 re-shows the popup's form with the error; X28, X29 are
  # refused by the policy. Only the card is redrawn: the popup closes itself (payout-modal-form), so its backdrop goes.
  def cancel
    load_items
    # Only a plain string; a crafted hash is no reason at all (and so refused by the length check)
    reason = params.fetch(:payout_batch, {}).permit(:cancel_reason)[:cancel_reason]
    if @payout_batch.cancel!(by: current_user, reason:)
      render turbo_stream: turbo_stream.replace("payout_batch_card", partial: "payout_batches/batch_card",
                                                                     locals: { batch: @payout_batch, notice: "#{@payout_batch} cancelled — its unpaid payments can go in a new file" })
    else
      # X27 — the popup keeps what was typed, with the error
      streams = [turbo_stream.replace("payout_cancel_form", partial: "payout_batches/cancel_form", locals: { batch: @payout_batch, reason: })]
      # E99 — closed or cancelled since the page loaded: the card shows that too, without its stale buttons
      streams << turbo_stream.replace("payout_batch_card", partial: "payout_batches/batch_card", locals: { batch: @payout_batch, notice: nil }) if !@payout_batch.open? || @payout_batch.closed?
      render turbo_stream: streams, status: :unprocessable_content
    end
  end

  # PATCH /payout_batches/:id/complete — [P3] H25, H26: the ticked payments are completed in PayoutBatchCompleteJob;
  # X35 is refused by the policy.
  # E98 — the form sends only the unticked payments (excluded_ids) with complete_open=1, never one id per ticked
  # payment: a batch of thousands would pass Rack's 4,096-parameter limit and fail before reaching here.
  def complete
    load_items
    ids = complete_ids
    # E93 — nothing left once the unticked are taken out (the button is disabled then; a crafted request lands here)
    if ids.empty?
      @payout_batch.errors.add(:base, "Tick at least one payment")
      return render turbo_stream: turbo_stream.replace("payout_complete_form", partial: "payout_batches/complete_form",
                                                                               locals: { batch: @payout_batch }),
                    status: :unprocessable_content
    end

    PayoutBatchCompleteJob.perform_later(@payout_batch.id, ids, current_user.id)
    notice = "Marking #{ids.size} #{'payment'.pluralize(ids.size)} completed… You'll get a message when it's done; refresh to see them."
    # E97 — the card's Mark Completed and Cancel Batch stay hidden until a refresh, so neither popup is used with the
    # payments as they were before the job
    render turbo_stream: turbo_stream.replace("payout_batch_card", partial: "payout_batches/batch_card",
                                                                   locals: { batch: @payout_batch.reload, notice:, completing: true })
  end

  # H20, E65, E70 — the stored file, byte for byte, recorded as an export each time
  def download
    SecurityEvents.record("data.exported", user: current_user,
                                           details: { what: "payout_batches#download", name: "#{@payout_batch} — #{@payout_batch.capital_distribution.title}" })
    send_data @payout_batch.file.open(&:read), filename: @payout_batch.file_name, type: @payout_batch.file.mime_type || "application/octet-stream",
                                               disposition: "attachment"
  end

  private

  # E98 — the batch's payments not completed now, less the ones unticked in the popup. The count in the notice is
  # what the job will try (review: completed-meanwhile payments are not counted). A malformed list completes nothing.
  def complete_ids
    excluded = params[:excluded_ids]
    return [] unless params[:complete_open] == "1" && (excluded.nil? || excluded.is_a?(Array))

    open_ids = @items.map(&:capital_distribution_payment_id).select { |id| (payment = @payments[id]) && !payment.completed }
    open_ids - Array(excluded).map(&:to_i)
  end

  # E64, E67 — the items as written, and the payments as they stand now (completed or deleted), in one query of the
  # needed columns
  def load_items
    @items = @payout_batch.payout_batch_items.order(:id).to_a
    @payments = CapitalDistributionPayment.where(id: @items.map(&:capital_distribution_payment_id))
                                          .select(:id, :completed, :payment_date).index_by(&:id)
  end

  # X30, X31 — the distribution through the user's own scope, so another firm's is never found
  def set_capital_distribution
    @capital_distribution = policy_scope(CapitalDistribution).find(params[:capital_distribution_id])
  end

  def set_payout_batch
    @payout_batch = policy_scope(PayoutBatch).includes(:capital_distribution, :created_by).find(params[:id])
    authorize @payout_batch, :"#{action_name}?"
  end

  # E71–E73, X33, X34 — a refusal with a reason the user can act on says it; anything else is Access Denied
  def authorize_with_reason(batch, query)
    policy = policy(batch)
    message = policy.refusal_message
    if message && policy.index?
      skip_authorization
      # Clicked in the page (a frame request): say why in the popup's own frame, so the reason is never lost in a redirect
      if turbo_frame_request?
        render "payout_batches/refusal", locals: { message:, distribution: @capital_distribution, reason: policy.refusal_reason }, layout: false
      else
        redirect_to capital_distribution_path(@capital_distribution), alert: message
      end
      return policy
    end
    authorize batch, query
    policy
  end

  def preview_at
    Time.zone.at(params[:preview_at].to_i) if params[:preview_at].present?
  end

  def download_notice(batch, preview_count)
    shown = preview_count.to_i
    text = "#{batch} downloaded — #{batch.payments_count} #{'payment'.pluralize(batch.payments_count)}, #{batch.total.format}"
    return text if preview_count.blank? || shown == batch.payments_count

    diff = batch.payments_count - shown
    "#{batch} has #{batch.payments_count} payments — #{diff.abs} #{diff.positive? ? 'more' : 'fewer'} than the preview showed"
  end
end
