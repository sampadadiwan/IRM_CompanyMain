# frozen_string_literal: true

# ⑦ The distribution's Payout Files tab, the Download Payout File preview, the download itself, one batch and its
# stored file. Thin: the rules live in PayoutBatchPolicy, PayoutEligibility and PayoutBatchCreate.
# openspec/changes/distribution-payout-files/design.md (card ⑦ "Routes"); lld "Controllers"
# Worked examples H11, H17–H20, H22, H23, E42, E62, E64, E65, E82, X22–X26, X30, X31, X33, X34 — business-rules.md
class PayoutBatchesController < ApplicationController
  before_action :set_capital_distribution, only: %i[index new create]
  before_action :set_payout_batch, only: %i[show download]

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
    @effective_date = next_business_day(Date.current)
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
    # are saved by then, however long the download took
    token = params[:download_token].to_s
    cookies[:payout_download_token] = { value: token, expires: 2.minutes.from_now } if token.match?(/\A[\w-]{8,40}\z/)
    file = result[:file]
    send_data file[:bytes], filename: file[:file_name], type: file[:content_type], disposition: "attachment"
  end

  # H17, E64, E80 — one batch: who, when, the file name, and each payment as it was written
  def show
    @items = @payout_batch.payout_batch_items.order(:id).to_a
    # E64, E67 — the payments as they stand now (completed or deleted), in one query of the needed columns
    @payments = CapitalDistributionPayment.where(id: @items.map(&:capital_distribution_payment_id))
                                          .select(:id, :completed, :payment_date).index_by(&:id)
    render layout: false
  end

  # H20, E65, E70 — the stored file, byte for byte, recorded as an export each time
  def download
    SecurityEvents.record("data.exported", user: current_user,
                                           details: { what: "payout_batches#download", name: "#{@payout_batch} — #{@payout_batch.capital_distribution.title}" })
    send_data @payout_batch.file.open(&:read), filename: @payout_batch.file_name, type: @payout_batch.file.mime_type || "application/octet-stream",
                                               disposition: "attachment"
  end

  private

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

  # E40 — the next weekday (bank holidays are the user's to pick around)
  def next_business_day(date)
    date += 1
    date += 1 while date.saturday? || date.sunday?
    date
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
