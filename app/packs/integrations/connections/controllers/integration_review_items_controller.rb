# Review tab (salesforce-connector card ⑦): records pulled from the CRM waiting for Accept or Dismiss.
# Viewing: review?; Accept / Dismiss: update? (X8) plus, on Accept, CapHive's own investor and commitment
# policies as the admin (IntegrationReviewAccept). Items are found through the connection, so another
# firm's item is not found (X7). Worked examples H5–H7, E12–E14, X6–X8.
class IntegrationReviewItemsController < ApplicationController
  include IntegrationStreamAlerts

  PAGE = 25
  FRAME = "integration_connection_review".freeze

  before_action :set_connection
  after_action :verify_authorized

  def index
    authorize @connection, :review?
    render partial: "integration_connections/review", locals: tab_locals
  end

  # The inline Accept form (FormCard) for one item
  def accept_form
    authorize @connection, :update?
    item = items.find(params[:id])
    render partial: "integration_connections/accept_form", locals: { connection: @connection, item:, errors: [], values: {} }
  end

  def accept
    authorize @connection, :update?
    item = items.find(params[:id])
    result = IntegrationReviewAccept.call(item, current_user, accept_params)
    if result.ok
      commitment = result.record
      respond("#{commitment.investor.investor_name} and a #{helpers.money_to_currency(commitment.committed_amount)} commitment to " \
              "#{commitment.fund.name} were created")
    else
      locals = { connection: @connection, item:, errors: result.errors, values: accept_params }
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(helpers.dom_id(item, :accept), partial: "integration_connections/accept_form", locals:),
                 status: :unprocessable_content
        end
        format.html { render partial: "integration_connections/accept_form", locals:, status: :unprocessable_content }
      end
    end
  end

  def dismiss
    authorize @connection, :update?
    item = items.find(params[:id])
    item.dismiss!(current_user) if item.pending?
    respond("#{item.fields['name']} dismissed")
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  def items = @connection.integration_review_items

  # X6 — only these fields; onboarding_completed is never taken from the request
  def accept_params
    params.fetch(:accept, {}).permit(:investor_id, :investor_name, :primary_email, :fund_id, :amount, :folio_id)
  end

  def tab_locals
    status = params[:status].presence_in(IntegrationReviewItem::STATUSES) || "pending"
    scope = items.with_status(status).newest_first
    page = [params[:page].to_i, 1].max
    { connection: @connection, status:, page:, items: scope.includes(:reviewed_by).offset((page - 1) * PAGE).limit(PAGE).to_a,
      more: scope.offset(page * PAGE).exists?, counts: items.group(:status).count, conn_policy: policy(@connection), message: nil }
  end

  def respond(message)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: "integration_connections/review", locals: tab_locals), message)
      end
      format.html { render partial: "integration_connections/review", locals: tab_locals.merge(message:) }
    end
  end
end
